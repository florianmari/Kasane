---
name: kasane
description: Generate gradient backgrounds and wallpapers with the `kasane` command-line tool. Use when the user asks for a gradient, wallpaper, background image, hero or splash background, app or lock-screen backdrop, grainy or dithered texture, or gradient code (CSS, SwiftUI, SVG) — for example "make me a calm dark wallpaper for my iPhone", "a soft pastel background for the landing page", "a gradient in traditional Japanese colours", "export this gradient as SwiftUI". Covers presets, custom colours, linear / radial / air / dither styles, film grain, device sizes and batch rendering.
---

# Kasane

`kasane` renders gradients to image files or code. You choose colours and a style; it writes the
file. Work in three steps: choose, render, look.

## 0. Check it is installed

```sh
kasane --version
```

If the command is missing, tell the user and offer either: download `kasane-cli-macos-arm64.tar.gz`
from https://github.com/florianmari/Kasane/releases/latest and put `kasane` on the PATH, or, inside
a clone of the repository, `cargo install --path crates/kasane-cli`. Do not try to draw the gradient
some other way.

## 1. Choose

**A ready-made gradient** is usually the best start. There are 434 in four families:

| Family | Count | Use it for |
| --- | --- | --- |
| `app` | 29 | Interfaces: near-white washes, soft pastel blends, quiet dark-mode tones |
| `japanese` | 45 | Wallpapers and artwork: dawn, dusk, indigo, maple, moss |
| `wada` | 348 | Sanzo Wada's 1930s colour combinations, named `wada-001` to `wada-348` |
| `korean` | 12 | Obangsaek, dancheong and hanbok palettes |

```sh
kasane list presets                    # name, family, style, colours
kasane list presets | grep ' app '     # one family
kasane list colors | grep -i indigo    # find colours by name or meaning
```

Pick by reading the colour names in the listing; they are descriptive (`sky-mist`, `ink`,
`blue-deep`, `sakura-iro`). Good starting points:

- Light, subtle, for a UI: `first-light`, `clean-sky`, `warm-paper`, `pastel-air`, `sea-glass`
- Dark, subtle, for a UI: `midnight`, `deep-space`, `aurora`, `nebula`, `graphite`
- Vivid wallpaper: `yoake` (dawn), `yuyake` (sunset), `ai-zome` (indigo), `ajisai` (hydrangea), `hanabi`

**Your own colours**: pass 2 to 6 with `--colors`, as palette ids or `#RRGGBB`, in order.

```sh
kasane render --colors ink,blue-deep,iris-deep --style air
kasane render --colors '#0B1020,#3B2A6B,#E8A87C'
```

**Shades of one colour**: `--mono <colour>` builds a light-to-dark gradient from it.

## 2. Render

```sh
kasane render --preset yoake --size iphone-18-pro --grain 0.15 -o ~/Pictures/Kasane
```

It prints the path of each file written. Files are named `<name>-<width>x<height>.<format>`.
Always pass `-o`; the default is `./out`.

| Flag | Meaning |
| --- | --- |
| `--preset NAME` | A built-in gradient. Repeatable. |
| `--colors a,b,c` | Your own colours. The file is named `custom-…`. |
| `--mono COLOUR` | Light-to-dark shades of one colour. |
| `--style` | `linear`, `radial`, `air` (soft blended fields) or `dither` (two colours, a dot pattern). Overrides the preset's own. |
| `--angle DEG` | Linear and dither. `0` runs bottom to top, `90` left to right, `180` top to bottom (first colour at the top). |
| `--softness N` | Air only, 0.1 to 0.6. Lower is patchier, higher is smoother. |
| `--seed N` | Air: a different arrangement of the colour fields. Try a few. |
| `--pattern` | Dither only: `bayer2`, `bayer4`, `bayer8`, `dot`, `lines`, `noise`. |
| `--cells N` | Dither only: dots across the width, 16 to 400. |
| `--grain N` | Film grain, 0 to 1. `0.1`–`0.2` is subtle, `0.4` is heavy. |
| `--grain-size N` | Grain coarseness, 1 to 8. |
| `--size` | `WIDTHxHEIGHT` or a name. Several allowed, comma-separated. |
| `--format` | `png` (default), `jpg`, `tiff`, `svg`, `css`, `swift`, `json`. Several allowed. |

**Sizes.** `kasane list sizes` shows every name. Common ones: `iphone-18-pro`,
`iphone-18-pro-max`, `iphone-duo-open`, `iphone-duo-closed`, `ipad-pro-13`, `macbook-pro-14`,
`macbook-pro-16`, `studio-display`, `4k`, `5k`, `og-image` (1200×630), `story` (1080×1920).
Phones and tablets are portrait; for landscape give the pixels yourself, e.g. `2622x1206`.
If the user names a device that is not listed, look up its pixel resolution rather than guessing.

**Code instead of an image.** `--format css`, `swift` or `svg` writes a text file; read it and
give the user the code. These cannot express `dither` or grain: the command skips them and says
so. In that case export an image, or drop the grain and say that you did.

**Many at once.**

```sh
kasane render --all --family app --size iphone-18-pro,macbook-pro-16 -o out/   # every app preset, two sizes
kasane render --random 20 --seed 3 --style air --size 4k -o out/               # 20 variations to choose from
```

**Full control.** `--format json` writes a gradient as JSON; edit it and render it back with
`--spec file.json`. This is the only way to set a radial gradient's centre (`center_x`,
`center_y`, each 0 to 1; `center_y: 1.0` puts the glow at the bottom edge).

## 3. Look

Open the PNG you made (read the image file) before telling the user it is done. Check that it
matches what they asked for: light or dark, calm or vivid, the right orientation. If it is off,
change one thing and render again. Typical fixes:

- Too busy → fewer colours, or `--style linear`, or raise `--softness`.
- Too flat → add `--grain 0.12`, or switch to `--style air` and try other `--seed` values.
- Wrong direction → change `--angle`.
- Text will sit on it → prefer the `app` family; keep grain at or below `0.15`.

Then tell the user where the file is. If they gave no size, ask what it is for or default to
`4k` for a desktop and `iphone-18-pro` for a phone.

## Examples

"A calm dark wallpaper for my iPhone":
```sh
kasane render --colors ink,blue-deep,iris-deep --style air --size iphone-18-pro --grain 0.12 -o ~/Pictures/Kasane
```

"A soft pastel hero background, and the CSS for it":
```sh
kasane render --preset pastel-air --size 2880x1600 -o out/
kasane render --preset first-light --format css -o out/     # linear, so the CSS is exact
```

"Something like a Japanese sunset, grainy, for a 16-inch MacBook":
```sh
kasane render --preset yuyake --size macbook-pro-16 --grain 0.25 --grain-size 2 -o ~/Pictures/Kasane
```
