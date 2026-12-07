import AppKit
import ApplicationServices

/// Manages Accessibility permissions needed to simulate Cmd+C via CGEvent.
@MainActor
public final class AccessibilityManager: ObservableObject {
    public static let shared = AccessibilityManager()
    
    @Published public private(set) var isTrusted: Bool = false
    
    private init() {
        checkStatus()
    }
    
    /// Checks if Accessibility is currently granted.
    @discardableResult
    public func checkStatus() -> Bool {
        let trusted = AXIsProcessTrusted()
        self.isTrusted = trusted
        return trusted
    }
    
    /// Requests Accessibility permission via the native system prompt and opens System Settings.
    public func requestPermission(promptSystemDialog: Bool = true) {
        if promptSystemDialog {
            // Documented string equivalent of kAXTrustedCheckOptionPrompt.
            // Using the literal avoids importing a mutable C global into
            // strict-concurrency checking.
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            self.isTrusted = AXIsProcessTrustedWithOptions(options)
        }
        openSystemSettings()
    }
    
    /// Opens macOS System Settings directly to Privacy & Security -> Accessibility.
    public func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
