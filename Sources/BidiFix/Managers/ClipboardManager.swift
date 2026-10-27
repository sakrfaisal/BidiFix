import AppKit
import CoreGraphics
import ApplicationServices
import BidiFixCore

/// Manages selection capture via Accessibility API, robust Cmd+C simulation, in-place pasting, and clipboard preservation.
public final class ClipboardManager {
    public static let shared = ClipboardManager()
    
    private var clipboardTimer: Timer?
    private var lastObservedChangeCount: Int = 0
    
    private init() {
        lastObservedChangeCount = NSPasteboard.general.changeCount
        setupAutoFixClipboardObserver()
    }
    
    /// Represents a backed up pasteboard item.
    private struct PasteboardItemBackup {
        let typeData: [NSPasteboard.PasteboardType: Data]
    }
    
    /// Backs up all current items and data on NSPasteboard.general.
    private func backupGeneralPasteboard() -> [PasteboardItemBackup] {
        let pasteboard = NSPasteboard.general
        guard let items = pasteboard.pasteboardItems else { return [] }
        
        return items.compactMap { item in
            var typeData: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    typeData[type] = data
                }
            }
            return typeData.isEmpty ? nil : PasteboardItemBackup(typeData: typeData)
        }
    }
    
    /// Restores the backed up items to NSPasteboard.general.
    private func restoreGeneralPasteboard(from backup: [PasteboardItemBackup]) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        
        guard !backup.isEmpty else { return }
        
        var newItems: [NSPasteboardItem] = []
        for itemBackup in backup {
            let item = NSPasteboardItem()
            for (type, data) in itemBackup.typeData {
                item.setData(data, forType: type)
            }
            newItems.append(item)
        }
        pasteboard.writeObjects(newItems)
    }
    
    /// Attempts to read the currently selected text directly via the macOS Accessibility API.
    private func getSelectedTextViaAccessibility() -> String? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedApp: AnyObject?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedApplicationAttribute as CFString, &focusedApp) == .success,
              let app = focusedApp else {
            return nil
        }
        
        var focusedElement: AnyObject?
        guard AXUIElementCopyAttributeValue(app as! AXUIElement, kAXFocusedUIElementAttribute as CFString, &focusedElement) == .success,
              let element = focusedElement else {
            return nil
        }
        
        var selectedTextValue: AnyObject?
        if AXUIElementCopyAttributeValue(element as! AXUIElement, kAXSelectedTextAttribute as CFString, &selectedTextValue) == .success,
           let text = selectedTextValue as? String,
           !text.isEmpty {
            return text
        }
        
        return nil
    }
    
    /// Simulates Cmd+C keystroke with full key-down and key-up sequence.
    /// Compatible with Cocoa, Carbon, WebKit, and Electron/Chromium apps.
    private func simulateCommandC() {
        let source = CGEventSource(stateID: .combinedSessionState)
        
        // 1. Explicitly release any physical modifier keys (Control: 0x3B/0x3E, Option: 0x3A/0x3D)
        for key in [0x3B, 0x3E, 0x3A, 0x3D] as [CGKeyCode] {
            if let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) {
                up.flags = []
                up.post(tap: .cghidEventTap)
            }
        }
        
        // 2. Press Command down (kVK_Command = 0x37 / 55)
        if let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: true) {
            cmdDown.flags = .maskCommand
            cmdDown.post(tap: .cghidEventTap)
        }
        
        // 3. Press 'C' down (kVK_ANSI_C = 0x08 / 8)
        if let cDown = CGEvent(keyboardEventSource: source, virtualKey: 0x08, keyDown: true) {
            cDown.flags = .maskCommand
            cDown.post(tap: .cghidEventTap)
        }
        
        // 4. Release 'C' up
        if let cUp = CGEvent(keyboardEventSource: source, virtualKey: 0x08, keyDown: false) {
            cUp.flags = .maskCommand
            cUp.post(tap: .cghidEventTap)
        }
        
        // 5. Release Command up
        if let cmdUp = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: false) {
            cmdUp.flags = []
            cmdUp.post(tap: .cghidEventTap)
        }
    }
    
    /// Simulates Cmd+V keystroke to paste text into the active application.
    private func simulateCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        
        // 1. Release modifier keys
        for key in [0x3B, 0x3E, 0x3A, 0x3D] as [CGKeyCode] {
            if let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) {
                up.flags = []
                up.post(tap: .cghidEventTap)
            }
        }
        
        // 2. Command Down
        if let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: true) {
            cmdDown.flags = .maskCommand
            cmdDown.post(tap: .cghidEventTap)
        }
        
        // 3. 'V' Down (kVK_ANSI_V = 0x09 / 9)
        if let vDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true) {
            vDown.flags = .maskCommand
            vDown.post(tap: .cghidEventTap)
        }
        
        // 4. 'V' Up
        if let vUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false) {
            vUp.flags = .maskCommand
            vUp.post(tap: .cghidEventTap)
        }
        
        // 5. Command Up
        if let cmdUp = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: false) {
            cmdUp.flags = []
            cmdUp.post(tap: .cghidEventTap)
        }
    }
    
    /// Captures the currently selected text across any active application.
    public func captureSelectedText() async -> String {
        // 1. Wait for user to release physical shortcut modifiers (Control & Option)
        for _ in 0..<12 {
            let flags = NSEvent.modifierFlags
            if !flags.contains(.control) && !flags.contains(.option) {
                break
            }
            try? await Task.sleep(nanoseconds: 20_000_000) // 20 ms
        }
        
        // Settle delay for WindowServer
        try? await Task.sleep(nanoseconds: 30_000_000) // 30 ms
        
        // 2. Try fast path: Direct Accessibility API
        if let axText = getSelectedTextViaAccessibility(), !axText.isEmpty {
            return axText
        }
        
        // 3. Simulate Cmd+C with clipboard backup and restore
        let pasteboard = NSPasteboard.general
        let backup = backupGeneralPasteboard()
        let initialChangeCount = pasteboard.changeCount
        
        simulateCommandC()
        
        var capturedText = ""
        let checkInterval: UInt64 = 20_000_000 // 20 ms
        let maxAttempts = 25 // up to 500 ms
        
        for _ in 0..<maxAttempts {
            try? await Task.sleep(nanoseconds: checkInterval)
            if pasteboard.changeCount != initialChangeCount {
                if let string = pasteboard.string(forType: .string) {
                    capturedText = string
                }
                break
            }
        }
        
        // Restore original clipboard contents immediately
        restoreGeneralPasteboard(from: backup)
        
        // 4. Try Accessibility again if pasteboard change was missed
        if capturedText.isEmpty {
            if let axText = getSelectedTextViaAccessibility(), !axText.isEmpty {
                capturedText = axText
            }
        }
        
        // Do NOT fall back to stale clipboard text to avoid showing old unrelated copies.
        return capturedText
    }
    
    /// Replaces the currently selected text in the active application with the provided fixed text.
    public func pasteText(_ text: String) async {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        
        // Pause briefly for target application to regain active focus
        try? await Task.sleep(nanoseconds: 80_000_000)
        
        simulateCommandV()
    }
    
    // MARK: - Auto-Fix Clipboard Observer
    
    private func setupAutoFixClipboardObserver() {
        clipboardTimer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let isEnabled = UserDefaults.standard.bool(forKey: "autoFixClipboardEnabled")
            guard isEnabled else { return }
            
            let pasteboard = NSPasteboard.general
            if pasteboard.changeCount != self.lastObservedChangeCount {
                self.lastObservedChangeCount = pasteboard.changeCount
                
                if let str = pasteboard.string(forType: .string),
                   !str.isEmpty,
                   BidiFormatter.detectBaseDirection(str) == .rtl {
                    let formatted = BidiFormatter.format(str)
                    if formatted != str {
                        pasteboard.clearContents()
                        pasteboard.setString(formatted, forType: .string)
                        self.lastObservedChangeCount = pasteboard.changeCount
                    }
                }
            }
        }
    }
}
