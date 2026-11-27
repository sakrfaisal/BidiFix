import AppKit
import CoreGraphics
import ApplicationServices
import Carbon
import BidiFixCore

/// Manages selection capture via Accessibility API, robust Cmd+C simulation, in-place pasting, and clipboard preservation.
///
/// All pasteboard and AppKit interaction is main-actor isolated. The class also
/// suspends the auto-fix observer while it writes to the pasteboard itself, so
/// the observer cannot rewrite a user-forced direction or race an in-flight paste.
@MainActor
public final class ClipboardManager {
    public static let shared = ClipboardManager()

    private static let autoFixEnabledKey = "autoFixClipboardEnabled"
    private static let modifierReleaseAttempts = 12
    private static let modifierReleaseInterval: UInt64 = 20_000_000 // 20 ms
    private static let pasteSettleDelay: UInt64 = 80_000_000 // 80 ms
    private static let pasteboardRestoreDelay: UInt64 = 300_000_000 // 300 ms
    /// Do not read arbitrarily large pasteboard payloads into memory.
    private static let maxPasteboardBackupBytes = 20 * 1024 * 1024 // 20 MB
    /// The auto-fix observer only rewrites reasonably sized text.
    private static let maxAutoFixStringBytes = 1 * 1024 * 1024 // 1 MB

    /// Terminals and IDEs where silently rewriting the clipboard is more
    /// harmful than helpful (code, commands, escape sequences).
    private static let autoFixExcludedBundleIDs: Set<String> = [
        "com.apple.Terminal",
        "com.googlecode.iterm2",
        "dev.warp.Warp-Stable",
        "com.mitchellh.ghostty",
        "net.kovidgoyal.kitty",
        "org.alacritty",
        "com.microsoft.VSCode",
        "com.microsoft.VSCodeInsiders",
        "com.apple.dt.Xcode",
        "com.jetbrains.intellij",
        "com.jetbrains.intellij.ce",
        "com.jetbrains.pycharm",
        "com.jetbrains.pycharm.ce",
        "com.jetbrains.webstorm",
        "com.jetbrains.CLion",
        "com.jetbrains.goland",
        "com.jetbrains.rider",
        "com.google.android.studio"
    ]

    private var clipboardTimer: Timer?
    private var defaultsObserver: NSObjectProtocol?
    private var lastObservedChangeCount: Int = 0

    /// True while this class itself is reading/writing the pasteboard. The
    /// auto-fix observer must not react to our own temporary clipboard writes.
    private var isHandlingPasteboardInternally = false

    /// Prevents two global-shortcut invocations from overlapping.
    private var isOperationInProgress = false

    private init() {
        lastObservedChangeCount = NSPasteboard.general.changeCount
        setupAutoFixClipboardObserver()
    }

    // MARK: - Exclusive operation gate

    /// Runs `operation` only when no other clipboard operation is in progress.
    /// Returns `nil` when the operation was skipped.
    @discardableResult
    public func performExclusive<T>(_ operation: () async -> T) async -> T? {
        guard !isOperationInProgress else { return nil }
        isOperationInProgress = true
        defer { isOperationInProgress = false }
        return await operation()
    }

    // MARK: - Pasteboard backup / restore

    /// Represents a backed up pasteboard item.
    private struct PasteboardItemBackup {
        let typeData: [NSPasteboard.PasteboardType: Data]
    }

    /// Backs up all current items and data on NSPasteboard.general.
    /// Returns `nil` when the pasteboard has items but none of their data could
    /// be read, or when the payload exceeds the memory cap. In both cases the
    /// caller must not clear the clipboard.
    private func backupGeneralPasteboard() -> [PasteboardItemBackup]? {
        let pasteboard = NSPasteboard.general
        guard let items = pasteboard.pasteboardItems else { return [] }
        if items.isEmpty { return [] }

        var totalBytes = 0
        var backups: [PasteboardItemBackup] = []

        for item in items {
            var typeData: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    totalBytes += data.count
                    if totalBytes > Self.maxPasteboardBackupBytes {
                        return nil
                    }
                    typeData[type] = data
                }
            }
            if !typeData.isEmpty {
                backups.append(PasteboardItemBackup(typeData: typeData))
            }
        }

        return backups.isEmpty ? nil : backups
    }

    /// Restores the backed up items to NSPasteboard.general and marks the
    /// resulting change as already observed.
    private func restoreGeneralPasteboard(from backup: [PasteboardItemBackup]) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        if !backup.isEmpty {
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

        lastObservedChangeCount = pasteboard.changeCount
    }

    // MARK: - Accessibility fast path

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

    // MARK: - Key simulation

    /// Simulates a Command+key keystroke with a full key-down/up sequence.
    /// Also releases Control, Option, and Shift so a held shortcut modifier
    /// cannot leak into the synthesized Cmd+C / Cmd+V event.
    private func simulateCommandKey(_ virtualKey: CGKeyCode) {
        let source = CGEventSource(stateID: .combinedSessionState)

        // kVK_Control (0x3B/0x3E), kVK_Option (0x3A/0x3D), kVK_Shift (0x38/0x3C)
        for key in [0x3B, 0x3E, 0x3A, 0x3D, 0x38, 0x3C] as [CGKeyCode] {
            if let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) {
                up.flags = []
                up.post(tap: .cghidEventTap)
            }
        }

        // Command down (kVK_Command = 0x37)
        if let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: true) {
            cmdDown.flags = .maskCommand
            cmdDown.post(tap: .cghidEventTap)
        }

        // Key down
        if let keyDown = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: true) {
            keyDown.flags = .maskCommand
            keyDown.post(tap: .cghidEventTap)
        }

        // Key up
        if let keyUp = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: false) {
            keyUp.flags = .maskCommand
            keyUp.post(tap: .cghidEventTap)
        }

        // Command up
        if let cmdUp = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: false) {
            cmdUp.flags = []
            cmdUp.post(tap: .cghidEventTap)
        }
    }

    // MARK: - Capture

    /// Captures the currently selected text across any active application.
    public func captureSelectedText() async -> String {
        // Without Accessibility the simulated Cmd+C cannot reach the target app.
        // Fail fast so the UI can show the permission state instead of stale text.
        guard AXIsProcessTrusted() else { return "" }

        // 1. Wait for the user to release physical shortcut modifiers.
        //    Shift is included: the in-place shortcut is Control+Option+Shift+B,
        //    and a held Shift would turn Cmd+C into Cmd+Shift+C.
        let relevantModifiers: NSEvent.ModifierFlags = [.control, .option, .shift]
        for _ in 0..<Self.modifierReleaseAttempts {
            if NSEvent.modifierFlags.intersection(relevantModifiers).isEmpty {
                break
            }
            try? await Task.sleep(nanoseconds: Self.modifierReleaseInterval)
        }

        // Settle delay for WindowServer.
        try? await Task.sleep(nanoseconds: 30_000_000) // 30 ms

        // 2. Try the fast path: direct Accessibility API.
        if let axText = getSelectedTextViaAccessibility(), !axText.isEmpty {
            return axText
        }

        // 3. Simulate Cmd+C with clipboard backup and restore.
        let pasteboard = NSPasteboard.general
        guard let backup = backupGeneralPasteboard() else {
            // The clipboard payload is too large or unreadable. Do not risk
            // overwriting it; fall back to the Accessibility API only.
            return getSelectedTextViaAccessibility() ?? ""
        }
        let initialChangeCount = pasteboard.changeCount

        // Keep the auto-fix observer away from the temporary Cmd+C contents.
        isHandlingPasteboardInternally = true
        defer { isHandlingPasteboardInternally = false }

        simulateCommandKey(0x08) // C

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

        // Restore the original clipboard contents.
        restoreGeneralPasteboard(from: backup)

        // 4. Try Accessibility again if the pasteboard change was missed.
        if capturedText.isEmpty {
            if let axText = getSelectedTextViaAccessibility(), !axText.isEmpty {
                capturedText = axText
            }
        }

        // Do NOT fall back to stale clipboard text to avoid showing old unrelated copies.
        return capturedText
    }

    // MARK: - Paste

    /// Replaces the currently selected text in the active application with the provided fixed text.
    /// - Parameter targetProcessIdentifier: When provided, the paste is performed
    ///   only if that process is frontmost; otherwise the clipboard is restored
    ///   and `false` is returned.
    /// - Returns: `true` when the paste was sent.
    @discardableResult
    public func pasteText(_ text: String, targetProcessIdentifier: pid_t? = nil) async -> Bool {
        guard !text.isEmpty else { return false }

        let pasteboard = NSPasteboard.general
        guard let backup = backupGeneralPasteboard() else {
            // Do not overwrite a clipboard that cannot be safely backed up.
            return false
        }

        // Suspend the auto-fix observer for the whole write/paste/restore cycle.
        // Without this, a user-forced LTR result could be rewritten to RTL by
        // the observer before the target application receives Cmd+V.
        isHandlingPasteboardInternally = true
        defer {
            isHandlingPasteboardInternally = false
            lastObservedChangeCount = NSPasteboard.general.changeCount
        }

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        let writtenChangeCount = pasteboard.changeCount
        lastObservedChangeCount = writtenChangeCount

        // Give the target application time to regain active focus.
        try? await Task.sleep(nanoseconds: Self.pasteSettleDelay)

        // Focus guard: never paste into a different app than the one the text
        // was captured from.
        if let targetProcessIdentifier,
           NSWorkspace.shared.frontmostApplication?.processIdentifier != targetProcessIdentifier {
            if pasteboard.changeCount == writtenChangeCount {
                restoreGeneralPasteboard(from: backup)
            }
            return false
        }

        // A different clipboard owner may have copied something during the
        // focus delay. Never paste their new content in place of this result.
        guard pasteboard.changeCount == writtenChangeCount else { return false }

        simulateCommandKey(0x09) // V

        // Wait for the target application to consume the paste before restoring.
        // This delay is deliberately conservative; slow Electron apps may need
        // manual tuning after testing.
        try? await Task.sleep(nanoseconds: Self.pasteboardRestoreDelay)

        if pasteboard.changeCount == writtenChangeCount {
            restoreGeneralPasteboard(from: backup)
        }
        return true
    }

    /// Sends Command+Z to the frontmost application. Used to undo an in-place
    /// replacement after the source app has been reactivated.
    public func sendUndo() async {
        simulateCommandKey(0x06) // Z
    }

    // MARK: - Auto-Fix Clipboard Observer

    private func setupAutoFixClipboardObserver() {
        updateClipboardTimerState()

        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateClipboardTimerState()
            }
        }
    }

    /// Starts or stops the timer exactly when the setting changes. When the
    /// feature is disabled there are no timer wake-ups at all.
    private func updateClipboardTimerState() {
        let isEnabled = UserDefaults.standard.bool(forKey: Self.autoFixEnabledKey)

        if isEnabled {
            startClipboardTimerIfNeeded()
        } else {
            clipboardTimer?.invalidate()
            clipboardTimer = nil
        }
    }

    private func startClipboardTimerIfNeeded() {
        guard clipboardTimer == nil else { return }

        // Do not process whatever was already on the clipboard when the timer starts.
        lastObservedChangeCount = NSPasteboard.general.changeCount

        clipboardTimer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkClipboardForAutoFix()
            }
        }
    }

    private func checkClipboardForAutoFix() {
        guard UserDefaults.standard.bool(forKey: Self.autoFixEnabledKey) else { return }
        guard !isHandlingPasteboardInternally else { return }

        let pasteboard = NSPasteboard.general

        // Never rewrite code or commands copied from terminals/IDEs.
        if let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
           Self.autoFixExcludedBundleIDs.contains(bundleID) {
            lastObservedChangeCount = pasteboard.changeCount
            return
        }

        // Never touch text copied from a secure input field (password managers,
        // password prompts, etc.). Mark it as observed so it is not processed later.
        if IsSecureEventInputEnabled() {
            lastObservedChangeCount = pasteboard.changeCount
            return
        }

        guard pasteboard.changeCount != lastObservedChangeCount else { return }
        lastObservedChangeCount = pasteboard.changeCount

        guard let str = pasteboard.string(forType: .string),
              !str.isEmpty,
              str.utf8.count <= Self.maxAutoFixStringBytes,
              BidiFormatter.detectBaseDirection(str) == .rtl else {
            return
        }

        let formatted = BidiFormatter.format(str)
        guard formatted != str else { return }

        isHandlingPasteboardInternally = true
        pasteboard.clearContents()
        pasteboard.setString(formatted, forType: .string)
        lastObservedChangeCount = pasteboard.changeCount
        isHandlingPasteboardInternally = false
    }
}
