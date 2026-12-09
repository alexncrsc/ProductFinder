#!/bin/bash
# ProductFinder installer: builds the app from source and puts it in Applications.
# Usage:  ./install.sh
set -euo pipefail
cd "$(dirname "$0")"

bold() { printf "\033[1m%s\033[0m\n" "$1"; }

bold "ProductFinder installer"

# 1) macOS version
MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
if [ "$MAJOR" -lt 14 ]; then
    echo "✗ ProductFinder needs macOS 14 (Sonoma) or newer. You have $(sw_vers -productVersion)."
    exit 1
fi

# 2) Apple's free command line tools (contain the Swift compiler)
if ! xcode-select -p >/dev/null 2>&1 || ! command -v swift >/dev/null 2>&1; then
    echo "▸ Apple's Command Line Tools are needed to build the app (free, one-time)."
    echo "  A system window will open: click “Install”, wait for it to finish, then run ./install.sh again."
    xcode-select --install 2>/dev/null || true
    exit 1
fi

# 3) Build
./scripts/build_app.sh

# 4) Install (into /Applications if possible, otherwise ~/Applications)
DEST="/Applications"
if [ ! -w "$DEST" ]; then DEST="$HOME/Applications"; mkdir -p "$DEST"; fi
pkill -x ProductFinder 2>/dev/null || true
rm -rf "$DEST/ProductFinder.app"
cp -R build/ProductFinder.app "$DEST/"
xattr -dr com.apple.quarantine "$DEST/ProductFinder.app" 2>/dev/null || true

# 5) Launch
open "$DEST/ProductFinder.app"
echo ""
bold "✓ Installed to $DEST/ProductFinder.app"
echo "  Click the bag icon in the menu bar (top right, next to the battery) to start searching."
echo "  It starts automatically when your Mac starts (turn off in the panel's settings)."
