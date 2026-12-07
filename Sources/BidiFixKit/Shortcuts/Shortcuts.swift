import Foundation
@preconcurrency import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    /// Global shortcut to open floating preview with fixed text (default: ⌃⌥B)
    public static let fixBidi = Self("fixBidi", default: .init(.b, modifiers: [.control, .option]))
    
    /// Global shortcut to fix and replace text directly in-place (default: ⌃⌥⇧B)
    public static let fixBidiInPlace = Self("fixBidiInPlace", default: .init(.b, modifiers: [.control, .option, .shift]))
}
