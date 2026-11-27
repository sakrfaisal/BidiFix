# Changelog

This log records actual changes, followed by the first public release preparation. It does not retroactively invent previous releases.

## 0.1.0 — initial public release

Based on the earlier alignment-only version of BidiFix.

- Prepared the project for public distribution under the MIT license.
- Documented the real formatting behavior, system requirements, privacy and compatibility limitations.
- Added a reproducible before/after visual example.
- Removed the obsolete Xcode project and unused raster menu bar images. Swift Package Manager is the supported build path.
- Changed the build script to package locally without modifying the installed application.
- Kept the last text preview in memory instead of saving text to preferences.
- Added automated build, regression and packaging checks.

## Development before the public release

- **2026-10-28:** Added automatic installation to the original development build script. Public packaging now builds without installing.
- **2026-10-27:** Improved the preview's distinction between missing Accessibility permission and an empty selection.
- **2026-10-27:** Improved simulated copy handling and removed stale clipboard fallback.
- **2026-10-27:** Initial native macOS menu bar app, floating preview, Unicode BiDi formatting, shortcuts and tests.

The public repository preserves the original commit dates and changes, with account no-reply author metadata for privacy.
