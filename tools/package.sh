#!/bin/bash
# Builds MD Reader and packs it for sharing: dist/MD-Reader-<version>-arm64.zip and .dmg.
# Apple Silicon only. The app is ad-hoc signed, not notarized: on another Mac, right-click
# the app → Open the first time (or: xattr -dr com.apple.quarantine "/Applications/MD Reader.app").
set -euo pipefail
cd "$(dirname "$0")/.."
APP="MD Reader.app"

./build.sh --no-install
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
ARCHS=$(lipo -archs "$APP/Contents/MacOS/MDReader")
[ "$ARCHS" = "arm64" ] || { echo "refusing to package: binary is '$ARCHS', not arm64 only"; exit 1; }
codesign --verify --deep --strict "$APP"

NAME="MD-Reader-$VERSION-arm64"
mkdir -p dist
rm -f "dist/$NAME.zip" "dist/$NAME.dmg"

echo "==> zip"
ditto -c -k --sequesterRsrc --keepParent "$APP" "dist/$NAME.zip"

echo "==> dmg"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"       # drag the app onto this to install
hdiutil create -quiet -volname "MD Reader $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO "dist/$NAME.dmg"

echo "==> packaged ($ARCHS):"
ls -lh "dist/$NAME.zip" "dist/$NAME.dmg" | awk '{print "    " $5 "  " $9}'
(cd dist && shasum -a 256 "$NAME.zip" "$NAME.dmg")
