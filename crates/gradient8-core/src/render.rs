use crate::color::{self, Lab};
use crate::{Pattern, Spec, Style, hash01, resolve};
use rayon::prelude::*;

/// Length and direction of the CSS gradient line for `angle` in a w×h box.
/// Returns (sin, cos, length); the line runs through the centre.
pub(crate) fn gradient_line(angle: f32, w: f32, h: f32) -> (f32, f32, f32) {
    let (s, c) = angle.to_radians().sin_cos();
    (s, c, (w * s).abs() + (h * c).abs())
}

/// Air blob centres in 0..1, one per colour, placed by the seed.
pub(crate) fn air_points(spec: &Spec) -> Vec<[f32; 2]> {
    (0..spec.colors.len() as u32).map(|i| [hash01(i, 0, spec.seed), hash01(i, 1, spec.seed)]).collect()
}

/// Ordered-dither threshold in 0..1 for cell (x, y).
fn threshold(p: Pattern, x: u32, y: u32, seed: u32) -> f32 {
    let bayer = |levels: u32| {
        let v = (0..levels).fold(0, |v, i| (v << 2) | ((((x ^ y) >> i) & 1) << 1) | ((y >> i) & 1));
        (v as f32 + 0.5) / (1u32 << (2 * levels)) as f32
    };
    match p {
        Pattern::Bayer2 => bayer(1),
        Pattern::Bayer4 => bayer(2),
        Pattern::Bayer8 => bayer(3),
        Pattern::Dot => {
            let w = |v: u32| (v as f32 * std::f32::consts::TAU / 6.).cos();
            0.5 + (w(x) + w(y)) / 4.
        }
        Pattern::Lines => ((y % 4) as f32 + 0.5) / 4.,
        Pattern::Noise => hash01(x, y, seed),
    }
}

/// Renders `spec` to straight RGBA8, `width * height * 4` bytes, alpha 255.
// shortcut: the whole image is held in memory (16000x16000 is ~1 GB); write in strips if larger is needed.
pub fn render(spec: &Spec, width: u32, height: u32) -> Result<Vec<u8>, String> {
    if width == 0 || height == 0 {
        return Err("size must be at least 1x1".into());
    }
    let len = (width as usize).checked_mul(height as usize).and_then(|n| n.checked_mul(4)).ok_or("size is too large")?;
    let stops: Vec<Lab> = spec.colors.iter().map(|c| resolve(c).map(color::to_lab)).collect::<Result<_, _>>()?;
    if stops.len() < 2 {
        return Err(format!("'{}' needs at least 2 colours", spec.name));
    }

    let (w, h) = (width as f32, height as f32);
    let (sin, cos, line) = gradient_line(spec.angle, w, h);
    let along = move |x: f32, y: f32| 0.5 + ((x - w / 2.) * sin - (y - h / 2.) * cos) / line;
    let (cx, cy) = (spec.center_x * w, spec.center_y * h);
    let radius = cx.max(w - cx).hypot(cy.max(h - cy)).max(1.);
    let points = air_points(spec);
    let soft = 2. * spec.softness.max(0.01).powi(2);
    let cell = (w / spec.cells.max(1.)).max(1.);
    let grain_cell = (spec.grain_size * w / 2000.).max(1.);
    let (first, last) = (stops[0], stops[stops.len() - 1]);

    let shade = |x: f32, y: f32| -> Lab {
        match spec.style {
            Style::Linear => color::ramp(&stops, along(x, y)),
            Style::Radial => color::ramp(&stops, (x - cx).hypot(y - cy) / radius),
            Style::Air => {
                let d: Vec<f32> = points.iter().map(|p| (x / w - p[0]).powi(2) + (y / h - p[1]).powi(2)).collect();
                // Subtracting the nearest distance keeps the weights from all underflowing to zero.
                let near = d.iter().copied().fold(f32::MAX, f32::min);
                let (mut sum, mut total) = ([0f32; 3], 0f32);
                for (d, s) in d.iter().zip(&stops) {
                    let k = (-(d - near) / soft).exp();
                    total += k;
                    for c in 0..3 {
                        sum[c] += s[c] * k;
                    }
                }
                sum.map(|v| v / total)
            }
            Style::Dither => {
                let (gx, gy) = ((x / cell) as u32, (y / cell) as u32);
                let t = along((gx as f32 + 0.5) * cell, (gy as f32 + 0.5) * cell);
                if t > threshold(spec.pattern, gx, gy, spec.seed) { last } else { first }
            }
        }
    };

    let mut buf = vec![0u8; len];
    buf.par_chunks_mut(width as usize * 4).enumerate().for_each(|(y, row)| {
        let y = y as u32;
        for (x, px) in row.chunks_exact_mut(4).enumerate() {
            let x = x as u32;
            let mut rgb = color::from_lab(shade(x as f32 + 0.5, y as f32 + 0.5));
            if spec.grain > 0. {
                let (gx, gy) = ((x as f32 / grain_cell) as u32, (y as f32 / grain_cell) as u32);
                // Two uniform samples summed give a triangular distribution, which reads as film grain.
                let noise = |k: u32| hash01(gx, gy, spec.seed ^ k) + hash01(gx, gy, spec.seed ^ (k + 1)) - 1.;
                let n = [noise(0x10), noise(0x20), noise(0x30)];
                for c in 0..3 {
                    rgb[c] += n[if spec.grain_mono { 0 } else { c }] * spec.grain * 0.2;
                }
            }
            // A random rounding offset hides 8-bit banding; dither keeps its two exact colours.
            let round = if spec.style == Style::Dither { 0.5 } else { hash01(x, y, spec.seed ^ 0x99) };
            for c in 0..3 {
                px[c] = (rgb[c] * 255. + round).clamp(0., 255.) as u8;
            }
            px[3] = 255;
        }
    });
    Ok(buf)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn spec(style: Style, colors: &[&str]) -> Spec {
        Spec { style, colors: colors.iter().map(|s| s.to_string()).collect(), ..Spec::default() }
    }

    fn close(a: &[u8], b: [u8; 3], tol: i32) -> bool {
        (0..3).all(|c| (a[c] as i32 - b[c] as i32).abs() <= tol)
    }

    #[test]
    fn same_spec_gives_identical_bytes() {
        for style in [Style::Linear, Style::Radial, Style::Air, Style::Dither] {
            let s = Spec { grain: 0.4, ..spec(style, &["#FF0000", "#0000FF", "#00FF88"]) };
            assert_eq!(render(&s, 64, 48).unwrap(), render(&s, 64, 48).unwrap());
        }
    }

    #[test]
    fn linear_ends_match_the_stops() {
        let s = Spec { angle: 90., ..spec(Style::Linear, &["#C93756", "#1B294B"]) };
        let px = render(&s, 400, 2).unwrap();
        assert!(close(&px[0..3], [0xC9, 0x37, 0x56], 2), "{:?}", &px[0..3]);
        assert!(close(&px[399 * 4..], [0x1B, 0x29, 0x4B], 2), "{:?}", &px[399 * 4..]);
    }

    #[test]
    fn angle_follows_css() {
        // 180deg runs top to bottom: first colour on the top row.
        let px = render(&spec(Style::Linear, &["#FFFFFF", "#000000"]), 2, 200).unwrap();
        assert!(px[0] > 250 && px[199 * 2 * 4] < 5);
    }

    #[test]
    fn output_is_the_same_picture_at_any_size() {
        for style in [Style::Linear, Style::Radial, Style::Air] {
            let s = Spec { angle: 37., ..spec(style, &["#F08F90", "#1B294B", "#FFD86B"]) };
            let (small, big) = (render(&s, 64, 64).unwrap(), render(&s, 256, 256).unwrap());
            for y in 0..64 {
                for x in 0..64 {
                    // centre of the small pixel falls on the corner of big pixel (4x+2, 4y+2)
                    let (a, b) = (&small[(y * 64 + x) * 4..], &big[((y * 4 + 2) * 256 + x * 4 + 2) * 4..]);
                    assert!(close(a, [b[0], b[1], b[2]], 6), "{style:?} at {x},{y}: {:?} vs {:?}", &a[..3], &b[..3]);
                }
            }
        }
    }

    #[test]
    fn dither_uses_exactly_two_colours() {
        for pattern in [Pattern::Bayer2, Pattern::Bayer4, Pattern::Bayer8, Pattern::Dot, Pattern::Lines, Pattern::Noise] {
            let s = Spec { pattern, cells: 32., angle: 90., ..spec(Style::Dither, &["#F0E0D0", "#102030"]) };
            let px = render(&s, 128, 128).unwrap();
            let mut seen: Vec<[u8; 3]> = px.chunks_exact(4).map(|p| [p[0], p[1], p[2]]).collect();
            seen.sort();
            seen.dedup();
            assert_eq!(seen, [[0x10, 0x20, 0x30], [0xF0, 0xE0, 0xD0]], "{pattern:?}");
        }
    }

    #[test]
    fn bayer_matrices_hold_each_threshold_once() {
        for (p, n) in [(Pattern::Bayer2, 2), (Pattern::Bayer4, 4), (Pattern::Bayer8, 8)] {
            let mut v: Vec<u32> = (0..n * n).map(|i| (threshold(p, i % n, i / n, 0) * (n * n) as f32) as u32).collect();
            v.sort();
            assert_eq!(v, (0..n * n).collect::<Vec<_>>());
        }
        assert_eq!(threshold(Pattern::Bayer2, 1, 0, 0), 2.5 / 4.);
    }

    #[test]
    fn grain_changes_pixels_and_seed_changes_grain() {
        let plain = spec(Style::Linear, &["#808080", "#808080"]);
        let grainy = Spec { grain: 0.5, ..plain.clone() };
        let other = Spec { seed: 2, ..grainy.clone() };
        let (a, b, c) = (render(&plain, 32, 32).unwrap(), render(&grainy, 32, 32).unwrap(), render(&other, 32, 32).unwrap());
        assert!(a != b && b != c);
        // mono grain keeps pixels neutral
        assert!(b.chunks_exact(4).all(|p| p[0].abs_diff(p[1]) <= 1 && p[1].abs_diff(p[2]) <= 1));
    }

    #[test]
    fn bad_input_is_an_error() {
        assert!(render(&spec(Style::Linear, &["#000000"]), 8, 8).is_err());
        assert!(render(&spec(Style::Linear, &["#000000", "nope"]), 8, 8).is_err());
        assert!(render(&spec(Style::Linear, &["#000000", "#FFFFFF"]), 0, 8).is_err());
    }
}
