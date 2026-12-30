import AppKit
import CramCore
import SwiftUI

/// Each snapshot gets an off-screen window, so the 1024-point build screen is never a constraint.
enum Snapshots {
    static func takeIfRequested() async {
        guard CommandLine.arguments.contains("--snapshots") else { return }
        let folder = FileManager.default.temporaryDirectory.appending(path: "snapshots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let cases: [(String, NSSize, @MainActor () -> AnyView)] = [
            ("today", NSSize(width: 1180, height: 760), { SnapshotContent.mode(.today) }),
            ("person-late", NSSize(width: 1180, height: 760), { SnapshotContent.mode(.person) }),
            ("composing", NSSize(width: 1180, height: 760), { SnapshotContent.mode(.composing) }),
            ("everyone", NSSize(width: 1180, height: 760), { SnapshotContent.mode(.everyone) }),
            ("search", NSSize(width: 1180, height: 760), { SnapshotContent.mode(.search) }),
            ("empty", NSSize(width: 1180, height: 760), { SnapshotContent.mode(.empty) }),
            ("caught-up", NSSize(width: 1180, height: 760), { SnapshotContent.mode(.caughtUp) }),
            ("narrow", NSSize(width: 960, height: 600), { SnapshotContent.mode(.person) }),
            ("gallery", NSSize(width: 1180, height: 760), { AnyView(DesignGallery()) }),
        ]
        for (name, _) in cases {
            for (appearanceName, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                guard let view = cases.first(where: { $0.0 == name })?.2() else { continue }
                let window = SnapshotWindow(size: cases.first(where: { $0.0 == name })?.1 ?? .zero, view: view)
                window.appearance = NSAppearance(named: appearance)
                window.orderFront(nil)
                await settle()
                guard let content = window.contentView else { window.close(); continue }
                content.layoutSubtreeIfNeeded()
                let pixels = Int(ceil(content.bounds.width * 2))
                guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels,
                    pixelsHigh: Int(ceil(content.bounds.height * 2)), bitsPerSample: 8,
                    samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
                    window.close(); continue
                }
                bitmap.size = content.bounds.size
                content.cacheDisplay(in: content.bounds, to: bitmap)
                try? bitmap.representation(using: .png, properties: [:])?
                    .write(to: folder.appending(path: "\(name)-\(appearanceName).png"))
                window.close()
                await Task.yield()
            }
        }
        print("snapshots: \(folder.path(percentEncoded: false))")
        NSApp.terminate(nil)
    }

    private static func settle() async {
        for _ in 0..<8 {
            await Task.yield()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
    }
}

private enum SnapshotMode { case today, person, composing, everyone, search, empty, caughtUp }

private enum SnapshotContent {
    @MainActor
    static func mode(_ mode: SnapshotMode) -> AnyView {
        let model = AppModel.sample()
        model.selection = model.library.people.first(where: { $0.name == "Amina Okello" })?.id
        switch mode {
        case .today: break
        case .person, .composing, .caughtUp: model.filter = .everyone
        case .everyone: model.filter = .everyone
        case .search: model.search = "ba"
        case .empty:
            let empty = AppModel(library: Library(), saver: nil, today: { SampleData.day })
            return AnyView(MainWindowView().environment(empty))
        }
        if mode == .caughtUp {
            for person in model.library.people {
                model.setFollowUp(model.today.adding(days: 30), for: person.id)
            }
            model.filter = .today
            model.selection = nil
        }
        let text = mode == .composing ? "Coffee, wants the term sheet. Follow up in 2 weeks" : ""
        return AnyView(MainWindowView(initialText: text).environment(model))
    }
}

private final class SnapshotWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    init(size: NSSize, view: AnyView) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.titled, .resizable, .miniaturizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        contentView = NSHostingView(rootView: view)
        setContentSize(size)
    }
}
