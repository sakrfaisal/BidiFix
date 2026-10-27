import SwiftUI

@main
struct BidiFixApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @ObservedObject private var controller = FloatingPanelController.shared
    
    var body: some Scene {
        MenuBarExtra {
            // 1. Last Fixed Text Section (خيار آخر نص)
            if !controller.lastFixedText.isEmpty {
                Section("آخر نص") {
                    Button(action: {
                        controller.showLastText()
                    }) {
                        Label(controller.lastFixedTextPreview, systemImage: "clock.arrow.circlepath")
                    }
                    .help("عرض آخر نص مصحح في النافذة العائمة")
                    
                    Button(action: {
                        controller.copyLastText()
                    }) {
                        Label("نسخ آخر نص مصحح", systemImage: "doc.on.doc")
                    }
                }
                
                Divider()
            } else {
                Text("آخر نص: (لا يوجد نص حديث)")
                    .foregroundColor(.secondary)
                
                Divider()
            }
            
            // 2. Open Window
            Button("فتح نافذة BidiFix...") {
                controller.show(with: "")
            }
            .keyboardShortcut("b", modifiers: [.control, .option])
            
            Divider()
            
            // 3. Settings & Permissions
            Button("الإعدادات (Settings)...") {
                SettingsWindowController.shared.show()
            }
            .keyboardShortcut(",", modifiers: .command)
            
            Button("التحقق من إذن الوصول (Accessibility)...") {
                AccessibilityManager.shared.openSystemSettings()
            }
            
            Divider()
            
            // 4. Quit
            Button("إنهاء BidiFix (Quit)") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        } label: {
            Image(nsImage: .menuBarIcon)
        }
        .menuBarExtraStyle(.menu)
    }
}
