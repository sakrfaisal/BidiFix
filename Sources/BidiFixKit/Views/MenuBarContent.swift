import SwiftUI
import AppKit

/// Shared menu-bar menu. The alignment-only app leaves `onWritingAssistant`
/// nil; the writing-assistant app passes a closure, so this shared view never
/// needs to import the AI module.
@MainActor
public struct MenuBarContent: View {
    @ObservedObject private var controller = FloatingPanelController.shared
    private let onWritingAssistant: (() -> Void)?

    public init(onWritingAssistant: (() -> Void)? = nil) {
        self.onWritingAssistant = onWritingAssistant
    }

    public var body: some View {
        // 1. Last Fixed Text Section
        if !controller.lastFixedText.isEmpty {
            Section("Last text") {
                Button(action: {
                    controller.showLastText()
                }) {
                    Label(controller.lastFixedTextPreview, systemImage: "clock.arrow.circlepath")
                }
                .help("Show last fixed text in the floating window")

                Button(action: {
                    controller.copyLastText()
                }) {
                    Label("Copy last fixed text", systemImage: "doc.on.doc")
                }

                Button(role: .destructive, action: {
                    controller.clearLastText()
                }) {
                    Label("Clear last text", systemImage: "trash")
                }
            }

            Divider()
        } else {
            Text("Last text: (none yet)")
                .foregroundColor(.secondary)

            Divider()
        }

        // 2. Undo last in-place replacement (short window only)
        if controller.canUndo {
            Button("Undo last replacement") {
                controller.undoLastReplacement()
            }
            .help("Sends ⌘Z to the source app")

            Divider()
        }

        // 3. Open Window
        Button(String(format: String(localized: "Open %@ Window..."), AppInfo.displayName)) {
            controller.show(with: "")
        }

        if let onWritingAssistant {
            Button("Writing Assistant...") {
                onWritingAssistant()
            }
            .help("Open the writing assistant for the clipboard text (or select text and press ⌃⌥A)")
        }

        Divider()

        // 4. Settings & Permissions
        Button("Settings...") {
            SettingsWindowController.shared.show()
        }
        .keyboardShortcut(",", modifiers: .command)

        Button("Check Accessibility Permission...") {
            AccessibilityManager.shared.openSystemSettings()
        }

        Divider()

        // 5. Quit
        Button(String(format: String(localized: "Quit %@"), AppInfo.displayName)) {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }
}
