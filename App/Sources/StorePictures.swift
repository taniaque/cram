import AppKit
import SwiftUI

/// Draws the App Store pictures itself, finer than any screen shows them, and prints their PNG bytes.
enum StorePictures {
    /// Pixels to a point. Four, because some pages show a part of a window enlarged.
    fileprivate static let scale: CGFloat = 4

    static func make() async {
        let scenes: [(name: String, size: NSSize, view: @MainActor () -> AnyView, title: String, line: String)] = [
            ("today", NSSize(width: 1120, height: 700), { SnapshotContent.mode(.today) },
             "The people to talk to today", "Who, why now, and what you last spoke about"),
            ("note", NSSize(width: 1120, height: 700), { SnapshotContent.mode(.introducing) },
             "Write what happened", "Cram picks up the day and the people you mention"),
            ("person", NSSize(width: 1120, height: 980), { SnapshotContent.mode(.person) },
             "Ready before you meet", "What you spoke about, what you promised, who is in the family"),
            ("rhythm", NSSize(width: 1120, height: 700), { SnapshotContent.mode(.notice, selecting: "Jonas Lindqvist") },
             "Say how often", "The next follow-up plans itself"),
            ("quick", NSSize(width: 520, height: 460), {
                SnapshotContent.sheet(quickPerson: "Mei Tanaka", quickNote: "Call about the spring order. Follow up in 3 weeks") { _ in QuickLog() }
            }, "A note from any app", "Press Control-Command-L, write, and carry on"),
            ("pictures", NSSize(width: 640, height: 560), { SnapshotContent.assistantReview(empty: false) },
             "Assistants find the pictures. You choose.", "Everything an assistant adds can be taken back"),
            ("search", NSSize(width: 1120, height: 700), {
                SnapshotContent.mode(.searchNotes, selecting: "Rafael Costa", searching: "harvest")
            }, "Find it by what you wrote", "Cram looks through names and every note"),
            ("everyone", NSSize(width: 1120, height: 700), { SnapshotContent.mode(.everyone, selecting: "Grace Nakato") },
             "No account. No server.", "Your people are stored on your Mac"),
        ]
        let appearances: [(name: String, appearance: NSAppearance.Name, scheme: ColorScheme)] = [
            ("light", .aqua, .light), ("dark", .darkAqua, .dark),
        ]
        for scene in scenes {
            // Two pages are dark; the rest are only needed light.
            for appearance in appearances where appearance.name == "light" || ["today", "everyone"].contains(scene.name) {
                let base = "\(scene.name)-\(appearance.name)"
                let window = StoreWindow(size: scene.size, view: scene.view(), isSheet: scene.size.width < 900)
                window.appearance = NSAppearance(named: appearance.appearance)
                NSApp.activate()
                window.makeKeyAndOrderFront(nil)
                await Snapshots.pause(1000)
                if let view = window.contentView {
                    cache(view, name: base + "-cache")
                    await layer(view, name: base + "-layer")
                }
                window.close()
                headline(scene.title, kind: "title", base: base, scheme: appearance.scheme)
                headline(scene.line, kind: "line", base: base, scheme: appearance.scheme)
            }
        }
        Snapshots.report("done")
    }

    private static func cache(_ view: NSView, name: String) {
        let size = view.bounds.size
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return }
        rep.size = size
        view.cacheDisplay(in: view.bounds, to: rep)
        send(name, rep)
    }

    private static func layer(_ view: NSView, name: String) async {
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        redraw(layer)
        await Snapshots.pause(200)
        let size = view.bounds.size
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        context.scaleBy(x: scale, y: scale)
        layer.render(in: context)
        guard let image = context.makeImage() else { return }
        send(name, NSBitmapImageRep(cgImage: image))
    }

    private static func redraw(_ layer: CALayer) {
        layer.contentsScale = scale
        layer.setNeedsDisplay()
        layer.displayIfNeeded()
        for sublayer in layer.sublayers ?? [] { redraw(sublayer) }
    }

    private static func headline(_ text: String, kind: String, base: String, scheme: ColorScheme) {
        let title = kind == "title"
        let content = Text(text)
            .font(.system(size: title ? 54 : 23, weight: title ? .bold : .regular))
            .foregroundStyle(title ? Palette.ink : Palette.secondary)
            .lineLimit(1).multilineTextAlignment(.center).fixedSize().padding(4)
            .environment(\.colorScheme, scheme)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        guard let image = renderer.cgImage else { return }
        send("\(kind)-\(base)", NSBitmapImageRep(cgImage: image))
    }

    private static func send(_ name: String, _ rep: NSBitmapImageRep) {
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        Snapshots.report("picture \(name) \(data.base64EncodedString())")
    }
}

private final class StoreWindow: SnapshotWindow {
    override var backingScaleFactor: CGFloat { StorePictures.scale }
}
