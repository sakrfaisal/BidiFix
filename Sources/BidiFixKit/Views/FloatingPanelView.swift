import SwiftUI
import AppKit
import BidiFixCore

/// Content view for the floating panel observing FloatingPanelController directly.
@MainActor
public struct FloatingPanelView: View {
    @ObservedObject public var controller: FloatingPanelController
    @ObservedObject private var accessibilityManager = AccessibilityManager.shared
    
    public init(controller: FloatingPanelController) {
        self.controller = controller
    }
    
    private var wordCount: Int {
        controller.rawText.split(whereSeparator: \.isWhitespace).count
    }
    
    private var charCount: Int {
        controller.rawText.count
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // Header bar
            headerBar
            
            Divider()
            
            // Main content
            if controller.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                emptyStateView
            } else {
                BidiTextViewRepresentable(
                    text: controller.formattedText,
                    baseDirection: controller.direction,
                    fontSize: controller.fontSize
                )
                .frame(minHeight: 140, maxHeight: 420)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            
            Divider()
            
            // Footer bar
            footerBar
        }
        .frame(minWidth: 460, maxWidth: 620)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.regularMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.primary.opacity(0.15), lineWidth: 1)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    
    // MARK: - Header
    
    private var headerBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "text.alignright")
                    .foregroundColor(.accentColor)
                    .font(.system(size: 14, weight: .semibold))
                
                Text(AppInfo.displayName)
                    .font(.system(size: 13, weight: .semibold))
            }
            
            // Text Statistics (Popup only: Word and Character counts)
            if !controller.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("•")
                    .foregroundColor(.secondary.opacity(0.5))
                
                Text("\(wordCount) words | \(charCount) characters")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            if !controller.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                // Manual RTL/LTR Toggle
                Button(action: {
                    controller.toggleDirection()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.left.arrow.right")
                        Text(controller.direction == .rtl ? "RTL" : "LTR")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Toggle between Right-to-Left and Left-to-Right alignment")
                
                // Strip BiDi controls
                Button(action: {
                    controller.stripBiDiControls()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "eraser")
                        Text("Strip")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Remove invisible BiDi controls from the text")
                
                // Font Size Controls
                HStack(spacing: 3) {
                    Button(action: {
                        controller.decreaseFontSize()
                    }) {
                        Image(systemName: "minus")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Decrease font size")
                    
                    Text("\(Int(controller.fontSize)) pt")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .frame(width: 36)
                    
                    Button(action: {
                        controller.increaseFontSize()
                    }) {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Increase font size")
                }
            }
            
            // Close Button
            Button(action: {
                controller.hide(restoringFocus: true)
            }) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.secondary)
                    .font(.system(size: 16))
            }
            .buttonStyle(.plain)
            .help("Close (Esc)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
    
    // MARK: - Empty State (Distinguishes between missing permission vs genuinely empty selection)
    
    private var emptyStateView: some View {
        VStack(spacing: 12) {
            if !accessibilityManager.isTrusted {
                Image(systemName: "hand.raised.circle.fill")
                    .font(.system(size: 36))
                    .foregroundColor(.orange)
                
                Text("Accessibility Permission Required")
                    .font(.headline)
                
                Text(String(
                    format: String(localized: "%@ cannot capture selected text without Accessibility permission.\n\nTip: If %@ is already in the list, remove it (-) and re-add it (+) so macOS recognizes the updated app."),
                    AppInfo.displayName,
                    AppInfo.displayName
                ))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                
                Button("Open Accessibility Settings") {
                    accessibilityManager.openSystemSettings()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            } else {
                Image(systemName: "text.magnifyingglass")
                    .font(.system(size: 32))
                    .foregroundColor(.secondary)
                
                Text("No text selected")
                    .font(.headline)
                
                Text("Select any mixed Arabic/English text in any application, then press ⌃⌥B.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                
                Button(action: {
                    controller.pasteFromClipboard()
                }) {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.on.clipboard")
                        Text("Paste from Clipboard")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
        }
        .frame(height: 180)
        .frame(maxWidth: .infinity)
        .onAppear {
            accessibilityManager.checkStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            accessibilityManager.checkStatus()
        }
    }
    
    // MARK: - Footer
    
    private var footerBar: some View {
        HStack(spacing: 10) {
            Text("Esc to close")
                .font(.caption)
                .foregroundColor(.secondary)
            
            Spacer()
            
            if !controller.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                // Replace in Place Button
                Button(action: {
                    controller.replaceInPlace()
                }) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.uturn.backward.circle.fill")
                        Text("Replace in Place")
                        Text("⌘↵")
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.2))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
                .disabled(!controller.canReplaceInPlace)
                .help(Text(controller.canReplaceInPlace
                      ? LocalizedStringKey("Replaces the selected text directly in the active app (⌘+Enter)")
                      : LocalizedStringKey("Open this panel from a selection with the shortcut to enable in-place replace")))
                
                // Copy Button
                Button(action: {
                    controller.copyFixedText()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: controller.copiedToast ? "checkmark" : "doc.on.doc")
                        Text(controller.copiedToast ? LocalizedStringKey("Copied!") : LocalizedStringKey("Copy fixed text"))
                    }
                    .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
