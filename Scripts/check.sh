#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

# The same gate runs on both branches: the alignment-only edition simply has no
# writing-assistant sources, so its AI checks are skipped.
HAS_WRITING_ASSISTANT=0
if [[ -d Sources/BidiFixAI && -d Apps/BidiFixAI ]]; then
    HAS_WRITING_ASSISTANT=1
fi

echo "==> Strict-concurrency build (alignment only)"
swift build --product BidiFix -Xswiftc -strict-concurrency=complete

if [[ "$HAS_WRITING_ASSISTANT" -eq 1 ]]; then
    echo "==> Strict-concurrency build (alignment + writing assistant)"
    swift build --product BidiFixAIApp -Xswiftc -strict-concurrency=complete
fi

echo "==> Unit tests"
swift run BidiFixTestRunner

echo "==> Info.plist and localizations"
plutil -lint Sources/BidiFixKit/Resources/Info.plist
plutil -lint Sources/BidiFixKit/Resources/en.lproj/Localizable.strings
plutil -lint Sources/BidiFixKit/Resources/ar.lproj/Localizable.strings
plutil -lint Sources/BidiFixKit/Resources/en.lproj/InfoPlist.strings
plutil -lint Sources/BidiFixKit/Resources/ar.lproj/InfoPlist.strings

echo "==> Package the app variant(s)"
if [[ "$HAS_WRITING_ASSISTANT" -eq 0 ]]; then
    # A stale AI bundle from an earlier checkout must not mask the check below.
    rm -rf "build/BidiFix AI.app"
fi
bash Scripts/build_app.sh --variant all

echo "==> Verify signatures"
for app in build/*.app; do
    codesign --verify --deep --strict "$app"
    codesign -dv "$app" 2>&1 | grep -E "Identifier|Signature"
done

echo "==> Verify variant identities"
if [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' 'build/BidiFix.app/Contents/Info.plist')" != "com.bidifix.app" ]]; then
    echo "❌ Alignment-only bundle identifier is wrong"
    exit 1
fi
if [[ "$(/usr/libexec/PlistBuddy -c 'Print :BidiFixHasWritingAssistant' 'build/BidiFix.app/Contents/Info.plist')" != "false" ]]; then
    echo "❌ Alignment-only Info.plist is missing the no-AI flag"
    exit 1
fi

if [[ "$HAS_WRITING_ASSISTANT" -eq 1 ]]; then
    if [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' 'build/BidiFix AI.app/Contents/Info.plist')" != "com.bidifix.ai" ]]; then
        echo "❌ Writing-assistant bundle identifier is wrong"
        exit 1
    fi
    if [[ "$(/usr/libexec/PlistBuddy -c 'Print :BidiFixHasWritingAssistant' 'build/BidiFix AI.app/Contents/Info.plist')" != "true" ]]; then
        echo "❌ Writing-assistant Info.plist is missing the AI flag"
        exit 1
    fi
else
    if [[ -e "build/BidiFix AI.app" ]]; then
        echo "❌ Alignment-only checkout produced a writing-assistant app"
        exit 1
    fi
fi

echo "==> Verify the writing assistant is compiled out of the alignment-only build"
if strings "build/BidiFix.app/Contents/MacOS/BidiFix" | grep -E "WritingAssistantController|WritingAssistantView|writingAssistant|GeminiProvider" >/dev/null; then
    echo "❌ Alignment-only binary still references the writing assistant"
    exit 1
fi

if [[ "$HAS_WRITING_ASSISTANT" -eq 1 ]]; then
    if ! strings "build/BidiFix AI.app/Contents/MacOS/BidiFixAI" | grep -F "WritingAssistantController" >/dev/null; then
        echo "❌ Writing-assistant binary is missing the writing assistant"
        exit 1
    fi
fi

echo "✅ All checks passed"
