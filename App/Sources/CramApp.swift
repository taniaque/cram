import CramCore
import SwiftUI

@main
struct CramApp: App {
    @State private var model = AppModel.live()

    var body: some Scene {
        Window("Cram", id: "main") {
            MainWindowView()
                .environment(model)
                .task { await Snapshots.takeIfRequested() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 760)
        .commands {
            ScreenCommands(model: model)
        }
    }
}
