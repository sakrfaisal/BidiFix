import SwiftUI
import KeyboardShortcuts

/// Settings view providing configuration for the global shortcuts, auto-fix, font size, and accessibility permissions.
public struct SettingsView: View {
    @ObservedObject private var accessibilityManager = AccessibilityManager.shared
    @AppStorage("bidiFontSize") private var defaultFontSize: Double = 16.0
    @AppStorage("autoFixClipboardEnabled") private var autoFixClipboardEnabled: Bool = false
    
    public init() {}
    
    public var body: some View {
        Form {
            Section {
                HStack {
                    Text("Floating Preview:")
                    Spacer()
                    KeyboardShortcuts.Recorder(for: .fixBidi)
                }
                Text("Default: ⌃⌥B. Shows the floating alignment window near cursor.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Divider()
                    .padding(.vertical, 2)
                
                HStack {
                    Text("Direct In-Place Fix:")
                    Spacer()
                    KeyboardShortcuts.Recorder(for: .fixBidiInPlace)
                }
                Text("Default: ⌃⌥⇧B. Fixes and replaces text directly in the active app without opening the window.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text("Keyboard Shortcuts")
            }
            
            Section {
                Toggle("Auto-fix copied mixed Arabic text", isOn: $autoFixClipboardEnabled)
                Text("Automatically formats mixed Arabic/English text in your clipboard whenever you copy it.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text("Clipboard")
            }
            
            Section {
                HStack {
                    Text("Default Font Size:")
                    Spacer()
                    Slider(value: $defaultFontSize, in: 12...32, step: 1) {
                        Text("Font Size")
                    }
                    .frame(width: 140)
                    Text("\(Int(defaultFontSize)) pt")
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 40, alignment: .trailing)
                }
            } header: {
                Text("Appearance")
            }
            
            Section {
                HStack {
                    Text("Accessibility Permission:")
                    Spacer()
                    if accessibilityManager.isTrusted {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text("Granted")
                                .foregroundColor(.secondary)
                        }
                    } else {
                        Button("Open Settings") {
                            accessibilityManager.openSystemSettings()
                        }
                    }
                }
                
                Text("Accessibility permission is required to read and replace selected text across other apps.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text("Permissions")
            }
            
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("BidiFix v0.1.0")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Fix unreadable mixed Arabic/English text instantly.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            } header: {
                Text("About")
            }
        }
        .formStyle(.grouped)
        .frame(width: 470, height: 440)
        .onAppear {
            accessibilityManager.checkStatus()
        }
    }
}
