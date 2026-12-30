import SwiftUI

@main
struct CramApp: App {
    var body: some Scene {
        Window("Cram", id: "main") {
            DesignGallery()
                .task { await Snapshots.takeIfRequested() }
        }
        .defaultSize(width: 1180, height: 760)
    }
}
