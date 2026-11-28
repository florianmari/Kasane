# Kasane

Gradients from traditional colour collections, with grain, at any size.

Kasane (襲) is the Heian court art of layering colours. This is a native macOS app, a command-line
tool and a Rust engine for making gradients out of colours that have names and histories, and
exporting them as images or as code.

![Kasane showing a dawn gradient built from five traditional Japanese colours, with the OKLCH picker](docs/screenshot.png)

## What it does

- **Four styles.** Linear, radial, *air* (soft blended colour fields) and *dither* (two colours
  through six ordered patterns). Film grain goes on top of any of them.
- **Four colour families**, each with colours and ready-made gradients:

  | Family | Colours | Gradients | What it is |
  | --- | --- | --- | --- |
  | App | 43 | 29 | Subtle washes, pastel blends and dark-mode tones for interfaces |
  | Japanese | 224 | 45 | Traditional Japanese colours, with kanji and meanings |
  | Sanzo Wada | 159 | 348 | Every combination from *A Dictionary of Color Combinations* |
  | Korean | 30 | 12 | Obangsaek, ogansaek and dancheong pigment names |

- **Smooth blending.** Colours are mixed in OKLab along a curve through the stops, then dithered
  to 8 bits, so gradients do not band or crease.
- **Any size.** Device presets from iPhone and iPad to Pro Display XDR, or any width × height.
  A 16 000 × 16 000 PNG takes about four seconds on an M-series Mac.
- **Seven export formats.** PNG, JPG and TIFF images; SVG, CSS and SwiftUI code; JSON presets.
- **Collections.** Save your own gradients into named collections in the Saved tab. Built-in
  presets are never changed: saving one makes a copy. Each saved gradient is a JSON preset file
  under `Application Support/Kasane/Collections`, so `kasane render --spec` reads it too.
- **Three colour pickers** in a panel beside the gradient, so the artwork is never covered: OKLCH
  with a gamut disc, a saturation/brightness square, and a hue wheel.

![An air gradient in hydrangea colours, with the hue wheel picker](docs/picker.png)

## Install

Download `Kasane.zip` from the [latest release](../../releases/latest), unzip it and move
`Kasane.app` to Applications. It needs macOS 26 on Apple silicon.

The app is signed with a Developer ID and notarised by Apple, so it opens normally.

The `kasane` command is inside the app: choose **Kasane > Install Command Line Tool…** to link it
into `/usr/local/bin`.

There is an iPhone and iPad app too, built from the same sources (target `Kasane-iOS`). It is not
on the App Store; see *Build from source*.

## Command line

```sh
kasane list presets                 # also: colors, sizes
kasane render --preset yoake --size iphone-18-pro --grain 0.2
kasane render --all --family wada --size 4k -o out/
kasane render --colors ai-iro,#F5F2E8 --style dither --pattern bayer8 --format png
kasane render --random 200 --seed 7 --size 1000x1000
kasane render --mono ai-iro --format swift,css,svg
```

`--size` and `--format` take several values, so one run can produce every preset at every size.
Colours are palette ids (`kasane list colors`) or `#RRGGBB`.

## Use it from Claude

`skills/kasane` is a [Claude skill](https://code.claude.com/docs/en/skills) that teaches Claude to
drive the `kasane` command: ask for "a calm dark wallpaper for my iPhone" or "a pastel hero
background and its CSS" and it picks colours, renders, checks the result and hands you the file.

```sh
cp -R skills/kasane ~/.claude/skills/      # needs the `kasane` command on your PATH
```

## Build from source

You need Rust 1.88 or later, Xcode 26 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
cargo test --workspace --features kasane-core/ffi   # engine and CLI tests
cargo build --release -p kasane-cli                 # the `kasane` command

./apple/build-rust.sh                               # engine for macOS and iOS, plus Swift bindings
cd apple && xcodegen && open Kasane.xcodeproj       # then build and run in Xcode
```

`apple/release.sh` builds a Developer ID-signed, notarised `Kasane.zip`; its header says what it needs.
`apple/ota.sh` builds the iOS app for your own registered devices and serves it for install over
Tailscale.

`build-rust.sh` needs the `aarch64-apple-darwin`, `aarch64-apple-ios` and `aarch64-apple-ios-sim`
Rust targets (`rustup target add …`).

## How it is put together

```
crates/kasane-core   The engine: colour maths, rendering, export, colour and preset data.
                     Optional UniFFI bindings (feature `ffi`).
crates/kasane-cli    The `kasane` command.
apple/               The SwiftUI app for macOS, iPhone and iPad. It calls the engine through
                     UniFFI for every pixel.
```

The engine has no knowledge of the app, so the same crate sits under the Mac and iOS apps; the
build script compiles it for macOS, iPhone and the simulator.

## Limits

- An export is held in memory while it is written: 16 000 × 16 000 needs about 1.3 GB.
- SVG, CSS and SwiftUI output is exact for linear and radial gradients and approximate for air.
  Dither and grain only exist as pixels, so those export as images.
- Images are 8-bit. Apple silicon only.

## Credits

Colour data sources and licences are in
[`crates/kasane-core/data/NOTICE.md`](crates/kasane-core/data/NOTICE.md): Japanese colours from
Wikipedia; Sanzo Wada's combinations from Matt DesLauriers' MIT-licensed dataset, originally
compiled by Dain M. Blodorn Kim; the Korean values and the App family are this project's own.
