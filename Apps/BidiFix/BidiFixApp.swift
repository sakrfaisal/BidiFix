import SwiftUI
import AppKit
import BidiFixKit

/// Alignment-only app shell. All reusable UI lives in `BidiFixKit`; this target
/// contains no writing-assistant code and does not link `BidiFixAI`.
@main
@MainActor
struct BidiFixApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent()
        } label: {
            Image(nsImage: .menuBarIcon)
        }
        .menuBarExtraStyle(.menu)
    }
}
