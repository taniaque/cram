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

    /// The same for a popover. There Escape in a text field closes the popover before a shortcut
    /// hears it, which would count as a click beside it, so the field needs its own answer.
    func onEscapeInPopover(perform action: @escaping () -> Void) -> some View {
        onExitCommand(perform: action).onEscape(perform: action)
    }
}
