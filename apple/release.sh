#!/bin/sh
# Builds a Developer ID-signed, notarised Kasane.app and zips it for a release.
# Output: apple/build/release/Kasane.zip
#
# Needs a "Developer ID Application" certificate in the keychain, and notarytool credentials
# saved once (it asks for your Apple ID, team and an app-specific password):
#   xcrun notarytool store-credentials kasane-notary
# Set SKIP_NOTARIZE=1 to stop after signing.
set -eu
cd "$(dirname "$0")"
PROFILE=${NOTARY_PROFILE:-kasane-notary}
OUT=build/release
APP=build/Build/Products/Release/Kasane.app

TEAM=$(security find-identity -v -p codesigning | sed -n 's/.*"Developer ID Application: .*(\([A-Z0-9]*\))".*/\1/p' | head -1)
[ -n "$TEAM" ] || { echo "error: no Developer ID Application certificate in the keychain" >&2; exit 1; }

./build-rust.sh
# The bundled kasane command must carry the same signature as the app, or notarisation rejects it.
codesign --force --options runtime --timestamp --sign "Developer ID Application" ../target/aarch64-apple-darwin/release/kasane
xcodegen generate
# Hardened runtime and a secure timestamp are what notarisation requires. A plain `build` also adds
# the debugging entitlement (get-task-allow), which Apple rejects, so that injection is turned off.
xcodebuild -project Kasane.xcodeproj -scheme Kasane -configuration Release -derivedDataPath build \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" DEVELOPMENT_TEAM="$TEAM" \
    ENABLE_HARDENED_RUNTIME=YES OTHER_CODE_SIGN_FLAGS=--timestamp \
    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO build
codesign --verify --strict --deep "$APP"

mkdir -p "$OUT"
rm -f "$OUT/Kasane.zip"
ditto -c -k --keepParent "$APP" "$OUT/Kasane.zip"
if [ "${SKIP_NOTARIZE:-}" = 1 ]; then
    echo "signed, not notarised: apple/$OUT/Kasane.zip"
    exit 0
fi

xcrun notarytool submit "$OUT/Kasane.zip" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$APP"
# Zip again so the download carries the stapled ticket.
rm -f "$OUT/Kasane.zip"
ditto -c -k --keepParent "$APP" "$OUT/Kasane.zip"
spctl --assess --type execute -v "$APP"
echo "notarised: apple/$OUT/Kasane.zip"
