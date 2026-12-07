import AppKit
@preconcurrency import KeyboardShortcuts
import BidiFixCore

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The writing-assistant app installs its extra shortcut and settings
    /// section here. The alignment-only app leaves this nil, so `BidiFixKit`
    /// never needs to import the AI module.
    public static var additionalLaunchHandler: (() -> Void)?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure menu bar only / accessory mode (no Dock icon)
        NSApp.setActivationPolicy(.accessory)

        // Touch the clipboard manager at launch so its auto-fix observer starts
        // immediately when the user has enabled that setting. Previously the
        // manager was first created inside a shortcut handler, which meant the
        // auto-fix feature did nothing until the user pressed a shortcut.
        _ = ClipboardManager.shared

        // Request Accessibility permission on launch if it is not granted.
        // Ad-hoc rebuilds change the code identity, so permission can be lost
        // after every build; do not suppress this behind a one-time flag.
        if !AccessibilityManager.shared.checkStatus() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                // Documented string equivalent of kAXTrustedCheckOptionPrompt.
                let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(options)
            }
        }

        // Register global shortcut handlers
        setupGlobalShortcutListeners()

        // Variant-specific wiring (writing assistant) runs after the shared
        // alignment setup so both apps start from the same baseline.
        Self.additionalLaunchHandler?()
    }

    private func setupGlobalShortcutListeners() {
        // Shortcut 1: Floating Preview Panel (default: ⌃⌥B)
        KeyboardShortcuts.onKeyUp(for: .fixBidi) {
            Task { @MainActor in
                guard let capturedText = await ClipboardManager.shared.performExclusive({
                    await ClipboardManager.shared.captureSelectedText()
                }) else {
                    return
                }

                FloatingPanelController.shared.show(with: capturedText, canReplaceInPlace: true)
            }
        }

        // Shortcut 2: Direct In-Place Replacement (default: ⌃⌥⇧B)
        KeyboardShortcuts.onKeyUp(for: .fixBidiInPlace) {
            Task { @MainActor in
                let sourceApp = NSWorkspace.shared.frontmostApplication
                let targetPID = sourceApp?.processIdentifier

                await ClipboardManager.shared.performExclusive {
                    let capturedText = await ClipboardManager.shared.captureSelectedText()
                    let trimmed = capturedText.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }

                    FloatingPanelController.shared.recordLastFixedText(capturedText)

                    let formatted = BidiFormatter.format(capturedText)
                    let didPaste = await ClipboardManager.shared.pasteText(
                        formatted,
                        targetProcessIdentifier: targetPID
                    )
                    if didPaste, let sourceApp {
                        FloatingPanelController.shared.registerReplacement(app: sourceApp)
                    }
                }
            }
        }
    }
}
