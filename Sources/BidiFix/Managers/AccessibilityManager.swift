import AppKit
import ApplicationServices

/// Manages Accessibility permissions needed to simulate Cmd+C via CGEvent.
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
        DispatchQueue.main.async {
            self.isTrusted = trusted
        }
        return trusted
    }
    
    /// Requests Accessibility permission via the native system prompt and opens System Settings.
    public func requestPermission(promptSystemDialog: Bool = true) {
        if promptSystemDialog {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            let trusted = AXIsProcessTrustedWithOptions(options)
            DispatchQueue.main.async {
                self.isTrusted = trusted
            }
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
