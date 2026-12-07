import AppKit
import SwiftUI

/// Window controller for presenting the Settings window.
@MainActor
public final class SettingsWindowController {
    public static let shared = SettingsWindowController()
    
    private var window: NSWindow?
    
    private init() {}
    
    public func show() {
        if window == nil {
            let hostingView = NSHostingView(rootView: SettingsView())
            let newWindow = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 500, height: SettingsView.preferredHeight),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            newWindow.title = String(format: String(localized: "%@ Settings"), AppInfo.displayName)
            newWindow.contentView = hostingView
            newWindow.center()
            newWindow.isReleasedWhenClosed = false
            self.window = newWindow
        }
        
        guard let window = self.window else { return }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
