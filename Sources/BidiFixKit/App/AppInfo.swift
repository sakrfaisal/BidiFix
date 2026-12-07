import Foundation

/// Runtime identity of the current app.
///
/// Both apps share `BidiFixKit`, but each bundle carries a different display
/// name and a `BidiFixHasWritingAssistant` flag in its Info.plist. That keeps
/// the shared settings UI aware of the variant without recompiling it.
public enum AppInfo {
    public static var displayName: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? "BidiFix"
    }

    public static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "1.1.0"
    }

    public static var hasWritingAssistant: Bool {
        Bundle.main.object(forInfoDictionaryKey: "BidiFixHasWritingAssistant") as? Bool ?? false
    }

    public static var variantDescription: String {
        hasWritingAssistant
            ? String(localized: "Alignment + Writing Assistant")
            : String(localized: "Alignment only")
    }
}
