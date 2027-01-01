import AppKit
import SwiftUI

/// The quick note in a small window above other apps. It takes the keyboard without bringing the
/// rest of Allies to the front, so the app before it has the keyboard again afterwards.
final class QuickLogPanel {
    private let model: AppModel
    private let window: WindowState
    private var panel: NSPanel?

    init(model: AppModel, window: WindowState) {
        self.model = model
        self.window = window
    }

    /// Opens an empty note, or brings the one that is still open to the front.
    func show() {
        let shown = panel ?? make()
        panel = shown
        shown.makeKeyAndOrderFront(nil)
    }

    private func close() {
        panel?.close()
        panel = nil
    }

    private func make() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 460),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.title = "Quick note"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let content = NSHostingView(rootView: QuickLog(close: { [weak self] in self?.close() })
            .environment(model)
            .environment(window))
        content.safeAreaRegions = []
        panel.contentView = content
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
            let area = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(
                x: area.midX - panel.frame.width / 2, y: area.midY - panel.frame.height / 2 + area.height / 12
            ))
        }
        return panel
    }
}
