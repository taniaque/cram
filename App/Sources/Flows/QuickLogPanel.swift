import AppKit
import SwiftUI

@MainActor
final class QuickLogPanel {
    private let panel: NSPanel

    init(model: AppModel) {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 460),
            styleMask: [.titled, .utilityWindow, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.title = "Quick note"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .moveToActiveSpace, .fullScreenAuxiliary]
        panel.level = .floating
        panel.contentView = NSHostingView(rootView:
            QuickLog(close: { [weak panel] in panel?.orderOut(nil) })
                .environment(model)
        )
        self.panel = panel
    }

    func show() {
        let point = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main ?? NSScreen.screens.first
        if let screen {
            let frame = screen.visibleFrame
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(
                x: frame.midX - size.width / 2,
                y: frame.midY - size.height / 2 + 60
            ))
        }
        panel.makeKeyAndOrderFront(nil)
    }
}
