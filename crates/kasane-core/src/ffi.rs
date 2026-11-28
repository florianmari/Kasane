//! The surface exposed to Swift through UniFFI. Thin wrappers only: no logic lives here.

use crate::export::Format;
use crate::{PaletteColor, Spec};
use std::path::Path;

#[derive(Debug, uniffi::Error)]
#[uniffi(flat_error)]
pub enum GradientError {
    Invalid(String),
}

impl std::fmt::Display for GradientError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        let Self::Invalid(message) = self;
        f.write_str(message)
    }
}

impl From<String> for GradientError {
    fn from(message: String) -> Self {
        Self::Invalid(message)
    }
}

#[derive(uniffi::Record)]
pub struct SizePreset {
    pub name: String,
    pub width: u32,
    pub height: u32,
}

#[derive(uniffi::Record)]
pub struct Family {
    pub id: String,
    pub title: String,
}

/// The collections of colours and presets, in display order.
#[uniffi::export]
pub fn all_families() -> Vec<Family> {
    crate::FAMILIES.iter().map(|&(id, title)| Family { id: id.into(), title: title.into() }).collect()
}

/// Straight RGBA8, `width * height * 4` bytes.
#[uniffi::export]
pub fn render_rgba(spec: Spec, width: u32, height: u32) -> Result<Vec<u8>, GradientError> {
    Ok(crate::render(&spec, width, height)?)
}

#[uniffi::export]
pub fn export_file(spec: Spec, width: u32, height: u32, format: Format, path: String) -> Result<(), GradientError> {
    Ok(crate::export::export(&spec, width, height, format, Path::new(&path))?)
}

/// SVG, CSS, SwiftUI or JSON as text.
#[uniffi::export]
pub fn export_code(spec: Spec, width: u32, height: u32, format: Format) -> Result<String, GradientError> {
    Ok(crate::export::code(&spec, width, height, format)?)
}

/// Reads a gradient written with the JSON format.
#[uniffi::export]
pub fn spec_from_json(json: String) -> Result<Spec, GradientError> {
    Ok(serde_json::from_str(&json).map_err(|e| e.to_string())?)
}

#[uniffi::export]
pub fn all_presets() -> Vec<Spec> {
    crate::presets().to_vec()
}

#[uniffi::export]
pub fn all_colors() -> Vec<PaletteColor> {
    crate::palette().to_vec()
}

#[uniffi::export]
pub fn all_sizes() -> Vec<SizePreset> {
    crate::sizes::SIZES.iter().map(|&(name, width, height)| SizePreset { name: name.into(), width, height }).collect()
}

/// A light-to-dark gradient through one colour (palette id or #RRGGBB).
#[uniffi::export]
pub fn mono_spec(color: String) -> Result<Spec, GradientError> {
    Ok(crate::mono(&color)?)
}

/// A palette id or #RRGGBB as #RRGGBB.
#[uniffi::export]
pub fn color_hex(color: String) -> Result<String, GradientError> {
    Ok(crate::color::to_hex(crate::resolve(&color)?))
}

#[derive(uniffi::Record)]
pub struct Oklch {
    /// 0..1
    pub lightness: f32,
    /// About 0..0.37 within sRGB.
    pub chroma: f32,
    /// Degrees, 0..360.
    pub hue: f32,
}

/// A palette id or #RRGGBB as OKLCH.
#[uniffi::export]
pub fn color_oklch(color: String) -> Result<Oklch, GradientError> {
    let [lightness, chroma, hue] = crate::color::to_lch(crate::resolve(&color)?);
    Ok(Oklch { lightness, chroma, hue })
}

/// OKLCH as #RRGGBB; chroma sRGB cannot show is reduced until it fits.
#[uniffi::export]
pub fn oklch_hex(lightness: f32, chroma: f32, hue: f32) -> String {
    crate::color::to_hex(crate::color::from_lch([lightness, chroma, hue]))
}

/// Straight RGBA8, `size * size * 4` bytes: every hue and chroma at one lightness, for a picker.
#[uniffi::export]
pub fn oklch_disc(lightness: f32, size: u32) -> Vec<u8> {
    crate::color::lch_disc(lightness, size)
}

/// The chroma at the rim of `oklch_disc`.
#[uniffi::export]
pub fn oklch_disc_chroma() -> f32 {
    crate::color::DISC_CHROMA
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wrappers_pass_results_and_errors_through() {
        let spec = all_presets().remove(0);
        assert_eq!(render_rgba(spec.clone(), 8, 4).unwrap().len(), 8 * 4 * 4);
        assert!(render_rgba(spec.clone(), 0, 4).unwrap_err().to_string().contains("1x1"));
        assert!(export_code(spec.clone(), 8, 4, Format::Css).unwrap().contains("gradient("));
        assert_eq!(spec_from_json(export_code(spec.clone(), 8, 4, Format::Json).unwrap()).unwrap(), spec);
        assert!(spec_from_json("{ not json".into()).is_err());
        assert_eq!(color_hex("ai-iro".into()).unwrap(), crate::palette().iter().find(|c| c.id == "ai-iro").unwrap().hex);
        assert!(mono_spec("nope".into()).is_err());
        assert_eq!(all_sizes().len(), crate::sizes::SIZES.len());
        assert_eq!(all_families().len(), crate::FAMILIES.len());
    }
}
