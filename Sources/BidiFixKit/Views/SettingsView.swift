import SwiftUI
import AppKit
import KeyboardShortcuts
import ServiceManagement

/// Settings view providing configuration for the global shortcuts, auto-fix, font size, and accessibility permissions.
@MainActor
public struct SettingsView: View {
    @ObservedObject private var accessibilityManager = AccessibilityManager.shared
    @AppStorage("bidiFontSize") private var defaultFontSize: Double = 16.0
    @AppStorage("autoFixClipboardEnabled") private var autoFixClipboardEnabled: Bool = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchAtLoginError: String?

    /// The writing-assistant app installs these closures at launch. The
    /// alignment-only app leaves them nil, so `BidiFixKit` stays free of any
    /// dependency on `BidiFixAI`.
    public static var assistantShortcutRow: (() -> AnyView)?
    public static var assistantSettingsSection: (() -> AnyView)?
    public static var assistantDiagnosticsSummary: (() -> String)?

    /// The writing assistant adds a full Gemini section, so the window is taller
    /// when that section is injected.
    static var preferredHeight: CGFloat {
        assistantSettingsSection == nil ? 500 : 620
    }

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

                if let assistantShortcutRow = Self.assistantShortcutRow {
                    Divider()
                        .padding(.vertical, 2)

                    assistantShortcutRow()
                }
            } header: {
                Text("Keyboard Shortcuts")
            }

            if let assistantSettingsSection = Self.assistantSettingsSection {
                assistantSettingsSection()
            }
            
            Section {
                Toggle("Auto-fix copied mixed Arabic text", isOn: $autoFixClipboardEnabled)
                Text("Automatically formats mixed Arabic/English text in your clipboard whenever you copy it. Terminals and IDEs are excluded.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text("Clipboard")
            }
            
            Section {
                Toggle("Launch at Login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { newValue in
                        do {
                            if newValue {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                            launchAtLoginError = nil
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                            launchAtLoginError = error.localizedDescription
                        }
                    }
                ))
                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            } header: {
                Text("Startup")
            }
            
            Section {
                HStack {
                    Text("Default Font Size:")
                    Spacer()
                    Slider(value: $defaultFontSize, in: 12...36, step: 1) {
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
                HStack {
                    Text("Diagnostics:")
                    Spacer()
                    Button("Copy Diagnostics") {
                        copyDiagnostics()
                    }
                }
                Text("Copies version, macOS, permission and settings. Selected text is never included.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text("Troubleshooting")
            }
            
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(AppInfo.displayName) v\(AppInfo.version)")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Fix unreadable mixed Arabic/English text instantly.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(AppInfo.variantDescription)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            } header: {
                Text("About")
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: Self.preferredHeight)
        .onAppear {
            accessibilityManager.checkStatus()
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Refresh after the user returns from System Settings.
            accessibilityManager.checkStatus()
        }
    }

    private func copyDiagnostics() {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        let permission = accessibilityManager.isTrusted ? "granted" : "denied"
        let autoFix = autoFixClipboardEnabled ? "on" : "off"

        var report = """
        \(AppInfo.displayName) \(version) (\(build))
        Variant: \(AppInfo.variantDescription)
        macOS: \(os)
        App: \(Bundle.main.bundlePath)
        Accessibility: \(permission)
        Auto-fix clipboard: \(autoFix)
        Font size: \(Int(defaultFontSize)) pt
        """

        if let assistantDiagnosticsSummary = Self.assistantDiagnosticsSummary {
            report += "\n" + assistantDiagnosticsSummary()
        }

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(report, forType: .string)
    }
}
