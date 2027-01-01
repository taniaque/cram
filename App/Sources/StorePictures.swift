import AppKit
import SwiftUI

/// Shows the scenes for the App Store pages, for the build script to photograph. Its screen is too
/// coarse for the size the App Store wants, so these windows are four times as large, and what they
/// show is drawn four times as fine. `Allies --snapshots --store` shows them.
enum StorePictures {
    static func show() async {
        let main = NSSize(width: 1120, height: 700)
        let scenes: [(name: String, size: NSSize, view: @MainActor () -> AnyView, title: String, line: String)] = [
            ("today", main, { SnapshotContent.mode(.today) },
             "The people to talk to today", "Who, why now, and what you last spoke about"),
            ("note", NSSize(width: 1180, height: 740), { SnapshotContent.mode(.introducing) },
             "Write what happened", "Allies picks up the day and the people you mention"),
            ("person", NSSize(width: 1120, height: 980), { SnapshotContent.mode(.person) },
             "Ready before you meet", "What you spoke about, what you promised, who is in the family"),
            ("rhythm", main, { SnapshotContent.mode(.notice, selecting: "Jonas Lindqvist") },
             "Say how often", "The next follow-up plans itself"),
            ("quick", NSSize(width: 520, height: 460), {
                SnapshotContent.sheet(quickPerson: "Mei Tanaka", quickNote: "Call about the spring order. Follow up in 3 weeks") { _ in QuickLog() }
            }, "A note from any app", "Press Control-Command-L, write, and carry on"),
            ("search", main, { SnapshotContent.mode(.searchNotes, selecting: "Rafael Costa", searching: "harvest") },
             "Find it by what you wrote", "Allies looks through names and every note"),
            ("pictures", NSSize(width: 640, height: 560), { SnapshotContent.assistantReview(empty: false) },
             "Assistants find the pictures. You choose.", "Everything an assistant adds can be taken back"),
            ("everyone", main, { SnapshotContent.mode(.person) },
             "No account. No server.", "Your people are stored on your Mac"),
        ]
        for scene in scenes {
            // Two pages are dark as well; the rest are only needed light.
            for look in ["light", "dark"] where look == "light" || ["today", "everyone"].contains(scene.name) {
                await show(scene.view(), scene.size, as: "\(scene.name)-\(look)")
                await show(AnyView(headline(scene.title, scene.line)), NSSize(width: 1120, height: 110), as: "head-\(scene.name)-\(look)")
            }
        }
        Snapshots.report("done")
    }

    private static func show(_ view: AnyView, _ size: NSSize, as name: String) async {
        let window = StoreWindow(size: size, view: view)
        window.appearance = NSAppearance(named: name.hasSuffix("dark") ? .darkAqua : .aqua)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        await Snapshots.pause(600)
        window.enlarge()
        await Snapshots.pause(500)
        Snapshots.report("window \(window.windowNumber) \(name)")
        // Large pictures take the script longer.
        await Snapshots.pause(2500)
        window.close()
    }

    private static func headline(_ title: String, _ line: String) -> some View {
        VStack(spacing: 8) {
            Text(title).font(.system(size: 54, weight: .bold)).foregroundStyle(Palette.ink)
            Text(line).font(.system(size: 23)).foregroundStyle(Palette.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private final class StoreWindow: SnapshotWindow {
    private static let scale: CGFloat = 4
    override var backingScaleFactor: CGFloat { Self.scale }

    init(size: NSSize, view: AnyView) {
        let large = NSSize(width: size.width * Self.scale, height: size.height * Self.scale)
        super.init(size: large, view: AnyView(EmptyView()), isSheet: true)
        let content = NSHostingView(rootView: view.ignoresSafeArea(.container, edges: .top))
        content.frame = NSRect(origin: .zero, size: size)
        let holder = NSView(frame: NSRect(origin: .zero, size: large))
        holder.wantsLayer = true
        holder.addSubview(content)
        contentView = holder
        setContentSize(large)
        // So that a headline has nothing behind it.
        isOpaque = false
        backgroundColor = .clear
    }

    /// Enlarges the layers rather than the views, so nothing is laid out anew.
    func enlarge() {
        guard let layer = contentView?.layer else { return }
        sharpen(layer)
        // A layer scales its sublayers around its anchor point; this moves their corner back to its own.
        var transform = CATransform3DMakeScale(Self.scale, Self.scale, 1)
        transform.m41 = (Self.scale - 1) * layer.anchorPoint.x * layer.bounds.width
        transform.m42 = (Self.scale - 1) * layer.anchorPoint.y * layer.bounds.height
        layer.sublayerTransform = transform
    }

    /// Has every layer that still has the detail of the screen draw itself again. A photo is left as it is.
    private func sharpen(_ layer: CALayer) {
        let isPhoto = layer.contents.map { CFGetTypeID($0 as CFTypeRef) == CGImage.typeID } ?? false
        if layer.contentsScale != Self.scale, !isPhoto {
            layer.contentsScale = Self.scale
            layer.setNeedsDisplay()
        }
        for sublayer in layer.sublayers ?? [] { sharpen(sublayer) }
    }
}
