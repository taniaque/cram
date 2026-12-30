import AppKit

/// Launched with `--snapshots`, the app saves pictures of its window in light and dark mode, then quits.
/// The build uses this to check the design. It has no effect in normal use.
enum Snapshots {
    static func takeIfRequested() async {
        guard CommandLine.arguments.contains("--snapshots") else { return }
        let folder = FileManager.default.temporaryDirectory.appending(path: "snapshots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            try? await Task.sleep(for: .seconds(1))
            guard let view = NSApp.windows.first(where: \.isVisible)?.contentView?.superview,
                  let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)
            else { continue }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?
                .write(to: folder.appending(path: "gallery-\(name).png"))
        }
        print("snapshots: \(folder.path(percentEncoded: false))")
        NSApp.terminate(nil)
    }
}
