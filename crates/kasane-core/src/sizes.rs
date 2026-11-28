//! Named output sizes in pixels (portrait for handhelds, landscape for screens).

pub const SIZES: &[(&str, u32, u32)] = &[
    ("iphone-se", 750, 1334),
    ("iphone-16e", 1170, 2532),
    ("iphone-16", 1179, 2556),
    ("iphone-16-plus", 1290, 2796),
    ("iphone-16-pro", 1206, 2622),
    ("iphone-16-pro-max", 1320, 2868),
    ("iphone-17", 1206, 2622),
    ("iphone-air", 1260, 2736),
    ("iphone-17-pro", 1206, 2622),
    ("iphone-17-pro-max", 1320, 2868),
    ("iphone-18-pro", 1206, 2622),
    ("iphone-18-pro-max", 1320, 2868),
    // the foldable: inner display unfolded, outer display folded
    ("iphone-duo-open", 1878, 2670),
    ("iphone-duo-closed", 1398, 2034),
    ("ipad-mini", 1488, 2266),
    ("ipad-11", 1640, 2360),
    ("ipad-air-13", 2048, 2732),
    ("ipad-pro-11", 1668, 2420),
    ("ipad-pro-13", 2064, 2752),
    ("watch-ultra", 410, 502),
    ("macbook-air-13", 2560, 1664),
    ("macbook-air-15", 2880, 1864),
    ("macbook-pro-14", 3024, 1964),
    ("macbook-pro-16", 3456, 2234),
    ("imac-24", 4480, 2520),
    ("studio-display", 5120, 2880),
    ("pro-display-xdr", 6016, 3384),
    ("hd", 1920, 1080),
    ("4k", 3840, 2160),
    ("5k", 5120, 2880),
    ("8k", 7680, 4320),
    ("square", 2000, 2000),
    ("instagram-square", 1080, 1080),
    ("instagram-portrait", 1080, 1350),
    ("story", 1080, 1920),
    ("og-image", 1200, 630),
];

/// A size name from `SIZES`, or `WIDTHxHEIGHT`.
pub fn parse(s: &str) -> Result<(u32, u32), String> {
    let s = s.trim().to_lowercase();
    if let Some(&(_, w, h)) = SIZES.iter().find(|(name, ..)| *name == s) {
        return Ok((w, h));
    }
    let bad = || format!("'{s}' is not a size: use WIDTHxHEIGHT (e.g. 8000x8000) or a name from `kasane list sizes`");
    let (w, h) = s.split_once('x').ok_or_else(bad)?;
    match (w.parse::<u32>(), h.parse::<u32>()) {
        (Ok(w), Ok(h)) if w > 0 && h > 0 => Ok((w, h)),
        _ => Err(bad()),
    }
}

#[cfg(test)]
mod tests {
    use super::parse;

    #[test]
    fn parses_names_and_dimensions() {
        assert_eq!(parse("iphone-17-pro"), Ok((1206, 2622)));
        assert_eq!(parse("iphone-duo-open"), Ok((1878, 2670)));
        assert_eq!(parse("iphone-duo-closed"), Ok((1398, 2034)));
        assert_eq!(parse("8000x8000"), Ok((8000, 8000)));
        assert_eq!(parse(" 4K "), Ok((3840, 2160)));
        for bad in ["", "big", "0x100", "100x", "100x-5", "1e3x10"] {
            assert!(parse(bad).is_err(), "{bad}");
        }
    }
}
