#!/bin/bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$DIR"

INSTALL=0
RESTART=0
IDENTITY="${CODESIGN_IDENTITY:-}"

APP_NAME="BidiFix"
BUNDLE_ID="com.bidifix.app"
EXECUTABLE="BidiFix"
APP_DIR="$DIR/build/$APP_NAME.app"

usage() {
    cat <<EOF
Usage: $0 [--install] [--restart] [--identity NAME]

Builds the alignment-only app.

  --install          Copy the built app to /Applications
  --restart          Quit the running copy and open the new build when done
  --identity NAME    Code signing identity (default: auto-detect "BidiFix Dev",
                     otherwise use ad-hoc signing, which is fine for local use)

Environment:
  CODESIGN_IDENTITY  Same as --identity

Output:
  build/BidiFix.app  com.bidifix.app
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --install)
            INSTALL=1
            shift
            ;;
        --restart)
            RESTART=1
            shift
            ;;
        --identity)
            if [[ $# -lt 2 ]]; then
                echo "❌ --identity requires a value"
                exit 1
            fi
            IDENTITY="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "❌ Unknown option: $1"
            usage
            exit 1
            ;;
    esac
done

if [[ -z "$IDENTITY" ]]; then
    if security find-identity -v -p codesigning 2>/dev/null | grep -q '"BidiFix Dev"'; then
        IDENTITY="BidiFix Dev"
    else
        IDENTITY="-"
        echo "ℹ️  Signing ad-hoc (fine for local use)."
        echo "    Accessibility permission may be requested again after a rebuild."
    fi
fi

echo "Building $APP_NAME..."
swift build -c release --product "$EXECUTABLE"
BIN_DIR="$(swift build -c release --product "$EXECUTABLE" --show-bin-path)"

if [[ ! -x "$BIN_DIR/$EXECUTABLE" ]]; then
    echo "❌ Expected executable not found: $BIN_DIR/$EXECUTABLE"
    exit 1
fi

if pgrep -x "$EXECUTABLE" >/dev/null 2>&1; then
    echo "⚠️  $APP_NAME is currently running. The new build will not take effect"
    echo "    until it is restarted (use --restart or quit it from the menu bar)."
fi

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

cp "$BIN_DIR/$EXECUTABLE" "$APP_DIR/Contents/MacOS/$EXECUTABLE"
cp "$DIR/Sources/BidiFixKit/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"

/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $BUNDLE_ID" "$APP_DIR/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleExecutable $EXECUTABLE" "$APP_DIR/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleName $APP_NAME" "$APP_DIR/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName $APP_NAME" "$APP_DIR/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :BidiFixHasWritingAssistant false" "$APP_DIR/Contents/Info.plist"

# Localizations (SwiftUI / NSLocalizedString read these from the main bundle).
for lproj in "$DIR/Sources/BidiFixKit/Resources"/*.lproj; do
    if [ -d "$lproj" ]; then
        cp -R "$lproj" "$APP_DIR/Contents/Resources/"
    fi
done

if [ -f "$DIR/Sources/BidiFixKit/Resources/AppIcon.icns" ]; then
    cp "$DIR/Sources/BidiFixKit/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
fi

if [ -d "$BIN_DIR/KeyboardShortcuts_KeyboardShortcuts.bundle" ]; then
    cp -R "$BIN_DIR/KeyboardShortcuts_KeyboardShortcuts.bundle" "$APP_DIR/Contents/Resources/"
fi

echo "Validating Info.plist for $APP_NAME..."
plutil -lint "$APP_DIR/Contents/Info.plist"

echo "Signing $APP_NAME with identity: $IDENTITY"
codesign --force --deep --sign "$IDENTITY" "$APP_DIR"

echo "Verifying signature..."
codesign --verify --deep --strict --verbose=2 "$APP_DIR"

touch "$APP_DIR"
echo "✅ Packaged: $APP_DIR"

if [[ "$INSTALL" -eq 1 ]]; then
    if [ -w "/Applications" ]; then
        echo "Installing /Applications/$APP_NAME.app..."
        if pgrep -x "$EXECUTABLE" >/dev/null 2>&1; then
            pkill -x "$EXECUTABLE" >/dev/null 2>&1 || true
            sleep 1
        fi
        rm -rf "/Applications/$APP_NAME.app"
        cp -R "$APP_DIR" "/Applications/"
        /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/$APP_NAME.app" 2>/dev/null || true
        touch "/Applications/$APP_NAME.app"
        echo "✅ Installed to /Applications/$APP_NAME.app"
    else
        echo "⚠️  /Applications is not writable; skipping install."
    fi
fi

if [[ "$RESTART" -eq 1 ]]; then
    if pgrep -x "$EXECUTABLE" >/dev/null 2>&1; then
        pkill -x "$EXECUTABLE" >/dev/null 2>&1 || true
        sleep 1
    fi
    if [[ "$INSTALL" -eq 1 ]]; then
        open "/Applications/$APP_NAME.app"
    else
        open "$APP_DIR"
    fi
fi

echo
echo "Done. Launch with:"
if [[ "$INSTALL" -eq 1 ]]; then
    echo "  open \"/Applications/$APP_NAME.app\""
else
    echo "  open \"$APP_DIR\""
fi
