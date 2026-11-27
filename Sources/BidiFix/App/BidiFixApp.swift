import SwiftUI
import AppKit

@main
@MainActor
struct BidiFixApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @ObservedObject private var controller = FloatingPanelController.shared

    var body: some Scene {
        MenuBarExtra {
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
            Button("Open BidiFix Window...") {
                controller.show(with: "")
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
            Button("Quit BidiFix") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        } label: {
            Image(nsImage: .menuBarIcon)
        }
        .menuBarExtraStyle(.menu)
    }
}
