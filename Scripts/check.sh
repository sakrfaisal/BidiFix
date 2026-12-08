#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

echo "==> Strict-concurrency build (alignment only)"
swift build --product BidiFix -Xswiftc -strict-concurrency=complete

echo "==> Unit tests"
swift run BidiFixTestRunner

echo "==> Info.plist and localizations"
plutil -lint Sources/BidiFixKit/Resources/Info.plist
plutil -lint Sources/BidiFixKit/Resources/en.lproj/Localizable.strings
plutil -lint Sources/BidiFixKit/Resources/ar.lproj/Localizable.strings
plutil -lint Sources/BidiFixKit/Resources/en.lproj/InfoPlist.strings
plutil -lint Sources/BidiFixKit/Resources/ar.lproj/InfoPlist.strings

echo "==> Package the app"
bash Scripts/build_app.sh

echo "==> Verify signature"
codesign --verify --deep --strict "build/BidiFix.app"
codesign -dv "build/BidiFix.app" 2>&1 | grep -E "Identifier|Signature"

echo "==> Verify identity"
if [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' 'build/BidiFix.app/Contents/Info.plist')" != "com.bidifix.app" ]]; then
    echo "❌ Alignment-only bundle identifier is wrong"
    exit 1
fi
if [[ "$(/usr/libexec/PlistBuddy -c 'Print :BidiFixHasWritingAssistant' 'build/BidiFix.app/Contents/Info.plist')" != "false" ]]; then
    echo "❌ Alignment-only Info.plist is missing the no-AI flag"
    exit 1
fi

echo "==> Verify the binary has no writing-assistant code"
if strings "build/BidiFix.app/Contents/MacOS/BidiFix" | grep -E "WritingAssistantController|WritingAssistantView|writingAssistant|GeminiProvider" >/dev/null; then
    echo "❌ Alignment-only binary still references the writing assistant"
    exit 1
fi

echo "✅ All checks passed"
