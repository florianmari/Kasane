#!/bin/sh
# Regenerates apple/Assets.xcassets/AppIcon.appiconset. The gradients come from the engine itself.
set -eu
cd "$(dirname "$0")/../.."
TMP=$(mktemp -d)
SET=apple/Assets.xcassets/AppIcon.appiconset

cargo run -q --release -p kasane-cli -- render --colors kon,konkikyo,fuji-iro,akebono-iro,tamago-iro \
    --angle 180 --grain 0.1 --grain-size 2 --size 1024x1024 -o "$TMP/sky"
cargo run -q --release -p kasane-cli -- render --colors torinoko-iro,tamago-iro,shu-iro \
    --angle 180 --size 512x512 -o "$TMP/sun"
swift apple/Icon/compose.swift "$TMP/sky/custom-1024x1024.png" "$TMP/sun/custom-512x512.png" "$TMP/icon.png"
swift apple/Icon/compose.swift "$TMP/sky/custom-1024x1024.png" "$TMP/sun/custom-512x512.png" "$TMP/icon-ios.png" full

rm -rf "$SET"
mkdir -p "$SET"
for px in 16 32 64 128 256 512 1024; do
    sips -z $px $px "$TMP/icon.png" --out "$SET/icon-$px.png" >/dev/null
done
cp "$TMP/icon-ios.png" "$SET/icon-ios-1024.png"
cat > "$SET/Contents.json" <<'JSON'
{
  "images" : [
    { "idiom" : "mac", "size" : "16x16", "scale" : "1x", "filename" : "icon-16.png" },
    { "idiom" : "mac", "size" : "16x16", "scale" : "2x", "filename" : "icon-32.png" },
    { "idiom" : "mac", "size" : "32x32", "scale" : "1x", "filename" : "icon-32.png" },
    { "idiom" : "mac", "size" : "32x32", "scale" : "2x", "filename" : "icon-64.png" },
    { "idiom" : "mac", "size" : "128x128", "scale" : "1x", "filename" : "icon-128.png" },
    { "idiom" : "mac", "size" : "128x128", "scale" : "2x", "filename" : "icon-256.png" },
    { "idiom" : "mac", "size" : "256x256", "scale" : "1x", "filename" : "icon-256.png" },
    { "idiom" : "mac", "size" : "256x256", "scale" : "2x", "filename" : "icon-512.png" },
    { "idiom" : "mac", "size" : "512x512", "scale" : "1x", "filename" : "icon-512.png" },
    { "idiom" : "mac", "size" : "512x512", "scale" : "2x", "filename" : "icon-1024.png" },
    { "idiom" : "universal", "platform" : "ios", "size" : "1024x1024", "filename" : "icon-ios-1024.png" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON
printf '{\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n' > apple/Assets.xcassets/Contents.json
rm -rf "$TMP"
echo "wrote $SET"
