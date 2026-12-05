import KeyboardShortcuts
import SwiftUI

extension KeyboardShortcuts.Name {
    static let toggleSneakPeek = Self("toggleSneakPeek", default: .init(.h, modifiers: [.command, .shift]))
    static let toggleNotchOpen = Self("toggleNotchOpen", default: .init(.i, modifiers: [.command, .shift]))
    // ⌃⌥Space switches input sources on many Macs, so capture takes T, for task.
    static let quickCapture = Self("quickCapture", default: .init(.t, modifiers: [.control, .option]))
}
