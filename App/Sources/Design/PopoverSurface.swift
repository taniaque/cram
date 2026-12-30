import SwiftUI

extension View {
    /// One colour for a popover and its arrow, instead of the grey of the system. In dark mode it is a
    /// step lighter than the window, so the edge shows.
    func popoverSurface() -> some View {
        background { Rectangle().fill(Palette.field).padding(-60) }
    }
}
