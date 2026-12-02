#!/bin/bash
# Builds "MD Reader.app" from the Swift package. Apple Silicon (arm64) only: no Intel slice.
#   ./build.sh               build + install to /Applications
#   ./build.sh --no-install  build only (./MD Reader.app)
# tools/package.sh turns the built app into a .zip and a .dmg in dist/.
set -euo pipefail
cd "$(dirname "$0")"
APP_NAME="MD Reader"
EXEC_NAME="MDReader"
BUNDLE_ID="com.binhphuong-ab.mdreader"
BUNDLE="$APP_NAME.app"
VERSION="1.2.1"

echo "==> swift build"
swift build -c release --arch arm64 2>&1 | grep -v "search path .* not found" || true
BIN="$(swift build -c release --arch arm64 --show-bin-path)/$EXEC_NAME"   # the layout differs between Swift versions
[ -x "$BIN" ] || { echo "build failed"; exit 1; }
[ "$(lipo -archs "$BIN")" = "arm64" ] || { echo "expected an arm64-only binary, got: $(lipo -archs "$BIN")"; exit 1; }

echo "==> quick look extension"
# Built with swiftc directly: SwiftPM can't make an .appex. It shares SchemeHandler.swift with the app.
QL_NAME="MDReaderQuickLook"
mkdir -p build
swiftc -O -target arm64-apple-macos14.0 -application-extension -parse-as-library \
    -module-name "$QL_NAME" \
    Sources/MDReaderQuickLook/*.swift Sources/MDReader/SchemeHandler.swift \
    -framework AppKit -framework WebKit -framework Quartz \
    -Xlinker -e -Xlinker _NSExtensionMain \
    -o "build/$QL_NAME"

echo "==> icon"
rm -rf build/AppIcon.iconset && mkdir -p build
swift tools/make-icon.swift build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns

echo "==> bundle"
rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp "$BIN" "$BUNDLE/Contents/MacOS/$EXEC_NAME"
cp build/AppIcon.icns "$BUNDLE/Contents/Resources/AppIcon.icns"
cp -R Web "$BUNDLE/Contents/Resources/web"

APPEX="$BUNDLE/Contents/PlugIns/$QL_NAME.appex"
mkdir -p "$APPEX/Contents/MacOS" "$APPEX/Contents/Resources"
cp "build/$QL_NAME" "$APPEX/Contents/MacOS/$QL_NAME"
cp -R Web "$APPEX/Contents/Resources/web"
cat > "$APPEX/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>                 <string>$QL_NAME</string>
    <key>CFBundleDisplayName</key>          <string>$APP_NAME Quick Look</string>
    <key>CFBundleIdentifier</key>           <string>$BUNDLE_ID.QuickLook</string>
    <key>CFBundleVersion</key>              <string>$VERSION</string>
    <key>CFBundleShortVersionString</key>   <string>$VERSION</string>
    <key>CFBundlePackageType</key>          <string>XPC!</string>
    <key>CFBundleExecutable</key>           <string>$QL_NAME</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>LSMinimumSystemVersion</key>       <string>14.0</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionPointIdentifier</key> <string>com.apple.quicklook.preview</string>
        <key>NSExtensionPrincipalClass</key>  <string>$QL_NAME.PreviewViewController</string>
        <key>NSExtensionAttributes</key>
        <dict>
            <key>QLSupportedContentTypes</key>  <array><string>net.daringfireball.markdown</string></array>
            <key>QLSupportsSearchableItems</key><false/>
        </dict>
    </dict>
</dict>
</plist>
PLIST

cat > "$BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>                 <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>          <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>           <string>$BUNDLE_ID</string>
    <key>CFBundleVersion</key>              <string>$VERSION</string>
    <key>CFBundleShortVersionString</key>   <string>$VERSION</string>
    <key>CFBundlePackageType</key>          <string>APPL</string>
    <key>CFBundleExecutable</key>           <string>$EXEC_NAME</string>
    <key>CFBundleIconFile</key>             <string>AppIcon</string>
    <key>LSMinimumSystemVersion</key>       <string>14.0</string>
    <key>LSArchitecturePriority</key>       <array><string>arm64</string></array>
    <key>LSRequiresNativeExecution</key>    <true/>
    <key>NSHighResolutionCapable</key>      <true/>
    <key>NSRequiresAquaSystemAppearance</key><false/>
    <key>LSApplicationCategoryType</key>    <string>public.app-category.productivity</string>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>     <string>Markdown Document</string>
            <key>CFBundleTypeRole</key>     <string>Viewer</string>
            <key>LSHandlerRank</key>        <string>Alternate</string>
            <key>NSDocumentClass</key>      <string>MarkdownDocument</string>
            <key>LSItemContentTypes</key>   <array><string>net.daringfireball.markdown</string></array>
        </dict>
        <dict>
            <key>CFBundleTypeName</key>     <string>Plain Text</string>
            <key>CFBundleTypeRole</key>     <string>Viewer</string>
            <key>LSHandlerRank</key>        <string>None</string>
            <key>NSDocumentClass</key>      <string>MarkdownDocument</string>
            <key>LSItemContentTypes</key>   <array><string>public.plain-text</string></array>
        </dict>
    </array>
    <key>UTImportedTypeDeclarations</key>
    <array><dict>
        <key>UTTypeIdentifier</key>         <string>net.daringfireball.markdown</string>
        <key>UTTypeDescription</key>        <string>Markdown Document</string>
        <key>UTTypeConformsTo</key>         <array><string>public.plain-text</string></array>
        <key>UTTypeTagSpecification</key>
        <dict><key>public.filename-extension</key>
            <array><string>md</string><string>markdown</string><string>mdown</string><string>mkd</string><string>mkdn</string></array>
        </dict>
    </dict></array>
</dict>
</plist>
PLIST

# Inside out: the extension first, with its sandbox entitlements, then the app around it
# (no --deep, which would re-sign the extension without them).
codesign --force --sign - --entitlements Sources/MDReaderQuickLook/MDReaderQuickLook.entitlements "$APPEX"
codesign --force --sign - "$BUNDLE"
echo "==> built $BUNDLE"

if [[ "${1:-}" != "--no-install" ]]; then
    osascript -e "quit app \"$APP_NAME\"" 2>/dev/null || true
    rm -rf "/Applications/$BUNDLE"
    cp -R "$BUNDLE" /Applications/
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/$BUNDLE"
    # Quick Look extension: register it, drop the old copy (if any) and reset Quick Look's cache
    pluginkit -r "$APPEX" 2>/dev/null || true
    pluginkit -a "/Applications/$APPEX"
    pluginkit -e use -i "$BUNDLE_ID.QuickLook" || true
    qlmanage -r >/dev/null 2>&1 || true
    qlmanage -r cache >/dev/null 2>&1 || true
    echo "==> installed /Applications/$BUNDLE"
fi
