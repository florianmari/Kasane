#!/bin/sh
# Builds the Rust engine for Apple platforms and regenerates the Swift bindings.
# Output: apple/Gradient8Core.xcframework and apple/Generated/gradient8_core.swift
set -eu
cd "$(dirname "$0")/.."

# shortcut: Apple silicon only; add x86_64-apple-darwin and lipo the two if Intel Macs matter.
TARGETS="aarch64-apple-darwin aarch64-apple-ios aarch64-apple-ios-sim"
for target in $TARGETS; do
    cargo build --release -p gradient8-core --features ffi --target "$target"
done

GEN=apple/Generated
rm -rf "$GEN" apple/Gradient8Core.xcframework
cargo run --release -p gradient8-core --features ffi-bindgen --bin uniffi-bindgen -- \
    generate --library target/aarch64-apple-darwin/release/libgradient8_core.dylib \
    --language swift --out-dir "$GEN"

# An xcframework wants the C header and a file named module.modulemap in one folder.
mkdir "$GEN/Headers"
mv "$GEN"/*.h "$GEN/Headers/"
mv "$GEN"/*.modulemap "$GEN/Headers/module.modulemap"

set --
for target in $TARGETS; do
    set -- "$@" -library "target/$target/release/libgradient8_core.a" -headers "$GEN/Headers"
done
xcodebuild -create-xcframework "$@" -output apple/Gradient8Core.xcframework
