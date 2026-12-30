import AppKit
import CramCore
import SwiftUI

/// Each snapshot gets an off-screen window, so the build screen is never a constraint.
enum Snapshots {
    static func takeIfRequested() async {
        guard CommandLine.arguments.contains("--snapshots") else { return }
        let folder = FileManager.default.temporaryDirectory.appending(path: "snapshots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        report("snapshots: \(folder.path(percentEncoded: false))")
        let large = NSSize(width: 1180, height: 760)
        let cases: [(String, NSSize, @MainActor () -> AnyView)] = [
            ("today", large, { SnapshotContent.mode(.today) }),
            ("person-late", large, { SnapshotContent.mode(.person) }),
            ("composing", large, { SnapshotContent.mode(.composing) }),
            ("everyone", large, { SnapshotContent.mode(.everyone) }),
            ("search", large, { SnapshotContent.mode(.search) }),
            ("empty", large, { SnapshotContent.mode(.empty) }),
            ("caught-up", large, { SnapshotContent.mode(.caughtUp) }),
            ("long-list", large, { SnapshotContent.mode(.longList) }),
            ("notice", large, { SnapshotContent.mode(.notice) }),
            ("narrow", NSSize(width: 960, height: 600), { SnapshotContent.mode(.person) }),
            ("import", NSSize(width: 640, height: 560), { SnapshotContent.sheet { _ in ImportFlow.sample() } }),
            ("person-editor", NSSize(width: 480, height: 700), { SnapshotContent.sheet { PersonEditor(person: $0) } }),
            ("group-editor", NSSize(width: 360, height: 320), { SnapshotContent.sheet { _ in GroupEditor(group: nil) } }),
            ("quick-log", NSSize(width: 520, height: 460), { SnapshotContent.sheet { _ in QuickLog() } }),
            ("settings", NSSize(width: 460, height: 460), { SnapshotContent.sheet { _ in SettingsView() } }),
            ("gallery", large, { AnyView(DesignGallery()) }),
        ]
        for (name, size, makeView) in cases {
            report(name)
            for (appearanceName, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                let window = SnapshotWindow(size: size, view: makeView())
                window.appearance = NSAppearance(named: appearance)
                window.orderFront(nil)
                await settle()
                guard let content = window.contentView else {
                    window.close()
                    continue
                }
                content.layoutSubtreeIfNeeded()
                let bitmap = NSBitmapImageRep(
                    bitmapDataPlanes: nil,
                    pixelsWide: Int(ceil(content.bounds.width * 2)),
                    pixelsHigh: Int(ceil(content.bounds.height * 2)),
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
                )
                if let bitmap {
                    bitmap.size = content.bounds.size
                    content.cacheDisplay(in: content.bounds, to: bitmap)
                    try? bitmap.representation(using: .png, properties: [:])?
                        .write(to: folder.appending(path: "\(name)-\(appearanceName).png"))
                }
                window.close()
            }
        }
        report("done")
        // Not `terminate`: called from a task, it would wait for a save that cannot start before it returns.
        exit(0)
    }

    /// Written at once, so the log shows how far a run came even when it had to be stopped.
    private static func report(_ line: String) {
        FileHandle.standardOutput.write(Data("\(line)\n".utf8))
    }

    private static func settle() async {
        for _ in 0..<12 {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}

private enum SnapshotMode { case today, person, composing, everyone, search, empty, caughtUp, longList, notice }

private enum SnapshotContent {
    @MainActor
    static func sheet(_ content: (Person?) -> some View) -> AnyView {
        let model = AppModel.sample()
        let person = model.library.people.first { $0.name == "Amina Okello" }
        return AnyView(content(person).environment(model))
    }

    /// Something the owner does once the window is on screen.
    private static func after(_ action: @escaping @MainActor () -> Void) {
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            action()
        }
    }

    @MainActor
    static func mode(_ mode: SnapshotMode) -> AnyView {
        let state = WindowState(keepsDrafts: false)
        let model = AppModel.sample()
        model.selection = model.library.people.first(where: { $0.name == "Amina Okello" })?.id
        switch mode {
        case .today, .person, .composing:
            model.filter = .today
        case .everyone:
            model.filter = .everyone
        case .search:
            model.search = "ba"
        case .empty:
            let empty = AppModel(library: Library(), saver: nil, today: { SampleData.day })
            return AnyView(MainWindowView().environment(empty).environment(state))
        case .longList, .notice:
            break
        case .caughtUp:
            var library = SampleData.library
            let fixed = Date(timeIntervalSince1970: 1_800_000_000)
            for person in library.people {
                library.setFollowUp(SampleData.day.adding(days: 30), for: person.id, now: fixed)
            }
            let caughtUp = AppModel(library: library, saver: nil, today: { SampleData.day })
            return AnyView(MainWindowView().environment(caughtUp).environment(state))
        }
        if mode == .longList {
            let people = (1...500).map { Person(name: "Person \(String(format: "%03d", $0)) Example", organisation: "Example Ltd") }
            let long = AppModel(library: Library(people: people, groups: []), saver: nil, today: { SampleData.day })
            long.filter = .everyone
            after { long.selection = people[399].id }
            return AnyView(MainWindowView().environment(long).environment(state))
        }
        if mode == .notice, let id = model.selection {
            after { model.gotInTouch(id) }
        }
        if mode == .composing, let id = model.selection {
            state.noteDrafts[id] = "Coffee, wants the term sheet. Follow up in 2 weeks"
        }
        return AnyView(MainWindowView().environment(model).environment(state))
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
