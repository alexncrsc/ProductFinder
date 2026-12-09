#!/bin/bash
# Builds ProductFinder.app into ./build (release, Apple Silicon + Intel when possible).
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/ProductFinder.app"
VERSION="$(cat VERSION 2>/dev/null || echo 1.0.0)"

if [ "${1:-}" = "--universal" ]; then
    # Universal (Apple Silicon + Intel) for release downloads: build each arch, merge with lipo.
    echo "▸ Building release for arm64 and x86_64…"
    for arch in arm64 x86_64; do
        swift build -c release --product ProductFinder --triple "${arch}-apple-macosx14.0" 2>&1 | grep -E "error|Compiling ProductFinder |complete" || true
    done
    mkdir -p build
    BIN="build/ProductFinder-universal"
    lipo -create \
        "$(swift build -c release --product ProductFinder --triple arm64-apple-macosx14.0 --show-bin-path)/ProductFinder" \
        "$(swift build -c release --product ProductFinder --triple x86_64-apple-macosx14.0 --show-bin-path)/ProductFinder" \
        -output "$BIN"
    BIN_DIR="$(swift build -c release --product ProductFinder --triple arm64-apple-macosx14.0 --show-bin-path)"
else
    echo "▸ Building release for this Mac (first build takes 2–4 minutes)…"
    swift build -c release --product ProductFinder 2>&1 | grep -E "error|warning: unre|complete" || true
    BIN_DIR="$(swift build -c release --product ProductFinder --show-bin-path)"
    BIN="$BIN_DIR/ProductFinder"
fi
[ -x "$BIN" ] || { echo "✗ Build failed. Run 'swift build -c release' to see the error."; exit 1; }

echo "▸ Assembling ${APP}…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ProductFinder"

# SwiftPM resource bundles (if any) must sit next to the binary.
for b in "$BIN_DIR"/*.bundle; do [ -e "$b" ] && cp -R "$b" "$APP/Contents/Resources/"; done

if [ ! -f build/AppIcon.icns ]; then
    rm -rf build/AppIcon.iconset
    swift scripts/make_icon.swift build/AppIcon.iconset >/dev/null
    iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>ProductFinder</string>
    <key>CFBundleDisplayName</key><string>ProductFinder</string>
    <key>CFBundleIdentifier</key><string>io.github.productfinder.app</string>
    <key>CFBundleExecutable</key><string>ProductFinder</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>${VERSION}</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>LSApplicationCategoryType</key><string>public.app-category.shopping</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Ad-hoc signature: required on Apple Silicon, no developer account needed.
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
echo "✓ Built ${APP}"
