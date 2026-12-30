import SwiftUI

extension View {
    /// The window's own background in a popover, its arrow included, instead of the grey of the system.
    func popoverSurface() -> some View {
        background { Rectangle().fill(Palette.background).padding(-60) }
    }
}
