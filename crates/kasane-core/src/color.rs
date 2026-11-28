//! Colour maths. `Rgb` is gamma-encoded sRGB in 0..1; `Lab` is OKLab.

pub type Rgb = [f32; 3];
pub type Lab = [f32; 3];

pub fn parse_hex(s: &str) -> Result<Rgb, String> {
    let h = s.trim().trim_start_matches('#');
    if h.len() != 6 || !h.bytes().all(|b| b.is_ascii_hexdigit()) {
        return Err(format!("'{s}' is not a #RRGGBB colour"));
    }
    let c = |i: usize| u8::from_str_radix(&h[i..i + 2], 16).unwrap() as f32 / 255.;
    Ok([c(0), c(2), c(4)])
}

pub fn to_bytes(c: Rgb) -> [u8; 3] {
    c.map(|v| (v.clamp(0., 1.) * 255. + 0.5) as u8)
}

pub fn to_hex(c: Rgb) -> String {
    let [r, g, b] = to_bytes(c);
    format!("#{r:02X}{g:02X}{b:02X}")
}

fn linear(v: f32) -> f32 {
    if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) }
}

fn gamma(v: f32) -> f32 {
    let v = v.clamp(0., 1.);
    if v <= 0.0031308 { v * 12.92 } else { 1.055 * v.powf(1. / 2.4) - 0.055 }
}

#[allow(clippy::excessive_precision)] // the published OKLab matrices, kept digit for digit
pub fn to_lab(c: Rgb) -> Lab {
    let [r, g, b] = c.map(linear);
    let l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b).cbrt();
    let m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b).cbrt();
    let s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b).cbrt();
    [
        0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
        1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
        0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    ]
}

/// OKLab to linear sRGB, unclamped: values outside 0..1 mean the colour is outside sRGB.
#[allow(clippy::excessive_precision)]
fn lab_to_linear([l, a, b]: Lab) -> [f32; 3] {
    let l_ = (l + 0.3963377774 * a + 0.2158037573 * b).powi(3);
    let m_ = (l - 0.1055613458 * a - 0.0638541728 * b).powi(3);
    let s_ = (l - 0.0894841775 * a - 1.2914855480 * b).powi(3);
    [
        4.0767416621 * l_ - 3.3077115913 * m_ + 0.2309699292 * s_,
        -1.2684380046 * l_ + 2.6097574011 * m_ - 0.3413193965 * s_,
        -0.0041960863 * l_ - 0.7034186147 * m_ + 1.7076147010 * s_,
    ]
}

/// Out-of-gamut results are clamped per channel.
pub fn from_lab(lab: Lab) -> Rgb {
    lab_to_linear(lab).map(gamma)
}

/// Whether sRGB can show this colour exactly.
pub fn in_gamut(lab: Lab) -> bool {
    lab_to_linear(lab).iter().all(|v| (-0.0005..=1.0005).contains(v))
}

/// OKLCH: lightness 0..1, chroma (about 0..0.37 in sRGB), hue in degrees 0..360.
pub fn to_lch(c: Rgb) -> [f32; 3] {
    let [l, a, b] = to_lab(c);
    [l, a.hypot(b), b.atan2(a).to_degrees().rem_euclid(360.)]
}

/// OKLCH to sRGB. A chroma sRGB cannot show is reduced until it fits, keeping lightness and hue.
pub fn from_lch([l, c, h]: [f32; 3]) -> Rgb {
    let (sin, cos) = h.to_radians().sin_cos();
    let at = |c: f32| [l.clamp(0., 1.), c * cos, c * sin];
    if in_gamut(at(c)) {
        return from_lab(at(c));
    }
    let (mut lo, mut hi) = (0f32, c);
    for _ in 0..16 {
        let mid = (lo + hi) / 2.;
        if in_gamut(at(mid)) { lo = mid } else { hi = mid }
    }
    from_lab(at(lo))
}

/// The chroma at the edge of the colour-picker disc.
pub const DISC_CHROMA: f32 = 0.4;

/// A square RGBA8 picture of every hue and chroma at one lightness, for a colour picker:
/// hue runs round the centre, chroma outwards to `DISC_CHROMA` at the rim. Colours sRGB can
/// show are opaque; the rest of the disc is the nearest showable colour, faint; outside is clear.
pub fn lch_disc(lightness: f32, size: u32) -> Vec<u8> {
    use rayon::prelude::*;
    let n = size.max(1) as usize;
    let mut buf = vec![0u8; n * n * 4];
    buf.par_chunks_mut(n * 4).enumerate().for_each(|(y, row)| {
        for (x, px) in row.chunks_exact_mut(4).enumerate() {
            // -1..1 with y up, so hue 90 (yellow-green) is at the top
            let (u, v) = ((x as f32 + 0.5) / n as f32 * 2. - 1., 1. - (y as f32 + 0.5) / n as f32 * 2.);
            let r = u.hypot(v);
            if r > 1. {
                continue;
            }
            let lab = [lightness, u * DISC_CHROMA, v * DISC_CHROMA];
            let rgb = if in_gamut(lab) { from_lab(lab) } else { from_lch([lightness, r * DISC_CHROMA, v.atan2(u).to_degrees()]) };
            px[..3].copy_from_slice(&to_bytes(rgb));
            // one-pixel soft rim
            let edge = ((1. - r) * n as f32 / 2.).clamp(0., 1.);
            px[3] = (edge * if in_gamut(lab) { 255. } else { 70. }) as u8;
        }
    });
    buf
}

/// Evenly spaced stops, blended in OKLab. `t` is clamped to 0..1.
/// A Catmull-Rom curve through the stops: straight segments leave a visible crease at each stop.
pub fn ramp(stops: &[Lab], t: f32) -> Lab {
    let n = stops.len();
    let f = t.clamp(0., 1.) * (n - 1) as f32;
    let i = (f as usize).min(n - 2);
    let k = f - i as f32;
    std::array::from_fn(|c| {
        let (p1, p2) = (stops[i][c], stops[i + 1][c]);
        // Past either end, mirror the neighbour so the curve leaves in a straight line.
        let p0 = if i > 0 { stops[i - 1][c] } else { 2. * p1 - p2 };
        let p3 = if i + 2 < n { stops[i + 2][c] } else { 2. * p2 - p1 };
        0.5 * (2. * p1 + (p2 - p0) * k + (2. * p0 - 5. * p1 + 4. * p2 - p3) * k * k + (3. * p1 - p0 - 3. * p2 + p3) * k * k * k)
    })
}

/// A light-to-dark ramp through one colour, as hex stops.
pub fn mono(base: Rgb) -> Vec<String> {
    let [l, a, b] = to_lab(base);
    // (lightness, chroma factor): pale tint, the colour itself, deep shade
    [(0.96, 0.25), ((0.96 + l) / 2., 0.7), (l, 1.), ((l + 0.16) / 2., 0.8), (0.16, 0.5)]
        .iter()
        .map(|&(l, c)| to_hex(from_lab([l, a * c, b * c])))
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn oklab_round_trips() {
        for hex in ["#000000", "#FFFFFF", "#F08F90", "#1B294B", "#00FF00"] {
            assert_eq!(to_hex(from_lab(to_lab(parse_hex(hex).unwrap()))), hex);
        }
    }

    #[test]
    fn oklch_round_trips_and_maps_into_gamut() {
        for hex in ["#D29922", "#1B294B", "#F08F90", "#00FF00", "#808080"] {
            assert_eq!(to_hex(from_lch(to_lch(parse_hex(hex).unwrap()))), hex);
        }
        // the colour from the reference picker: hue 80, chroma 0.14, lightness 0.72
        assert_eq!(to_hex(from_lch([0.72, 0.14, 80.])), "#D29922");
        // far too much chroma: comes back showable, same hue and lightness, less chroma
        let [l, c, h] = to_lch(from_lch([0.7, 0.9, 30.]));
        assert!((l - 0.7).abs() < 0.01 && (h - 30.).abs() < 1.5 && c < 0.3 && c > 0.1, "{l} {c} {h}");
    }

    #[test]
    fn disc_is_clear_outside_opaque_at_the_grey_centre_and_faint_out_of_gamut() {
        let n = 64usize;
        let px = lch_disc(0.7, n as u32);
        assert_eq!(px.len(), n * n * 4);
        let alpha = |x: usize, y: usize| px[(y * n + x) * 4 + 3];
        assert_eq!(alpha(0, 0), 0);
        assert_eq!(alpha(n / 2, n / 2), 255);
        // near the rim on the right: chroma ~0.37 at hue 0 is outside sRGB at this lightness
        assert_eq!(alpha(n - 4, n / 2), 70);
        let c = &px[(n / 2 * n + n / 2) * 4..];
        assert!(c[0].abs_diff(c[1]) < 6 && c[1].abs_diff(c[2]) < 6, "centre should be grey: {:?}", &c[..3]);
    }

    #[test]
    fn white_is_lightness_one() {
        let [l, a, b] = to_lab([1., 1., 1.]);
        assert!((l - 1.).abs() < 1e-3 && a.abs() < 1e-3 && b.abs() < 1e-3);
    }

    #[test]
    fn bad_hex_is_rejected() {
        for s in ["", "#FFF", "#GGGGGG", "sakura"] {
            assert!(parse_hex(s).is_err(), "{s}");
        }
    }

    #[test]
    fn mono_runs_light_to_dark() {
        let ls: Vec<f32> = mono(parse_hex("#DB5A6B").unwrap()).iter().map(|h| to_lab(parse_hex(h).unwrap())[0]).collect();
        assert!(ls.windows(2).all(|p| p[0] > p[1]), "{ls:?}");
    }
}
