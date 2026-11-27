<p align="center">
  <img src="docs/icon.png" alt="BidiFix application icon" width="112">
</p>

<h1 align="center">BidiFix</h1>

<p align="center">
  <strong>Make mixed Arabic and English text readable on macOS.</strong><br>
  A small, open-source menu bar utility for bidirectional text.
</p>

<p align="center">
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-24292f">
  <img alt="Swift 5.9+" src="https://img.shields.io/badge/Swift-5.9%2B-F05138">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-0D9488"></a>
</p>

## Why BidiFix?

Arabic reads right to left; English, file paths, URLs and numbers generally read left to right. When they appear in the same sentence, the default writing direction of a text area can make punctuation or portions of a sentence appear in an unexpected order.

BidiFix applies Unicode bidirectional isolate controls to mixed text and displays it in a native, correctly aligned floating preview. You can copy the result or replace the selection in the source application. It is focused on display direction and alignment, not translation or rewriting.

![Before and after: a mixed Arabic and English sample displayed in a left-to-right field, then after BidiFix formatting and right-to-left rendering](docs/before-after.png)

*Rendered with the actual formatter and macOS text rendering; this is an illustrative comparison, not a screenshot of a particular third-party app.*

## Features

- **Floating preview:** inspect corrected text with automatic direction detection and a manual RTL/LTR toggle.
- **Direct correction:** replace selected editable text in place using a keyboard shortcut.
- **Copy corrected text:** use the result in another application.
- **Smart isolation:** wraps English phrases, paths, links, numbers, email addresses, function calls and inline code in Unicode LTR isolates when processing Arabic-heavy lines.
- **Basic Markdown structure:** preserves common list, heading and blockquote prefixes, line breaks (including CRLF), and fenced code blocks.
- **Menu bar utility:** stays out of the Dock, supports customizable global shortcuts, font size, Arabic/English system-language UI, optional launch at login and optional clipboard auto-formatting.
- **Strip direction marks:** remove invisible BiDi controls from the preview without rewriting its visible characters.
- **Focused replacement:** aborts if the source app is no longer the paste target; offers a short-lived Undo action in the menu bar.
- **Offline:** formatting is performed on your Mac, with no account or API key.

## Quick start

1. Build and open BidiFix using the instructions below.
2. In **System Settings → Privacy & Security → Accessibility**, grant BidiFix permission to read selected text and perform the shortcuts.
3. Select a sentence containing Arabic and English.
4. Press **Control + Option + B** to preview the text. Use **Copy fixed text** or **Replace in Place** when ready.

| Shortcut | Action |
| --- | --- |
| Control + Option + B | Show floating preview |
| Control + Option + Shift + B | Correct and replace selection directly |
| Command + Return | Replace from the floating preview |
| Escape | Dismiss preview |

Change the global shortcuts, font size and clipboard behavior via the BidiFix menu bar → Settings.

## Build from source

**Requirements:** macOS 13 (Ventura) or newer, Git, and Swift 5.9+ with the macOS developer tools (Xcode or Xcode Command Line Tools).

```bash
git clone https://github.com/sakrfaisal/BidiFix.git
cd BidiFix
./Scripts/build_app.sh
open build/BidiFix.app
```

The build creates an ad-hoc-signed app bundle at `build/BidiFix.app`. It does not write to `/Applications` or replace an installed copy. For a locally built copy, you may need to grant Accessibility permission again after rebuilding.

A downloaded ZIP, when available under [Releases](../../releases), is a native macOS build rather than a browser demo. Public binaries are not Apple-notarized yet; building from source is the recommended option if macOS blocks a downloaded build.

## How it works

The standalone `BidiFixCore` library detects Arabic-heavy text on a line-by-line basis. For right-to-left lines it:

1. Removes previously inserted isolate/mark controls.
2. Identifies Latin text runs and common technical tokens.
3. Wraps embedded left-to-right runs with LRI/PDI (`U+2066`, `U+2069`).
4. Wraps the Arabic-dominant content with RLI/PDI (`U+2067`, `U+2069`).

The SwiftUI application uses a native AppKit text view to display the result with the inferred base direction. Re-formatting the same text does not stack duplicate isolate marks.

```
Sources/
  BidiFix/              Menu bar app, shortcuts, clipboard and preview
  BidiFixCore/          Pure Swift formatting engine
  BidiFixTestRunner/    Standalone regression checks
Tests/BidiFixTests/     XCTest coverage
Scripts/               Build and reproducible illustration tooling
docs/                  Visual documentation
```

## Privacy and limitations

BidiFix operates locally. Its Accessibility permission is used to capture your selection and paste the corrected text. Where direct selection access fails, BidiFix attempts a copy using the system clipboard and restores the previous clipboard contents on capture. Copying corrected text intentionally updates the clipboard. In-place replacement uses a temporary clipboard write and attempts to restore the previous contents; it skips replacement when a safe backup is unavailable. Backups are capped at 20 MB.

The last text preview is kept only for the current app session; it is not saved to disk by BidiFix. Preferences such as keyboard shortcuts and font size are stored locally. Clipboard auto-formatting is optional and disabled by default; it skips known terminals and IDEs, secure input, and text over 1 MB. Diagnostics contain version, OS and settings, not selection text or local file paths.

- Compatibility varies between applications; not every application supports selection capture or respects directional controls.
- Replacement uses plain text. Rich formatting may be lost, so preview first when editing documents. The 30-second menu bar Undo sends Command+Z to the source app; use it only before making additional edits.
- The formatter inserts invisible direction controls; avoid using its output as executable source code, identifiers or passwords.
- Arabic detection and token matching are heuristic, not a full Markdown parser or a guarantee of correct layout for every language combination.
- The initial release is focused on bidirectional alignment only.

## Tests

```bash
swift run BidiFixTestRunner
swift test
```

The checks cover base direction, English runs, paths, URLs, inline code, numbers, Markdown prefixes, empty input, email isolation, CRLF, function calls, fenced code blocks, stripping controls and idempotence. The standalone suite contains 37 passing assertions.

To regenerate the comparison image on macOS:

```bash
swiftc Sources/BidiFixCore/BidiFormatter.swift Scripts/render_demo.swift -o /tmp/bidifix-render-demo
/tmp/bidifix-render-demo docs/before-after.png
```

## Project development

See [CHANGELOG.md](CHANGELOG.md) for the real development history and [ROADMAP.md](ROADMAP.md) for the planned improvements. Bug reports and contributions are welcome, especially reproducible examples of bidirectional rendering problems. Please use synthetic text in reports; do not attach private clipboard contents.

## License

BidiFix is distributed under the [MIT License](LICENSE).

Global shortcuts are provided by [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts). See [third-party notices](THIRD_PARTY_NOTICES.md).
