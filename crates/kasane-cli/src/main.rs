use clap::{Args, Parser, Subcommand};
use kasane_core::export::{Format, export};
use kasane_core::{Pattern, Spec, Style, hash01, mono, palette, parse_enum, presets, sizes};
use std::path::PathBuf;
use std::process::ExitCode;

#[derive(Parser)]
#[command(name = "kasane", version, about = "Generate gradients from traditional and app colour collections, at any size")]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Subcommand)]
enum Command {
    /// List the built-in presets, colours or sizes
    List {
        /// presets, colors or sizes
        #[arg(default_value = "presets")]
        what: String,
    },
    /// Render one or many gradients to files
    Render(Box<Render>),
}

#[derive(Args)]
struct Render {
    /// Built-in preset name (repeatable)
    #[arg(long)]
    preset: Vec<String>,
    /// Every built-in preset
    #[arg(long)]
    all: bool,
    /// With --all, only this family: app, japanese, wada or korean
    #[arg(long)]
    family: Option<String>,
    /// A gradient JSON file, as written by `--format json` (repeatable)
    #[arg(long)]
    spec: Vec<PathBuf>,
    /// Light-to-dark gradient through one colour: a palette id, #RRGGBB, or `all` (repeatable)
    #[arg(long)]
    mono: Vec<String>,
    /// Generate this many random gradients from the palette
    #[arg(long)]
    random: Option<u32>,
    /// Build a gradient from these colours: palette ids or #RRGGBB
    #[arg(long, value_delimiter = ',')]
    colors: Vec<String>,

    /// linear, radial, air or dither (overrides the gradient's own)
    #[arg(long, value_parser = parse_enum::<Style>)]
    style: Option<Style>,
    /// Degrees; 0 points up, 90 points right
    #[arg(long)]
    angle: Option<f32>,
    /// Air blob radius, about 0.1 to 0.6
    #[arg(long)]
    softness: Option<f32>,
    /// bayer2, bayer4, bayer8, dot, lines or noise
    #[arg(long, value_parser = parse_enum::<Pattern>)]
    pattern: Option<Pattern>,
    /// Dither cells across the width
    #[arg(long)]
    cells: Option<f32>,
    /// Grain strength, 0 to 1
    #[arg(long)]
    grain: Option<f32>,
    /// Grain cell size in pixels on a 2000 px wide image
    #[arg(long)]
    grain_size: Option<f32>,
    /// Coloured grain instead of monochrome
    #[arg(long)]
    color_grain: bool,
    #[arg(long)]
    seed: Option<u32>,

    /// WIDTHxHEIGHT or a size name; several allowed
    #[arg(long, value_delimiter = ',', default_value = "2000x2000")]
    size: Vec<String>,
    /// png, jpg, tiff, svg, css, swift or json; several allowed
    #[arg(long, value_delimiter = ',', default_value = "png", value_parser = parse_enum::<Format>)]
    format: Vec<Format>,
    /// Output directory
    #[arg(short, long, default_value = "out")]
    out: PathBuf,
}

fn main() -> ExitCode {
    let result = match Cli::parse().command {
        Command::List { what } => list(&what),
        Command::Render(r) => run(*r),
    };
    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("error: {e}");
            ExitCode::FAILURE
        }
    }
}

fn list(what: &str) -> Result<(), String> {
    match what {
        "presets" => presets().iter().for_each(|p| println!("{:<16} {:<9} {:<7} {}", p.name, p.family, format!("{:?}", p.style).to_lowercase(), p.colors.join(" "))),
        "colors" | "colours" => palette().iter().for_each(|c| println!("{:<26} {:<9} {}  {}  {}", c.id, c.family, c.hex, c.native, c.english)),
        "sizes" => sizes::SIZES.iter().for_each(|(n, w, h)| println!("{n:<20} {w}x{h}")),
        _ => return Err(format!("cannot list '{what}': use presets, colors or sizes")),
    }
    Ok(())
}

fn run(r: Render) -> Result<(), String> {
    let mut specs: Vec<Spec> = Vec::new();
    for name in &r.preset {
        let found = presets().iter().find(|p| &p.name == name);
        specs.push(found.cloned().ok_or(format!("no preset named '{name}' (see `kasane list presets`)"))?);
    }
    if r.all {
        if let Some(f) = &r.family
            && !kasane_core::FAMILIES.iter().any(|(id, _)| id == f)
        {
            return Err(format!("no family named '{f}': use app, japanese, wada or korean"));
        }
        specs.extend(presets().iter().filter(|p| r.family.as_ref().is_none_or(|f| &p.family == f)).cloned());
    }
    for path in &r.spec {
        let text = std::fs::read_to_string(path).map_err(|e| format!("{}: {e}", path.display()))?;
        specs.push(serde_json::from_str(&text).map_err(|e| format!("{}: {e}", path.display()))?);
    }
    for m in &r.mono {
        if m == "all" {
            for c in palette() {
                specs.push(mono(&c.id)?);
            }
        } else {
            specs.push(mono(m)?);
        }
    }
    let seed = r.seed.unwrap_or(1);
    for i in 0..r.random.unwrap_or(0) {
        specs.push(random(seed, i));
    }
    if !r.colors.is_empty() {
        specs.push(Spec { name: "custom".into(), colors: r.colors.clone(), ..Spec::default() });
    }
    if specs.is_empty() {
        return Err("nothing to render: pass --preset, --all, --spec, --mono, --random or --colors".into());
    }

    for s in &mut specs {
        s.style = r.style.unwrap_or(s.style);
        s.angle = r.angle.unwrap_or(s.angle);
        s.softness = r.softness.unwrap_or(s.softness);
        s.pattern = r.pattern.unwrap_or(s.pattern);
        s.cells = r.cells.unwrap_or(s.cells);
        s.grain = r.grain.unwrap_or(s.grain);
        s.grain_size = r.grain_size.unwrap_or(s.grain_size);
        s.grain_mono &= !r.color_grain;
        // --random already folds the seed into each gradient
        if r.random.is_none() {
            s.seed = r.seed.unwrap_or(s.seed);
        }
    }
    let dims = r.size.iter().map(|s| sizes::parse(s)).collect::<Result<Vec<_>, _>>()?;
    std::fs::create_dir_all(&r.out).map_err(|e| format!("{}: {e}", r.out.display()))?;

    let (mut written, mut skipped) = (0, 0);
    for s in &specs {
        for &(w, h) in &dims {
            for &f in &r.format {
                let path = r.out.join(format!("{}-{w}x{h}.{}", s.name, f.extension()));
                match export(s, w, h, f, &path) {
                    Ok(()) => {
                        written += 1;
                        println!("{}", path.display());
                    }
                    Err(e) => {
                        skipped += 1;
                        eprintln!("skipped {}: {e}", path.display());
                    }
                }
            }
        }
    }
    eprintln!("{written} written, {skipped} skipped");
    if written == 0 { Err("no files were written".into()) } else { Ok(()) }
}

/// A gradient of 2 to 4 palette colours, fully determined by (seed, index).
fn random(seed: u32, index: u32) -> Spec {
    let roll = |k: u32| hash01(index, k, seed);
    let pick = |k: u32| palette()[(roll(k) * palette().len() as f32) as usize % palette().len()].id.clone();
    let style = [Style::Linear, Style::Radial, Style::Air, Style::Dither][(roll(0) * 4.) as usize % 4];
    let count = if style == Style::Dither { 2 } else { 2 + (roll(1) * 3.) as u32 % 3 };
    Spec {
        name: format!("random-{seed}-{index}"),
        style,
        colors: (0..count).map(|c| pick(10 + c)).collect(),
        angle: (roll(2) * 360.).round(),
        center_x: roll(3),
        center_y: roll(4),
        softness: 0.2 + roll(5) * 0.25,
        seed: seed.wrapping_mul(7919).wrapping_add(index),
        ..Spec::default()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cli_definition_is_valid() {
        use clap::CommandFactory;
        Cli::command().debug_assert();
    }

    #[test]
    fn random_is_repeatable_and_renderable() {
        for i in 0..50 {
            let s = random(7, i);
            assert_eq!(s, random(7, i));
            kasane_core::render(&s, 8, 8).unwrap();
        }
        assert_ne!(random(7, 0).colors, random(8, 0).colors);
    }
}
