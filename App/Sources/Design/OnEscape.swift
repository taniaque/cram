import SwiftUI

extension View {
    /// What Escape does in a window, sheet or popover. A shortcut hears the key wherever the
    /// keyboard is, and onExitCommand only in a focused view.
    func onEscape(perform action: @escaping () -> Void) -> some View {
        background {
            Button("Cancel", action: action)
                .keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
        }
    }
}
