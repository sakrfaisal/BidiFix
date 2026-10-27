import AppKit
import KeyboardShortcuts
import BidiFixCore

public final class AppDelegate: NSObject, NSApplicationDelegate {
    
    public func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure menu bar only / accessory mode (no Dock icon)
        NSApp.setActivationPolicy(.accessory)
        
        // Request Accessibility permission on first launch if not yet granted
        let hasPromptedKey = "hasPromptedAccessibilityOnLaunch"
        let hasPrompted = UserDefaults.standard.bool(forKey: hasPromptedKey)
        if !AccessibilityManager.shared.checkStatus() && !hasPrompted {
            UserDefaults.standard.set(true, forKey: hasPromptedKey)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(options)
            }
        }
        
        // Register global shortcut handlers
        setupGlobalShortcutListeners()
    }
    
    private func setupGlobalShortcutListeners() {
        // Shortcut 1: Floating Preview Panel (default: ⌃⌥B)
        KeyboardShortcuts.onKeyUp(for: .fixBidi) {
            Task {
                let capturedText = await ClipboardManager.shared.captureSelectedText()
                await MainActor.run {
                    FloatingPanelController.shared.show(with: capturedText)
                }
            }
        }
        
        // Shortcut 2: Direct In-Place Replacement (default: ⌃⌥⇧B)
        KeyboardShortcuts.onKeyUp(for: .fixBidiInPlace) {
            Task {
                let capturedText = await ClipboardManager.shared.captureSelectedText()
                guard !capturedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                let formatted = BidiFormatter.format(capturedText)
                await ClipboardManager.shared.pasteText(formatted)
            }
        }
    }
}
