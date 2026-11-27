#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
if [[ "$(uname -s)" != Darwin ]]; then
    echo "BidiFix requires macOS." >&2
    exit 1
fi

echo "Building BidiFix (release)..."
swift build -c release "$@"
BIN_DIR="$(swift build -c release "$@" --show-bin-path)"
APP_DIR="$PWD/build/BidiFix.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BIN_DIR/BidiFix" "$APP_DIR/Contents/MacOS/BidiFix"
cp Sources/BidiFix/Resources/Info.plist "$APP_DIR/Contents/Info.plist"
cp Sources/BidiFix/Resources/AppIcon.icns "$APP_DIR/Contents/Resources/AppIcon.icns"
cp -R Sources/BidiFix/Resources/en.lproj Sources/BidiFix/Resources/ar.lproj "$APP_DIR/Contents/Resources/"
if [[ -d "$BIN_DIR/KeyboardShortcuts_KeyboardShortcuts.bundle" ]]; then
    cp -R "$BIN_DIR/KeyboardShortcuts_KeyboardShortcuts.bundle" "$APP_DIR/Contents/Resources/"
fi
cp LICENSE "$APP_DIR/Contents/Resources/LICENSE.txt"
cp THIRD_PARTY_NOTICES.md "$APP_DIR/Contents/Resources/THIRD_PARTY_NOTICES.md"

# Ad-hoc signing is for local testing, not notarized distribution.
codesign --force --deep --sign - "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"
echo "Built: $APP_DIR"
echo "Launch with: open build/BidiFix.app"
