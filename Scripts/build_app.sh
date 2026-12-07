#!/bin/bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$DIR"

# The alignment-only edition omits the writing-assistant sources entirely.
# Detect them so the same script works on both branches without edits.
if [[ -d "$DIR/Sources/BidiFixAI" && -d "$DIR/Apps/BidiFixAI" ]]; then
    HAS_WRITING_ASSISTANT=1
    DEFAULT_VARIANT="ai"
else
    HAS_WRITING_ASSISTANT=0
    DEFAULT_VARIANT="core"
fi

INSTALL=0
RESTART=0
IDENTITY="${CODESIGN_IDENTITY:-}"
VARIANT="$DEFAULT_VARIANT"

usage() {
    cat <<EOF
Usage: $0 [--variant core|ai|all] [--install] [--restart] [--identity NAME]

Variants:
  core   Alignment-only BidiFix (no writing assistant, no network code path)
  ai     BidiFix AI (alignment + writing assistant; personal edition only)
  all    Build and package every variant present in this checkout

  Default: ai when the writing-assistant sources are present, otherwise core.

  --core             Shortcut for --variant core
  --ai               Shortcut for --variant ai
  --all              Shortcut for --variant all
  --install          Copy the built app(s) to /Applications (default: build only)
  --restart          Quit the running copy and open the new build when done
  --identity NAME    Code signing identity (default: auto-detect "BidiFix Dev",
                     otherwise use ad-hoc signing, which is fine for local use)

Environment:
  CODESIGN_IDENTITY  Same as --identity

Output:
  build/BidiFix.app       Alignment-only  (com.bidifix.app)
  build/BidiFix AI.app    Writing assistant (com.bidifix.ai)

Notes:
  Ad-hoc signing ("-") changes the app identity on every rebuild, so macOS may
  ask for Accessibility permission again.
EOF
}

require_value() {
    if [[ $# -lt 2 ]]; then
        echo "❌ $1 requires a value"
        exit 1
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --variant)
            require_value "$@"
            VARIANT="$2"
            shift 2
            ;;
        --core)
            VARIANT="core"
            shift
            ;;
        --ai)
            VARIANT="ai"
            shift
            ;;
        --all)
            VARIANT="all"
            shift
            ;;
        --install)
            INSTALL=1
            shift
            ;;
        --restart)
            RESTART=1
            shift
            ;;
        --identity)
            require_value "$@"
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

case "$VARIANT" in
    core|ai|all) ;;
    *)
        echo "❌ Unknown variant: $VARIANT (expected core, ai, or all)"
        exit 1
        ;;
esac

if [[ "$HAS_WRITING_ASSISTANT" -eq 0 && "$VARIANT" == "ai" ]]; then
    echo "❌ This checkout has no writing-assistant sources"
    echo "   (Apps/BidiFixAI and Sources/BidiFixAI are absent)."
    exit 1
fi
if [[ "$HAS_WRITING_ASSISTANT" -eq 0 && "$VARIANT" == "all" ]]; then
    VARIANT="core"
fi

if [[ -z "$IDENTITY" ]]; then
    if security find-identity -v -p codesigning 2>/dev/null | grep -q '"BidiFix Dev"'; then
        IDENTITY="BidiFix Dev"
    else
        IDENTITY="-"
        echo "ℹ️  Signing ad-hoc (fine for local use)."
        echo "    Accessibility permission may be requested again after a rebuild."
    fi
fi

variant_app_name() {
    case "$1" in
        core) echo "BidiFix" ;;
        ai)   echo "BidiFix AI" ;;
    esac
}

variant_bundle_id() {
    case "$1" in
        core) echo "com.bidifix.app" ;;
        ai)   echo "com.bidifix.ai" ;;
    esac
}

variant_executable() {
    case "$1" in
        core) echo "BidiFix" ;;
        ai)   echo "BidiFixAI" ;;
    esac
}

# SwiftPM product name. The AI product is called BidiFixAIApp because the
# BidiFixAI name is already used by the engine library; it is renamed to
# BidiFixAI when copied into the bundle.
variant_product() {
    case "$1" in
        core) echo "BidiFix" ;;
        ai)   echo "BidiFixAIApp" ;;
    esac
}

variant_label() {
    case "$1" in
        core) echo "BidiFix (alignment only)" ;;
        ai)   echo "BidiFix AI (alignment + writing assistant)" ;;
    esac
}

variant_app_dir() {
    echo "$DIR/build/$(variant_app_name "$1").app"
}

build_variant() {
    local variant="$1"
    local product
    local label

    product="$(variant_product "$variant")"
    label="$(variant_label "$variant")"

    echo "Building $label..."
    swift build -c release --product "$product"

    if [[ ! -x "$DIR/.build/release/$product" ]]; then
        echo "❌ Expected executable not found: $DIR/.build/release/$product"
        exit 1
    fi
}

package_variant() {
    local variant="$1"
    local app_dir
    local app_name
    local bundle_id
    local executable
    local product

    app_dir="$(variant_app_dir "$variant")"
    app_name="$(variant_app_name "$variant")"
    bundle_id="$(variant_bundle_id "$variant")"
    executable="$(variant_executable "$variant")"
    product="$(variant_product "$variant")"

    if pgrep -x "$executable" >/dev/null 2>&1; then
        echo "⚠️  $app_name is currently running. The new build will not take effect"
        echo "    until it is restarted (use --restart or quit it from the menu bar)."
    fi

    rm -rf "$app_dir"
    mkdir -p "$app_dir/Contents/MacOS"
    mkdir -p "$app_dir/Contents/Resources"

    cp "$DIR/.build/release/$product" "$app_dir/Contents/MacOS/$executable"
    cp "$DIR/Sources/BidiFixKit/Resources/Info.plist" "$app_dir/Contents/Info.plist"

    # Give each variant its own identity so both can be installed and granted
    # Accessibility permission independently.
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $bundle_id" "$app_dir/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleExecutable $executable" "$app_dir/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleName $app_name" "$app_dir/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName $app_name" "$app_dir/Contents/Info.plist"

    if [[ "$variant" == "ai" ]]; then
        /usr/libexec/PlistBuddy -c "Set :BidiFixHasWritingAssistant true" "$app_dir/Contents/Info.plist"
    else
        /usr/libexec/PlistBuddy -c "Set :BidiFixHasWritingAssistant false" "$app_dir/Contents/Info.plist"
    fi

    # Localizations (SwiftUI / NSLocalizedString read these from the main bundle).
    for lproj in "$DIR/Sources/BidiFixKit/Resources"/*.lproj; do
        if [ -d "$lproj" ]; then
            cp -R "$lproj" "$app_dir/Contents/Resources/"
        fi
    done

    if [ -f "$DIR/Sources/BidiFixKit/Resources/AppIcon.icns" ]; then
        cp "$DIR/Sources/BidiFixKit/Resources/AppIcon.icns" "$app_dir/Contents/Resources/AppIcon.icns"
    fi

    if [ -d "$DIR/.build/release/KeyboardShortcuts_KeyboardShortcuts.bundle" ]; then
        cp -R "$DIR/.build/release/KeyboardShortcuts_KeyboardShortcuts.bundle" "$app_dir/Contents/Resources/"
    fi

    echo "Validating Info.plist for $app_name..."
    plutil -lint "$app_dir/Contents/Info.plist"

    echo "Signing $app_name with identity: $IDENTITY"
    codesign --force --deep --sign "$IDENTITY" "$app_dir"

    echo "Verifying signature..."
    codesign --verify --deep --strict --verbose=2 "$app_dir"

    # Touch bundle so macOS Finder immediately reloads the icon cache.
    touch "$app_dir"

    echo "✅ Packaged: $app_dir"
}

install_variant() {
    local variant="$1"
    local app_name
    local executable
    local app_dir

    app_name="$(variant_app_name "$variant")"
    executable="$(variant_executable "$variant")"
    app_dir="$(variant_app_dir "$variant")"

    if [ -w "/Applications" ]; then
        echo "Installing /Applications/$app_name.app..."
        if pgrep -x "$executable" >/dev/null 2>&1; then
            pkill -x "$executable" >/dev/null 2>&1 || true
            sleep 1
        fi
        rm -rf "/Applications/$app_name.app"
        cp -R "$app_dir" "/Applications/"
        /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/$app_name.app" 2>/dev/null || true
        touch "/Applications/$app_name.app"
        echo "✅ Installed to /Applications/$app_name.app"
    else
        echo "⚠️  /Applications is not writable; skipping install of $app_name."
    fi
}

restart_variant() {
    local variant="$1"
    local app_name
    local executable
    local app_dir

    app_name="$(variant_app_name "$variant")"
    executable="$(variant_executable "$variant")"
    app_dir="$(variant_app_dir "$variant")"

    if pgrep -x "$executable" >/dev/null 2>&1; then
        pkill -x "$executable" >/dev/null 2>&1 || true
        sleep 1
    fi

    if [[ "$INSTALL" -eq 1 ]]; then
        open "/Applications/$app_name.app"
    else
        open "$app_dir"
    fi
}

build_package_and_maybe_run() {
    local variant="$1"

    build_variant "$variant"
    package_variant "$variant"

    if [[ "$INSTALL" -eq 1 ]]; then
        install_variant "$variant"
    fi

    if [[ "$RESTART" -eq 1 ]]; then
        restart_variant "$variant"
    fi
}

if [[ "$VARIANT" == "all" ]]; then
    build_package_and_maybe_run core
    build_package_and_maybe_run ai
else
    build_package_and_maybe_run "$VARIANT"
fi

echo
echo "Done. Launch with:"
if [[ "$VARIANT" == "all" || "$VARIANT" == "core" ]]; then
    if [[ "$INSTALL" -eq 1 ]]; then
        echo "  open \"/Applications/$(variant_app_name core).app\""
    else
        echo "  open \"$(variant_app_dir core)\""
    fi
fi
if [[ "$HAS_WRITING_ASSISTANT" -eq 1 && ( "$VARIANT" == "all" || "$VARIANT" == "ai" ) ]]; then
    if [[ "$INSTALL" -eq 1 ]]; then
        echo "  open \"/Applications/$(variant_app_name ai).app\""
    else
        echo "  open \"$(variant_app_dir ai)\""
    fi
fi
