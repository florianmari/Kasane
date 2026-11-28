#!/bin/sh
# Builds a development-signed iOS build of Kasane and serves it to your own devices over Tailscale.
# Open the printed link in Safari on a device that is on your tailnet and registered
# in your Apple developer account, then tap Install. Ctrl-C stops the server.
# The device needs Developer Mode on (Settings > Privacy & Security).
#
# shortcut: development signing, because the identifier app.kasane.Kasane is taken on Apple's side and
# an ad hoc profile needs one you own; with your own identifier, run with METHOD=release-testing.
#
# Needs an "Apple Distribution" certificate (read for your team ID), an account signed in to Xcode, Tailscale
# with HTTPS certificates on (iOS only installs over HTTPS), and python3.
# To remove the Tailscale route afterwards:  tailscale serve --set-path /kasane off
set -eu
cd "$(dirname "$0")"
OUT=build/ota
ARCHIVE=build/Kasane-iOS.xcarchive
PORT=${PORT:-8812}
METHOD=${METHOD:-debugging}

TEAM=$(security find-identity -v -p codesigning | sed -n 's/.*"Apple Distribution: .*(\([A-Z0-9]*\))".*/\1/p' | head -1)
[ -n "$TEAM" ] || { echo "error: no Apple Distribution certificate in the keychain" >&2; exit 1; }
HOST=$(tailscale status --json | plutil -extract Self.DNSName raw -o - - | sed 's/\.$//')
[ -n "$HOST" ] || { echo "error: Tailscale is not running" >&2; exit 1; }
BASE="https://$HOST/kasane"

[ "${SKIP_RUST:-}" = 1 ] || ./build-rust.sh
xcodegen generate
xcodebuild -project Kasane.xcodeproj -scheme Kasane-iOS -configuration Release -derivedDataPath build \
    -destination generic/platform=iOS -archivePath "$ARCHIVE" \
    DEVELOPMENT_TEAM="$TEAM" -allowProvisioningUpdates archive

rm -rf "$OUT"
mkdir -p "$OUT"
cat > build/ota-options.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>method</key><string>$METHOD</string>
    <key>teamID</key><string>$TEAM</string>
    <key>signingStyle</key><string>automatic</string>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT" \
    -exportOptionsPlist build/ota-options.plist -allowProvisioningUpdates

INFO="$ARCHIVE/Products/Applications/Kasane.app/Info.plist"
VERSION=$(plutil -extract CFBundleShortVersionString raw "$INFO")
BUNDLE=$(plutil -extract CFBundleIdentifier raw "$INFO")
cat > "$OUT/manifest.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>items</key><array><dict>
    <key>assets</key><array><dict>
        <key>kind</key><string>software-package</string>
        <key>url</key><string>$BASE/Kasane.ipa</string>
    </dict></array>
    <key>metadata</key><dict>
        <key>bundle-identifier</key><string>$BUNDLE</string>
        <key>bundle-version</key><string>$VERSION</string>
        <key>kind</key><string>software</string>
        <key>title</key><string>Kasane</string>
    </dict>
</dict></array></dict></plist>
PLIST
cat > "$OUT/index.html" <<HTML
<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Kasane $VERSION</title>
<body style="font: 20px -apple-system; text-align: center; padding-top: 30vh; background: #1c1917; color: #eee">
<p>Kasane $VERSION</p>
<p><a style="color: #dec4a8" href="itms-services://?action=download-manifest&amp;url=$BASE/manifest.plist">Install</a></p>
HTML

tailscale serve --bg --set-path /kasane "http://127.0.0.1:$PORT"
echo "Install from: $BASE/"
exec python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$OUT"
