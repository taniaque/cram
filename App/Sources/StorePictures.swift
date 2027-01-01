import AppKit
import SwiftUI

/// Draws the App Store pictures itself, at twice the screen resolution, and prints their PNG bytes.
enum StorePictures {
    static func make() async {
        let scenes: [(name: String, size: NSSize, view: @MainActor () -> AnyView, title: String, line: String)] = [
            ("today", NSSize(width: 1120, height: 700), { SnapshotContent.mode(.today) },
             "The people to talk to today", "Who, why now, and what you last spoke about"),
            ("note", NSSize(width: 1120, height: 700), { SnapshotContent.mode(.introducing) },
             "Write what happened", "Cram finds the date, the person and the next step"),
            ("person", NSSize(width: 1120, height: 980), { SnapshotContent.mode(.person) },
             "Ready before you meet", "What they care about, what you promised, who they love"),
            ("rhythm", NSSize(width: 1120, height: 700), { SnapshotContent.mode(.person, selecting: "Jonas Lindqvist") },
             "Say how often", "The next follow-up plans itself"),
            ("quick", NSSize(width: 520, height: 400), {
                SnapshotContent.sheet(quickPerson: "Mei Tanaka", quickNote: "Call about the spring order. Follow up in 3 weeks") { _ in QuickLog() }
            }, "A note from any app", "Press Control-Command-L, write, and carry on"),
            ("pictures", NSSize(width: 640, height: 560), { SnapshotContent.assistantReview(empty: false) },
             "Claude finds the pictures. You choose.", "Everything an assistant adds can be taken back"),
            ("everyone", NSSize(width: 1120, height: 700), { SnapshotContent.mode(.everyone, selecting: "Grace Nakato") },
             "No account. No server.", "Your people are stored on your Mac"),
        ]
        let appearances: [(name: String, appearance: NSAppearance.Name, scheme: ColorScheme)] = [
            ("light", .aqua, .light), ("dark", .darkAqua, .dark),
        ]
        for scene in scenes {
            for appearance in appearances {
                let base = "\(scene.name)-\(appearance.name)"
                let window = StoreWindow(size: scene.size, view: scene.view(), isSheet: scene.size.width < 900)
                window.appearance = NSAppearance(named: appearance.appearance)
                NSApp.activate()
                window.makeKeyAndOrderFront(nil)
                await Snapshots.pause(700)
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
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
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
              let context = CGContext(data: nil, width: Int(size.width * 2), height: Int(size.height * 2),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        context.scaleBy(x: 2, y: 2)
        layer.render(in: context)
        guard let rendered = context.makeImage(), let rep = NSBitmapImageRep(cgImage: rendered) else { return }
        send(name, rep)
    }

    private static func redraw(_ layer: CALayer) {
        layer.contentsScale = 2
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
        guard let image = renderer.nsImage else { return }
        send("\(kind)-\(base)", image)
    }

    private static func send(_ name: String, _ image: NSImage) {
        guard let data = image.tiffRepresentation, let rep = NSBitmapImageRep(data: data) else { return }
        send(name, rep)
    }

    private static func send(_ name: String, _ rep: NSBitmapImageRep) {
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        Snapshots.report("picture \(name) \(data.base64EncodedString())")
    }
}

private final class StoreWindow: SnapshotWindow {
    override var backingScaleFactor: CGFloat { 2 }
}
