# AGENTS.md — BidiFix (alignment-only edition)

This repository is the **public, alignment-only** edition of BidiFix: a macOS 13+
menu bar utility that fixes the display direction of mixed Arabic/English text.
It is published at `https://github.com/sakrfaisal/BidiFix`.

A separate, personal package (`~/projects/bidifix_ai`) consumes `BidiFixCore` and
`BidiFixKit` from this checkout as a local dependency. That package owns all
writing-assistant / AI code. **This repository must stay free of it.**

## Hard rules

- Never add writing-assistant, Gemini, API-key, or network-calling code here.
  `Scripts/check.sh` fails if the built binary contains AI symbols.
- Never commit secrets, personal AI code, or internal planning documents.
- `BidiFixCore` must not import AppKit or SwiftUI. It is pure Foundation/Unicode.
- Do not duplicate alignment logic in `Apps/BidiFix`; it is a thin shell only.
- Keep English and Arabic localizations in sync. Both
  `Resources/{en,ar}.lproj/Localizable.strings` currently have 97 keys; add or
  remove keys in both files in the same change.
- `BidiFixKit`'s public API is consumed by the downstream personal app. Prefer
  additive changes. Do **not** remove these extension points:
  `AppDelegate.additionalLaunchHandler`, `SettingsView.assistantShortcutRow`,
  `SettingsView.assistantSettingsSection`,
  `SettingsView.assistantDiagnosticsSummary`,
  `FloatingPanelController.firstMouseHostingView`, and
  `AppInfo.hasWritingAssistant`. They are intentionally `nil`/`false` here.
- Every formatter behavior change needs a regression case in
  `Sources/BidiFixTestRunner/main.swift` (and/or `Tests/BidiFixTests`).
- Do not hand-edit `build/` artifacts. Rebuild with the scripts.

## Layout

| Path | Role |
| --- | --- |
| `Sources/BidiFixCore/BidiFormatter.swift` | Unicode BiDi engine: detection, LTR runs, Markdown prefixes, formatting, control stripping |
| `Sources/BidiFixKit/App/` | `AppDelegate`, `AppInfo` |
| `Sources/BidiFixKit/Managers/` | Clipboard capture/paste and Accessibility permission |
| `Sources/BidiFixKit/Views/` | Floating panel, settings, menu bar, icon, panel placement |
| `Sources/BidiFixKit/Shortcuts/` | Global shortcut names |
| `Sources/BidiFixKit/Resources/` | `Info.plist`, icon, `en`/`ar` localizations |
| `Apps/BidiFix/BidiFixApp.swift` | Menu-bar `@main` shell |
| `Sources/BidiFixTestRunner/main.swift` | Custom assertion runner (37 checks) |
| `Tests/BidiFixTests/` | XCTest suite |
| `Scripts/` | Build, package, full check gate |

## Commands

```bash
swift build --product BidiFix          # dev build
swift run BidiFixTestRunner            # 37 regression checks
swift test                             # XCTest (also run by CI)
./Scripts/check.sh                     # strict build + checks + package + identity/signature gate
./Scripts/build_app.sh                 # package build/BidiFix.app
./Scripts/build_app.sh --install --restart   # install to /Applications and relaunch
open Package.swift                     # Xcode project is intentionally untracked
```

Requirements: macOS 13+, Swift 5.9+. Dependency: KeyboardShortcuts `1.15.0`
(pinned exactly).

## Packaging and identity

- Bundle: `build/BidiFix.app`, identifier `com.bidifix.app`, executable
  `BidiFix`, `LSUIElement=true`.
- `Scripts/build_app.sh` copies `Sources/BidiFixKit/Resources/Info.plist` into the
  bundle and rewrites identifier, executable, display name, and
  `BidiFixHasWritingAssistant=false`. If you change the template plist, keep
  these rewritten keys consistent.
- Signing defaults to auto-detected `BidiFix Dev`, otherwise ad-hoc (`-`).
  Ad-hoc re-signing changes the code identity: macOS may ask for **Accessibility**
  again and Keychain may prompt on next access. That is expected, not a bug.
- Version lives in `Resources/Info.plist` (`CFBundleShortVersionString`,
  `CFBundleVersion`); update `CHANGELOG.md` with user-visible changes.

## Runtime flow (alignment)

- `⌃⌥B` opens the floating preview; `⌃⌥⇧B` replaces the selection in place.
- Selection capture and paste go through
  `ClipboardManager.shared.performExclusive` so the user clipboard is restored
  and concurrent operations serialize.
- Paste is aborted when the source app is no longer the target
  (`targetProcessIdentifier`). Successful replacements are registered with
  `FloatingPanelController.shared.registerReplacement` for the short-lived Undo.
- The app runs from `/Applications` via `open`. Launching the UI executable
  directly from a terminal session can abort in `HIServices _RegisterApplication`;
  always package and `open` the bundle to test UI behavior.

## CI

`.github/workflows/ci.yml` on `main` runs: strict build, `BidiFixTestRunner`,
`swift test`, packaging, and bundle validation. Keep `main` green; the public
repo mirrors it.
