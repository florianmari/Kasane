#!/bin/sh
# Builds the Rust engine for Apple platforms and regenerates the Swift bindings.
# Output: apple/KasaneCore.xcframework and apple/Generated/kasane_core.swift
set -eu
cd "$(dirname "$0")/.."

# shortcut: Apple silicon only; add x86_64-apple-darwin and lipo the two if Intel Macs matter.
TARGETS="aarch64-apple-darwin aarch64-apple-ios aarch64-apple-ios-sim"
for target in $TARGETS; do
    cargo build --release -p kasane-core --features ffi --target "$target"
done

# The command line tool, copied into the Mac app (Kasane > Install Command Line Tool).
cargo build --release -p kasane-cli --target aarch64-apple-darwin

GEN=apple/Generated
rm -rf "$GEN" apple/KasaneCore.xcframework
cargo run --release -p kasane-core --features ffi-bindgen --bin uniffi-bindgen -- \
    generate --library target/aarch64-apple-darwin/release/libkasane_core.dylib \
    --language swift --out-dir "$GEN"

# An xcframework wants the C header and a file named module.modulemap in one folder.
mkdir "$GEN/Headers"
mv "$GEN"/*.h "$GEN/Headers/"
mv "$GEN"/*.modulemap "$GEN/Headers/module.modulemap"

set --
for target in $TARGETS; do
    set -- "$@" -library "target/$target/release/libkasane_core.a" -headers "$GEN/Headers"
done
xcodebuild -create-xcframework "$@" -output apple/KasaneCore.xcframework
