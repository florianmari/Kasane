//! Kasane render core: a `Spec` describes a gradient, `render` turns it into pixels.

pub mod color;
pub mod export;
#[cfg(feature = "ffi")]
pub mod ffi;
mod render;
pub mod sizes;

pub use render::render;

#[cfg(feature = "ffi")]
uniffi::setup_scaffolding!();

use serde::{Deserialize, Serialize, de::DeserializeOwned};
use std::sync::OnceLock;

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq, Default)]
#[cfg_attr(feature = "ffi", derive(uniffi::Enum))]
#[serde(rename_all = "lowercase")]
pub enum Style {
    #[default]
    Linear,
    Radial,
    Air,
    Dither,
}

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq, Default)]
#[cfg_attr(feature = "ffi", derive(uniffi::Enum))]
#[serde(rename_all = "lowercase")]
pub enum Pattern {
    Bayer2,
    #[default]
    Bayer4,
    Bayer8,
    Dot,
    Lines,
    Noise,
}

/// One gradient. This struct is also the JSON preset and export format.
#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[cfg_attr(feature = "ffi", derive(uniffi::Record))]
#[serde(default)]
pub struct Spec {
    pub name: String,
    pub style: Style,
    /// Palette ids (`sakura-iro`) or `#RRGGBB`, evenly spaced. Dither uses the first and last.
    pub colors: Vec<String>,
    /// Degrees, CSS convention: 0 points up, 90 points right. Linear and dither.
    pub angle: f32,
    /// Radial centre, 0..1 of width and height.
    pub center_x: f32,
    pub center_y: f32,
    /// Air: blob radius as a fraction of the image. Small is patchy, large is smooth.
    pub softness: f32,
    pub pattern: Pattern,
    /// Dither: number of cells across the image width.
    pub cells: f32,
    /// Grain strength, 0 (off) to 1.
    pub grain: f32,
    /// Grain cell size in pixels on a 2000 px wide image; scales with width, never below 1 px.
    pub grain_size: f32,
    pub grain_mono: bool,
    /// Drives grain, air blob positions and the noise dither pattern.
    pub seed: u32,
    /// Which collection a built-in preset belongs to (an id from `FAMILIES`); empty for your own.
    pub family: String,
}

impl Default for Spec {
    fn default() -> Self {
        Self {
            name: "gradient".into(),
            style: Style::Linear,
            colors: vec![],
            angle: 180.,
            center_x: 0.5,
            center_y: 0.5,
            softness: 0.35,
            pattern: Pattern::Bayer4,
            cells: 160.,
            grain: 0.,
            grain_size: 1.,
            grain_mono: true,
            seed: 1,
            family: String::new(),
        }
    }
}

#[derive(Deserialize, Clone, Debug)]
#[cfg_attr(feature = "ffi", derive(uniffi::Record))]
pub struct PaletteColor {
    pub id: String,
    /// Romanised or English name.
    pub name: String,
    /// The name in its own script (kanji, hangul); may be empty.
    pub native: String,
    /// What the name means; may be empty.
    pub english: String,
    pub hex: String,
    /// An id from `FAMILIES`.
    pub family: String,
}

/// The collections of colours and presets, as (id, title), in display order. Sources: data/NOTICE.md.
pub const FAMILIES: &[(&str, &str)] = &[("app", "App"), ("japanese", "Japanese"), ("wada", "Sanzo Wada"), ("korean", "Korean")];

/// Every built-in colour, all families.
pub fn palette() -> &'static [PaletteColor] {
    static P: OnceLock<Vec<PaletteColor>> = OnceLock::new();
    P.get_or_init(|| serde_json::from_str(include_str!("../data/colors.json")).expect("colors.json"))
}

/// Every built-in gradient, all families.
pub fn presets() -> &'static [Spec] {
    static P: OnceLock<Vec<Spec>> = OnceLock::new();
    P.get_or_init(|| serde_json::from_str(include_str!("../data/presets.json")).expect("presets.json"))
}

/// A palette id or `#RRGGBB` to sRGB.
pub fn resolve(color: &str) -> Result<color::Rgb, String> {
    match palette().iter().find(|c| c.id == color) {
        Some(c) => color::parse_hex(&c.hex),
        None => color::parse_hex(color).map_err(|_| format!("'{color}' is neither a palette colour nor #RRGGBB")),
    }
}

/// A light-to-dark gradient through one colour.
pub fn mono(color: &str) -> Result<Spec, String> {
    Ok(Spec {
        name: format!("mono-{}", color.trim_start_matches('#').to_lowercase()),
        colors: color::mono(resolve(color)?),
        ..Spec::default()
    })
}

/// Parses a lowercase enum name (`air`, `bayer4`, `png`) through its serde form.
pub fn parse_enum<T: DeserializeOwned>(s: &str) -> Result<T, String> {
    serde_json::from_value(serde_json::Value::String(s.to_lowercase())).map_err(|e| e.to_string())
}

/// Integer hash to 0..1. Shared by grain, air blob placement, noise dither and `--random`.
pub fn hash01(x: u32, y: u32, seed: u32) -> f32 {
    let mut h = x.wrapping_mul(0x9E37_79B1) ^ y.wrapping_mul(0x85EB_CA77) ^ seed.wrapping_mul(0xC2B2_AE3D);
    h ^= h >> 15;
    h = h.wrapping_mul(0x2C1B_3C6D);
    h ^= h >> 12;
    h = h.wrapping_mul(0x297A_2D39);
    h ^= h >> 15;
    (h >> 8) as f32 / 16_777_216.
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn data_files_load_and_every_preset_colour_resolves() {
        let known = |family: &str| FAMILIES.iter().any(|(id, _)| *id == family);
        let mut ids: Vec<_> = palette().iter().map(|c| &c.id).collect();
        ids.sort();
        ids.dedup();
        assert_eq!(ids.len(), palette().len(), "duplicate colour ids");
        for c in palette() {
            color::parse_hex(&c.hex).unwrap();
            assert!(known(&c.family), "{}: family '{}'", c.id, c.family);
        }
        for (family, _) in FAMILIES {
            assert!(palette().iter().any(|c| c.family == *family) && presets().iter().any(|p| p.family == *family), "{family} is empty");
        }
        assert!(presets().iter().all(|p| known(&p.family)));
        let mut names: Vec<_> = presets().iter().map(|p| &p.name).collect();
        names.sort();
        names.dedup();
        assert_eq!(names.len(), presets().len(), "duplicate preset names");
        for p in presets() {
            render(p, 16, 16).unwrap_or_else(|e| panic!("{}: {e}", p.name));
        }
    }

    #[test]
    fn mono_accepts_ids_and_hex_and_rejects_junk() {
        assert_eq!(mono("ai-iro").unwrap().colors.len(), 5);
        assert!(mono("#336699").is_ok());
        assert!(mono("nope").is_err());
    }
}
