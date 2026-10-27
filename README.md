# BidiFix

**BidiFix** is a lightweight, high-performance macOS menu bar application (macOS 13+) built in Swift and SwiftUI that fixes unreadable mixed Arabic/English text across any macOS application.

---

## 🎯 Purpose & How It Works

Mixed Arabic and English text frequently becomes garbled in modern applications due to bidirectional (BiDi) algorithm ambiguities. Embedded Latin phrases, file paths, numbers, or URLs inside Arabic text cause words, punctuation, and path segments to appear flipped or reversed.

**BidiFix** provides two instant solutions:
1. **Floating Preview (⌃⌥B):** Select text in any application $\rightarrow$ press `⌃⌥B` $\rightarrow$ floating panel appears near cursor showing fixed alignment, word & character counts, font size controls, RTL/LTR toggle, and buttons to copy or replace in-place.
2. **Direct In-Place Fix (⌃⌥⇧B):** Select text $\rightarrow$ press `⌃⌥⇧B` $\rightarrow$ text is instantly formatted and replaced right where you typed it!

---

## ✨ Features

- **Menu Bar Only:** Runs as an accessory (`LSUIElement = true`, `MenuBarExtra`, no Dock icon). Menu includes *Settings*, *Check Accessibility Permission*, and *Quit*.
- **In-Place Text Replacement:** 
  - Click **"Replace in Place"** (or press **⌘↵**) in the floating panel to replace the selected text directly inside the active app.
  - Or trigger **Direct In-Place Fix** via global shortcut (`⌃⌥⇧B` by default).
- **Popup Statistics (Words & Characters):**
  - Displays live word and character count (`X كلمة | Y حرف`) directly in the floating popup header.
- **Configurable Global Shortcuts:** Powered by [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts):
  - Preview Shortcut: `⌃⌥B` (Control + Option + B).
  - Direct In-Place Shortcut: `⌃⌥⇧B` (Control + Option + Shift + B).
- **Clipboard Auto-Fix (Optional):** Toggle in Settings to automatically format mixed Arabic text copied to the clipboard.
- **Clipboard Preservation:** Backs up the entire pasteboard before reading selection and restores it immediately.
- **Advanced Text Processing (`BidiFormatter`):**
  - **Base Direction Detection:** Ratio of Arabic characters (`> 30%` triggers RTL; otherwise LTR).
  - **Embedded LTR Runs:** Isolates English words, phrases, file paths (`~/.gemini/config/hooks.json`), URLs (`https://...`), inline code in backticks (`` `...` ``), and numbers using Unicode **LRI** (`U+2066`) and **PDI** (`U+2069`).
  - **Paragraph Wrapping:** Wraps RTL paragraphs in Unicode **RLI** (`U+2067`) and **PDI** (`U+2069`).
  - **Markdown Preservation:** Line by line processing, preserving line breaks, indentation, and Markdown bullets (`-`, `*`, `+`, `1.`, checkboxes, headers).
  - **Idempotence:** Strips existing isolate marks prior to formatting to prevent nested duplicates.
- **Floating NSPanel:**
  - Floats above other windows near your cursor (`NSEvent.mouseLocation`).
  - Native `NSTextView` with proper writing direction and alignment.
  - Selectable text and adjustable font size (`-` / `+` controls).
  - Closes on **Esc** or clicking outside.

---

## 🛠️ Build & Run Instructions

```bash
# Build and package BidiFix.app
./Scripts/build_app.sh

# Run the app
open build/BidiFix.app

# Run all unit tests
swift run BidiFixTestRunner
```

---

## 🧪 Running Unit Tests

```bash
swift run BidiFixTestRunner
```
Tests pass 22/22 assertions across Arabic ratios, RTL detection, LRI isolate wrapping, Markdown bullets, inline code, URLs, numbers, and idempotency using the sample:
`Claude Code: كامل في Claude Code ويدعم تبويب، ~/.gemini/config/hooks.json يقرآن نفس الملف`
