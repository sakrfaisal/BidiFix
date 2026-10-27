import AppKit
import SwiftUI
import BidiFixCore

/// Custom NSHostingView that enables immediate first-click interaction on buttons and controls.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        return true
    }
}

/// Custom NSPanel configured to float above all windows and close on Esc or outside clicks.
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
        FloatingPanelController.shared.hide()
    }
    
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // ESC
            FloatingPanelController.shared.hide()
        } else if (event.keyCode == 36 || event.keyCode == 76) && event.modifierFlags.contains(.command) {
            // ⌘+Enter to Replace in Place
            FloatingPanelController.shared.replaceInPlace()
        } else {
            super.keyDown(with: event)
        }
    }
}

/// Controller responsible for managing the lifecycle, presentation, and positioning of the floating panel.
public final class FloatingPanelController: ObservableObject {
    public static let shared = FloatingPanelController()
    
    private var panel: FloatingBidiPanel?
    private var outsideClickMonitor: Any?
    private var resignKeyObserver: Any?
    
    // Panel state observed by SwiftUI views
    @Published public var rawText: String = ""
    @Published public var formattedText: String = ""
    @Published public var direction: BidiFormatter.Direction = .rtl
    @Published public var fontSize: CGFloat = 16.0
    @Published public var copiedToast: Bool = false
    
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
        if let savedSize = UserDefaults.standard.value(forKey: "bidiFontSize") as? CGFloat, savedSize >= 12 {
            self.fontSize = savedSize
        }
        if let savedText = UserDefaults.standard.string(forKey: "bidiLastFixedText") {
            self.lastFixedText = savedText
        }
    }
    
    // MARK: - Actions
    
    public func toggleDirection() {
        let newDir: BidiFormatter.Direction = (direction == .rtl) ? .ltr : .rtl
        self.direction = newDir
        self.formattedText = BidiFormatter.format(rawText, forcedDirection: newDir)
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            withAnimation {
                self?.copiedToast = false
            }
        }
    }
    
    /// Replaces the selected text directly in the active application and closes the panel.
    public func replaceInPlace() {
        guard !formattedText.isEmpty else { return }
        let textToPaste = formattedText
        hide()
        Task {
            await ClipboardManager.shared.pasteText(textToPaste)
        }
    }
    
    /// Pastes and formats text currently stored in the clipboard.
    public func pasteFromClipboard() {
        if let str = NSPasteboard.general.string(forType: .string), !str.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.rawText = str
            let detected = BidiFormatter.detectBaseDirection(str)
            self.direction = detected
            self.formattedText = BidiFormatter.format(str)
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
        self.lastFixedText = trimmed
        UserDefaults.standard.set(trimmed, forKey: "bidiLastFixedText")
    }
    
    // MARK: - Presentation
    
    /// Displays the panel near the current mouse cursor with the given text.
    public func show(with text: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.rawText = text
            let detected = BidiFormatter.detectBaseDirection(text)
            self.direction = detected
            self.formattedText = BidiFormatter.format(text)
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                self.saveAsLastFixedText(text)
            }
            self.setupAndDisplayPanel()
        }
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
                self?.hide()
            }
        }
        
        guard let panel = self.panel else { return }
        
        // Position near mouse cursor
        positionNearCursor(panel: panel)
        
        // Show panel and activate
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        
        // Monitor global outside clicks
        startMonitoringOutsideClicks()
    }
    
    /// Hides the floating panel and tears down event monitors.
    public func hide() {
        stopMonitoringOutsideClicks()
        panel?.orderOut(nil)
    }
    
    private func positionNearCursor(panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let panelSize = panel.frame.size
        
        let targetScreen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        
        guard let screen = targetScreen else {
            panel.center()
            return
        }
        
        let visibleFrame = screen.visibleFrame
        
        var originX = mouse.x + 12
        var originY = mouse.y - panelSize.height - 12
        
        if originX + panelSize.width > visibleFrame.maxX {
            originX = mouse.x - panelSize.width - 12
        }
        if originX < visibleFrame.minX {
            originX = visibleFrame.minX + 10
        }
        if originY < visibleFrame.minY {
            originY = mouse.y + 12
        }
        if originY + panelSize.height > visibleFrame.maxY {
            originY = visibleFrame.maxY - panelSize.height - 10
        }
        
        panel.setFrameOrigin(NSPoint(x: originX, y: originY))
    }
    
    private func startMonitoringOutsideClicks() {
        stopMonitoringOutsideClicks()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self = self, let panel = self.panel, panel.isVisible else { return }
            let clickLocation = NSEvent.mouseLocation
            if !panel.frame.contains(clickLocation) {
                DispatchQueue.main.async {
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
