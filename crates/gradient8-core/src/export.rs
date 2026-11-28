//! Writers: raster files through the `image` crate, and SVG / CSS / SwiftUI / JSON as text.

use crate::color::{self, Rgb};
use crate::render::{air_points, gradient_line};
use crate::{Spec, Style, render, resolve};
use serde::{Deserialize, Serialize};
use std::fmt::Write as _;
use std::path::Path;

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq)]
#[cfg_attr(feature = "ffi", derive(uniffi::Enum))]
#[serde(rename_all = "lowercase")]
pub enum Format {
    Png,
    Jpg,
    Tiff,
    Svg,
    Css,
    Swift,
    Json,
}

impl Format {
    pub const ALL: [Format; 7] = [Self::Png, Self::Jpg, Self::Tiff, Self::Svg, Self::Css, Self::Swift, Self::Json];

    pub fn extension(self) -> &'static str {
        match self {
            Self::Png => "png",
            Self::Jpg => "jpg",
            Self::Tiff => "tiff",
            Self::Svg => "svg",
            Self::Css => "css",
            Self::Swift => "swift",
            Self::Json => "json",
        }
    }
}

/// Renders `spec` at `width` x `height` and writes it to `path` in `format`.
pub fn export(spec: &Spec, width: u32, height: u32, format: Format, path: &Path) -> Result<(), String> {
    let image_format = match format {
        Format::Png => image::ImageFormat::Png,
        Format::Jpg => image::ImageFormat::Jpeg,
        Format::Tiff => image::ImageFormat::Tiff,
        _ => return std::fs::write(path, code(spec, width, height, format)?).map_err(|e| format!("{}: {e}", path.display())),
    };
    if format == Format::Jpg && width.max(height) > 65_535 {
        return Err("JPG cannot exceed 65535 px per side; use PNG or TIFF".into());
    }
    let mut pixels = render(spec, width, height)?;
    let mut kind = image::ExtendedColorType::Rgba8;
    if format == Format::Jpg {
        // JPEG has no alpha channel.
        pixels = pixels.chunks_exact(4).flat_map(|p| [p[0], p[1], p[2]]).collect();
        kind = image::ExtendedColorType::Rgb8;
    }
    image::save_buffer_with_format(path, &pixels, width, height, kind, image_format).map_err(|e| format!("{}: {e}", path.display()))
}

/// The text formats. Linear and radial are exact, air is approximated with layered
/// radial gradients, and dither or grain cannot be expressed and return an error.
pub fn code(spec: &Spec, width: u32, height: u32, format: Format) -> Result<String, String> {
    if format == Format::Json {
        return serde_json::to_string_pretty(spec).map_err(|e| e.to_string());
    }
    let name = format.extension().to_uppercase();
    if matches!(format, Format::Png | Format::Jpg | Format::Tiff) {
        return Err(format!("{name} is an image format, not text"));
    }
    if spec.style == Style::Dither || spec.grain > 0. {
        let what = if spec.style == Style::Dither { "dither" } else { "grain" };
        return Err(format!("{what} cannot be expressed in {name}; export PNG, JPG or TIFF instead"));
    }
    let colors: Vec<Rgb> = spec.colors.iter().map(|c| resolve(c)).collect::<Result<_, _>>()?;
    if colors.len() < 2 {
        return Err(format!("'{}' needs at least 2 colours", spec.name));
    }
    let labs: Vec<_> = colors.iter().map(|&c| color::to_lab(c)).collect();
    // These formats blend in sRGB, so the OKLab ramp is baked into 17 stops.
    let stops: Vec<(f32, Rgb)> = (0..=16).map(|i| i as f32 / 16.).map(|t| (t, color::from_lab(color::ramp(&labs, t)))).collect();
    let (w, h) = (width as f32, height as f32);
    let (sin, cos, line) = gradient_line(spec.angle, w, h);
    // Linear gradient end points in pixels.
    let (x1, y1) = (w / 2. - sin * line / 2., h / 2. + cos * line / 2.);
    let (x2, y2) = (w - x1, h - y1);
    let (cx, cy) = (spec.center_x, spec.center_y);
    let points = air_points(spec);
    let base = color::from_lab(std::array::from_fn(|c| labs.iter().map(|l| l[c]).sum::<f32>() / labs.len() as f32));
    // A gaussian has faded out by about 1.8 sigma.
    let reach = spec.softness.max(0.01) * 1.8;
    let hex = color::to_hex;
    let mut out = String::new();

    match format {
        Format::Css => {
            let list = stops.iter().map(|(t, c)| format!("{} {:.2}%", hex(*c), t * 100.)).collect::<Vec<_>>().join(", ");
            let value = match spec.style {
                Style::Linear => format!("linear-gradient({}deg, {list})", spec.angle),
                Style::Radial => format!("radial-gradient(circle farthest-corner at {:.2}% {:.2}%, {list})", cx * 100., cy * 100.),
                _ => {
                    let blobs: Vec<String> = points
                        .iter()
                        .zip(&colors)
                        .map(|(p, c)| {
                            format!(
                                "radial-gradient(ellipse {r:.2}% {r:.2}% at {:.2}% {:.2}%, {c}, {c}00)",
                                p[0] * 100.,
                                p[1] * 100.,
                                r = reach * 100.,
                                c = hex(*c)
                            )
                        })
                        .collect();
                    format!("{}, {}", blobs.join(",\n    "), hex(base))
                }
            };
            write!(out, ".{} {{\n  background: {value};\n}}\n", kebab(&spec.name)).unwrap();
        }
        Format::Svg => {
            let stop_tags: String = stops.iter().map(|(t, c)| format!("<stop offset=\"{t:.4}\" stop-color=\"{}\"/>", hex(*c))).collect();
            writeln!(out, "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"{width}\" height=\"{height}\" viewBox=\"0 0 {width} {height}\">").unwrap();
            match spec.style {
                Style::Linear => writeln!(out, "<defs><linearGradient id=\"g\" gradientUnits=\"userSpaceOnUse\" x1=\"{x1:.2}\" y1=\"{y1:.2}\" x2=\"{x2:.2}\" y2=\"{y2:.2}\">{stop_tags}</linearGradient></defs>\n<rect width=\"100%\" height=\"100%\" fill=\"url(#g)\"/>").unwrap(),
                Style::Radial => {
                    let (px, py) = (cx * w, cy * h);
                    let r = px.max(w - px).hypot(py.max(h - py));
                    writeln!(out, "<defs><radialGradient id=\"g\" gradientUnits=\"userSpaceOnUse\" cx=\"{px:.2}\" cy=\"{py:.2}\" r=\"{r:.2}\">{stop_tags}</radialGradient></defs>\n<rect width=\"100%\" height=\"100%\" fill=\"url(#g)\"/>").unwrap()
                }
                _ => {
                    writeln!(out, "<rect width=\"100%\" height=\"100%\" fill=\"{}\"/>", hex(base)).unwrap();
                    for (i, (p, c)) in points.iter().zip(&colors).enumerate() {
                        let c = hex(*c);
                        writeln!(out, "<defs><radialGradient id=\"g{i}\" cx=\"{:.4}\" cy=\"{:.4}\" r=\"{reach:.4}\"><stop offset=\"0\" stop-color=\"{c}\"/><stop offset=\"1\" stop-color=\"{c}\" stop-opacity=\"0\"/></radialGradient></defs>\n<rect width=\"100%\" height=\"100%\" fill=\"url(#g{i})\"/>", p[0], p[1]).unwrap();
                    }
                }
            }
            out.push_str("</svg>\n");
        }
        _ => {
            let swift = |c: Rgb| format!("Color(red: {:.4}, green: {:.4}, blue: {:.4})", c[0], c[1], c[2]);
            let list = stops.iter().map(|(t, c)| format!("            .init(color: {}, location: {t:.4}),", swift(*c))).collect::<Vec<_>>().join("\n");
            let body = match spec.style {
                Style::Linear => format!(
                    "        LinearGradient(\n            stops: stops,\n            startPoint: UnitPoint(x: {:.4}, y: {:.4}),\n            endPoint: UnitPoint(x: {:.4}, y: {:.4})\n        )",
                    x1 / w,
                    y1 / h,
                    x2 / w,
                    y2 / h
                ),
                Style::Radial => format!(
                    "        GeometryReader {{ geo in\n            RadialGradient(\n                stops: stops,\n                center: UnitPoint(x: {cx:.4}, y: {cy:.4}),\n                startRadius: 0,\n                // reaches the farthest corner at any view size\n                endRadius: hypot({:.4} * geo.size.width, {:.4} * geo.size.height)\n            )\n        }}",
                    cx.max(1. - cx),
                    cy.max(1. - cy)
                ),
                _ => {
                    let blobs: String = points
                        .iter()
                        .zip(&colors)
                        .map(|(p, c)| {
                            format!(
                                "            EllipticalGradient(\n                colors: [{c}, {c}.opacity(0)],\n                center: UnitPoint(x: {:.4}, y: {:.4}),\n                endRadiusFraction: {reach:.4}\n            )\n",
                                p[0],
                                p[1],
                                c = swift(*c)
                            )
                        })
                        .collect();
                    format!("        ZStack {{\n            {}\n{blobs}        }}", swift(base))
                }
            };
            let uses_stops = spec.style != Style::Air;
            writeln!(out, "import SwiftUI\n\n// {} — {width}x{height}\nstruct {}: View {{", spec.name, pascal(&spec.name)).unwrap();
            if uses_stops {
                writeln!(out, "    private let stops: [Gradient.Stop] = [\n{list}\n    ]\n").unwrap();
            }
            writeln!(out, "    var body: some View {{\n{body}\n        .ignoresSafeArea()\n    }}\n}}").unwrap();
        }
    }
    Ok(out)
}

fn words(name: &str) -> impl Iterator<Item = &str> {
    name.split(|c: char| !c.is_ascii_alphanumeric()).filter(|w| !w.is_empty())
}

fn kebab(name: &str) -> String {
    let s = words(name).collect::<Vec<_>>().join("-").to_lowercase();
    // a CSS class cannot start with a digit
    if s.is_empty() || s.as_bytes()[0].is_ascii_digit() { format!("gradient-{s}") } else { s }
}

fn pascal(name: &str) -> String {
    let s: String = words(name).map(|w| w[..1].to_uppercase() + &w[1..]).collect();
    if s.is_empty() || s.as_bytes()[0].is_ascii_digit() { format!("Gradient{s}") } else { s + "Gradient" }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn spec(style: Style) -> Spec {
        Spec { name: "ai zome".into(), style, colors: vec!["#FFFFFF".into(), "ai-iro".into(), "#000000".into()], angle: 90., ..Spec::default() }
    }

    #[test]
    fn text_formats_cover_linear_radial_and_air() {
        for style in [Style::Linear, Style::Radial, Style::Air] {
            let svg = code(&spec(style), 400, 200, Format::Svg).unwrap();
            assert!(svg.starts_with("<svg") && svg.trim_end().ends_with("</svg>") && svg.contains("width=\"400\""));
            let css = code(&spec(style), 400, 200, Format::Css).unwrap();
            assert!(css.starts_with(".ai-zome {") && css.contains("-gradient("));
            let swift = code(&spec(style), 400, 200, Format::Swift).unwrap();
            assert!(swift.contains("struct AiZomeGradient: View") && swift.contains("Gradient("));
            assert_eq!(swift.matches('{').count(), swift.matches('}').count());
            assert_eq!(swift.matches('(').count(), swift.matches(')').count());
        }
    }

    #[test]
    fn linear_code_runs_between_the_right_points() {
        // 90deg: left edge to right edge, first stop white, last stop black
        let svg = code(&spec(Style::Linear), 400, 200, Format::Svg).unwrap();
        assert!(svg.contains("x1=\"0.00\" y1=\"100.00\" x2=\"400.00\" y2=\"100.00\""), "{svg}");
        assert!(svg.contains("offset=\"0.0000\" stop-color=\"#FFFFFF\"") && svg.contains("offset=\"1.0000\" stop-color=\"#000000\""));
        let css = code(&spec(Style::Linear), 400, 200, Format::Css).unwrap();
        assert!(css.contains("linear-gradient(90deg, #FFFFFF 0.00%") && css.contains("#000000 100.00%)"));
        let swift = code(&spec(Style::Linear), 400, 200, Format::Swift).unwrap();
        assert!(swift.contains("startPoint: UnitPoint(x: 0.0000, y: 0.5000)") && swift.contains("endPoint: UnitPoint(x: 1.0000, y: 0.5000)"));
    }

    #[test]
    fn json_round_trips() {
        let s = spec(Style::Air);
        assert_eq!(serde_json::from_str::<Spec>(&code(&s, 1, 1, Format::Json).unwrap()).unwrap(), s);
    }

    #[test]
    fn dither_and_grain_are_refused_in_text_formats() {
        let grainy = Spec { grain: 0.2, ..spec(Style::Linear) };
        for f in [Format::Svg, Format::Css, Format::Swift] {
            assert!(code(&spec(Style::Dither), 8, 8, f).unwrap_err().contains("dither"));
            assert!(code(&grainy, 8, 8, f).unwrap_err().contains("grain"));
        }
        assert!(code(&grainy, 8, 8, Format::Json).is_ok());
    }

    #[test]
    fn image_files_are_written_and_decode_back() {
        let dir = std::env::temp_dir().join(format!("gradient8-test-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = spec(Style::Linear);
        let expected = render(&s, 40, 30).unwrap();
        for f in [Format::Png, Format::Tiff, Format::Jpg] {
            let path = dir.join(format!("t.{}", f.extension()));
            export(&s, 40, 30, f, &path).unwrap();
            let img = image::open(&path).unwrap().to_rgba8();
            assert_eq!(img.dimensions(), (40, 30));
            if f != Format::Jpg {
                assert_eq!(img.into_raw(), expected, "{f:?} should be lossless");
            }
        }
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn names_become_valid_identifiers() {
        assert_eq!(pascal("mono-ai-iro"), "MonoAiIroGradient");
        assert_eq!(pascal("16 colours"), "Gradient16Colours");
        assert_eq!(kebab("Ai Zome!"), "ai-zome");
        assert_eq!(kebab(""), "gradient-");
    }
}
