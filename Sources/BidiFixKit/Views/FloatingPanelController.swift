import AppKit
import SwiftUI
import BidiFixCore

/// Custom NSHostingView that enables immediate first-click interaction on buttons and controls.
@MainActor
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        return true
    }
}

/// Public factory for views hosted outside this module (the writing-assistant
/// panel) that need the same first-click behaviour as the BiDi panel.
@MainActor
public enum PanelHosting {
    public static func firstMouseHostingView<Content: View>(rootView: Content) -> NSView {
        FirstMouseHostingView(rootView: rootView)
    }
}

/// Custom NSPanel configured to float above all windows and close on Esc or outside clicks.
@MainActor
final class FloatingBidiPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.titled, .fullSizeContentView, .resizable],
            backing: .buffered,
            defer: false
        )
        
        self.level = .floating
        self.isFloatingPanel = true
        self.titleVisibility = .hidden
        self.titlebarAppearsTransparent = true
        self.isMovableByWindowBackground = true
        self.isReleasedWhenClosed = false
        self.hasShadow = true
        self.backgroundColor = .clear
        self.isOpaque = false
        self.animationBehavior = .utilityWindow
        self.hidesOnDeactivate = false
    }
    
    override var canBecomeKey: Bool {
        return true
    }
    
    override var canBecomeMain: Bool {
        return true
    }
    
    override func cancelOperation(_ sender: Any?) {
        FloatingPanelController.shared.hide(restoringFocus: true)
    }
    
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // ESC
            FloatingPanelController.shared.hide(restoringFocus: true)
        } else if (event.keyCode == 36 || event.keyCode == 76) && event.modifierFlags.contains(.command) {
            // ⌘+Enter to Replace in Place
            FloatingPanelController.shared.replaceInPlace()
        } else {
            super.keyDown(with: event)
        }
    }
}

/// Controller responsible for managing the lifecycle, presentation, and positioning of the floating panel.
@MainActor
public final class FloatingPanelController: ObservableObject {
    public static let shared = FloatingPanelController()
    
    private var panel: FloatingBidiPanel?
    private var outsideClickMonitor: Any?
    private var resignKeyObserver: Any?
    private var defaultsObserver: NSObjectProtocol?
    
    // Panel state observed by SwiftUI views
    @Published public var rawText: String = ""
    @Published public var formattedText: String = ""
    @Published public var direction: BidiFormatter.Direction = .rtl
    @Published public var fontSize: CGFloat = 16.0
    @Published public var copiedToast: Bool = false
    
    /// True only when the panel was opened from a live selection via the
    /// shortcut, so Replace can safely target the source application.
    @Published public private(set) var canReplaceInPlace: Bool = false
    @Published public private(set) var canUndo: Bool = false
    
    private var sourceApp: NSRunningApplication?
    private var undoContext: (app: NSRunningApplication, expires: Date)?
    private var undoTimerTask: Task<Void, Never>?
    
    // Persisted last fixed text for the Menu Bar
    @Published public var lastFixedText: String = ""
    
    public var lastFixedTextPreview: String {
        let clean = lastFixedText.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.count > 32 {
            return String(clean.prefix(29)) + "..."
        }
        return clean
    }
    
    private init() {
        let savedSize = UserDefaults.standard.double(forKey: "bidiFontSize")
        if savedSize >= 12 {
            self.fontSize = CGFloat(min(36, savedSize))
        }
        if let savedText = UserDefaults.standard.string(forKey: "bidiLastFixedText") {
            self.lastFixedText = savedText
        }

        // Keep the open panel in sync with the Settings slider.
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let size = UserDefaults.standard.double(forKey: "bidiFontSize")
                guard size >= 12 else { return }
                let clamped = CGFloat(min(36, size))
                if clamped != self.fontSize {
                    self.fontSize = clamped
                }
            }
        }
    }
    
    // MARK: - Actions
    
    public func toggleDirection() {
        let newDir: BidiFormatter.Direction = (direction == .rtl) ? .ltr : .rtl
        self.direction = newDir
        self.formattedText = BidiFormatter.format(rawText, forcedDirection: newDir)
    }
    
    /// Removes all Unicode BiDi isolate/mark controls from the visible text,
    /// leaving plain text that can be copied into apps that mishandle isolates.
    public func stripBiDiControls() {
        let stripped = BidiFormatter.cleanBiDiControls(formattedText)
        self.rawText = BidiFormatter.cleanBiDiControls(rawText)
        self.formattedText = stripped
    }
    
    public func increaseFontSize() {
        fontSize = min(36, fontSize + 2)
        UserDefaults.standard.set(fontSize, forKey: "bidiFontSize")
    }
    
    public func decreaseFontSize() {
        fontSize = max(12, fontSize - 2)
        UserDefaults.standard.set(fontSize, forKey: "bidiFontSize")
    }
    
    public func copyFixedText() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(formattedText, forType: .string)
        withAnimation {
            copiedToast = true
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            withAnimation {
                self?.copiedToast = false
            }
        }
    }
    
    /// Replaces the selected text directly in the active application and closes the panel.
    public func replaceInPlace() {
        guard canReplaceInPlace, let app = sourceApp, !formattedText.isEmpty else {
            NSSound.beep()
            return
        }
        let textToPaste = formattedText
        let targetPID = app.processIdentifier

        hide(restoringFocus: false)

        Task { @MainActor in
            app.activate(options: [.activateIgnoringOtherApps])
            try? await Task.sleep(nanoseconds: 80_000_000)

            let didPaste = await ClipboardManager.shared.performExclusive {
                await ClipboardManager.shared.pasteText(textToPaste, targetProcessIdentifier: targetPID)
            } ?? false

            if didPaste {
                registerReplacement(app: app)
            } else {
                NSSound.beep()
            }
        }
    }
    
    /// Enables the menu-bar undo entry for a short window after a successful
    /// in-place replacement.
    public func registerReplacement(app: NSRunningApplication) {
        undoContext = (app, Date().addingTimeInterval(30))
        canUndo = true

        undoTimerTask?.cancel()
        undoTimerTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            guard !Task.isCancelled else { return }
            self?.undoContext = nil
            self?.canUndo = false
        }
    }
    
    /// Sends Command+Z to the source application to undo the last replacement.
    /// Only valid for a short window so it cannot roll back unrelated edits.
    public func undoLastReplacement() {
        guard let context = undoContext, context.expires > Date() else {
            undoContext = nil
            canUndo = false
            return
        }
        undoContext = nil
        canUndo = false
        undoTimerTask?.cancel()

        let app = context.app
        let targetPID = app.processIdentifier
        Task { @MainActor in
            app.activate(options: [.activateIgnoringOtherApps])
            try? await Task.sleep(nanoseconds: 80_000_000)
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == targetPID else {
                NSSound.beep()
                return
            }
            await ClipboardManager.shared.performExclusive {
                await ClipboardManager.shared.sendUndo()
            }
        }
    }
    
    /// Pastes and formats text currently stored in the clipboard.
    public func pasteFromClipboard() {
        if let str = NSPasteboard.general.string(forType: .string), !str.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.rawText = str
            let detected = BidiFormatter.detectBaseDirection(str)
            self.direction = detected
            self.formattedText = BidiFormatter.format(str)
            self.canReplaceInPlace = false
            self.sourceApp = nil
            saveAsLastFixedText(str)
        }
    }
    
    /// Shows the last fixed text in the floating window.
    public func showLastText() {
        guard !lastFixedText.isEmpty else { return }
        show(with: lastFixedText)
    }
    
    /// Copies the last fixed text directly to the clipboard.
    public func copyLastText() {
        guard !lastFixedText.isEmpty else { return }
        let formatted = BidiFormatter.format(lastFixedText)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(formatted, forType: .string)
    }
    
    private func saveAsLastFixedText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // Do not let the convenience cache grow without bound.
        guard trimmed.count <= 50_000 else { return }
        self.lastFixedText = trimmed
        UserDefaults.standard.set(trimmed, forKey: "bidiLastFixedText")
    }
    
    /// Clears the cached last text (memory and UserDefaults).
    public func clearLastText() {
        lastFixedText = ""
        UserDefaults.standard.removeObject(forKey: "bidiLastFixedText")
    }

    /// Records the most recent raw text from the direct in-place shortcut, so
    /// the menu bar "last text" entry is also updated outside the panel flow.
    public func recordLastFixedText(_ text: String) {
        saveAsLastFixedText(text)
    }
    
    // MARK: - Presentation
    
    /// Displays the panel near the current mouse cursor with the given text.
    /// - Parameter canReplaceInPlace: Pass `true` only when the text came from a
    ///   live selection in the current frontmost app.
    public func show(with text: String, canReplaceInPlace: Bool = false) {
        // Refresh permission state before deciding what the panel should show.
        _ = AccessibilityManager.shared.checkStatus()

        let frontmost = NSWorkspace.shared.frontmostApplication
        self.sourceApp = canReplaceInPlace ? frontmost : nil
        self.canReplaceInPlace = canReplaceInPlace && frontmost != nil

        self.rawText = text
        let detected = BidiFormatter.detectBaseDirection(text)
        self.direction = detected
        self.formattedText = BidiFormatter.format(text)
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.saveAsLastFixedText(text)
        }
        self.setupAndDisplayPanel()
    }
    
    private func setupAndDisplayPanel() {
        if panel == nil {
            let initialRect = NSRect(x: 0, y: 0, width: 500, height: 280)
            let newPanel = FloatingBidiPanel(contentRect: initialRect)
            
            let contentView = FloatingPanelView(controller: self)
            let hostingView = FirstMouseHostingView(rootView: contentView)
            newPanel.contentView = hostingView
            self.panel = newPanel
            
            // Listen for window resign key to close on click outside
            self.resignKeyObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification,
                object: newPanel,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.hide()
                }
            }
        }
        
        guard let panel = self.panel else { return }
        
        // Position near mouse cursor
        PanelPlacement.nearCursor(panel)
        
        // Show panel and activate
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        
        // Monitor global outside clicks
        startMonitoringOutsideClicks()
    }
    
    /// Hides the floating panel and tears down event monitors.
    /// - Parameter restoringFocus: Reactivate the app the text was captured from.
    ///   Use it for Esc, never for outside clicks (that would steal focus back).
    public func hide(restoringFocus: Bool = false) {
        stopMonitoringOutsideClicks()
        panel?.orderOut(nil)

        if restoringFocus, let app = sourceApp, !app.isActive {
            app.activate(options: [.activateIgnoringOtherApps])
        }
    }
    
    private func startMonitoringOutsideClicks() {
        stopMonitoringOutsideClicks()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self, let panel = self.panel, panel.isVisible else { return }
                let clickLocation = NSEvent.mouseLocation
                if !panel.frame.contains(clickLocation) {
                    self.hide()
                }
            }
        }
    }
    
    private func stopMonitoringOutsideClicks() {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
    }
}
