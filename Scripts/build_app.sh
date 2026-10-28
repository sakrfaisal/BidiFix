#!/bin/bash
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$DIR"

echo "Building BidiFix (Release)..."
swift build -c release

APP_DIR="$DIR/build/BidiFix.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

cp "$DIR/.build/release/BidiFix" "$APP_DIR/Contents/MacOS/BidiFix"
cp "$DIR/Sources/BidiFix/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"

if [ -f "$DIR/Sources/BidiFix/Resources/AppIcon.icns" ]; then
    cp "$DIR/Sources/BidiFix/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
fi

if [ -d "$DIR/.build/release/KeyboardShortcuts_KeyboardShortcuts.bundle" ]; then
    cp -R "$DIR/.build/release/KeyboardShortcuts_KeyboardShortcuts.bundle" "$APP_DIR/Contents/Resources/"
fi

echo "Signing BidiFix.app (ad-hoc)..."
codesign --force --deep --sign - "$APP_DIR"

# Touch bundle so macOS Finder immediately reloads the icon cache
touch "$APP_DIR"

# Install to /Applications if writable
if [ -d "/Applications" ] && [ -w "/Applications" ]; then
    echo "Installing to /Applications/BidiFix.app..."
    rm -rf "/Applications/BidiFix.app"
    cp -R "$APP_DIR" "/Applications/"
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/BidiFix.app 2>/dev/null || true
    touch /Applications/BidiFix.app
    echo "✅ Installed to /Applications/BidiFix.app"
fi

echo "✅ Successfully built and packaged: $APP_DIR"
echo "You can launch it with: open \"$APP_DIR\""
chmod +x Scripts/build_app.sh
