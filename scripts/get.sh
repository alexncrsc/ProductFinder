#!/bin/bash
# One-line installer for ProductFinder (no developer tools needed):
#   curl -fsSL https://raw.githubusercontent.com/alexncrsc/ProductFinder/main/scripts/get.sh | bash
set -euo pipefail

REPO="alexncrsc/ProductFinder"
URL="https://github.com/$REPO/releases/latest/download/ProductFinder.zip"

MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
if [ "$MAJOR" -lt 14 ]; then
    echo "✗ ProductFinder needs macOS 14 (Sonoma) or newer. You have $(sw_vers -productVersion)."
    exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "▸ Downloading ProductFinder…"
curl -fL --progress-bar "$URL" -o "$TMP/ProductFinder.zip"
ditto -x -k "$TMP/ProductFinder.zip" "$TMP"
[ -d "$TMP/ProductFinder.app" ] || { echo "✗ Download looks broken, please try again."; exit 1; }

DEST="/Applications"
if [ ! -w "$DEST" ]; then DEST="$HOME/Applications"; mkdir -p "$DEST"; fi

pkill -x ProductFinder 2>/dev/null || true
rm -rf "$DEST/ProductFinder.app"
mv "$TMP/ProductFinder.app" "$DEST/"
# The app is not notarized by Apple; this lets macOS open it without the "unidentified developer" block.
xattr -dr com.apple.quarantine "$DEST/ProductFinder.app" 2>/dev/null || true

open "$DEST/ProductFinder.app"
echo "✓ Installed to $DEST/ProductFinder.app"
echo "  Click the bag icon in the menu bar (top right, near the battery) to start searching."
echo "  It starts automatically when your Mac starts (turn off in the panel's settings)."
