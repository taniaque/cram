import CramCore
import SwiftUI

@main
struct CramApp: App {
    var body: some Scene {
        Window("Cram", id: "main") {
            HelloView()
                .task { await Snapshots.takeIfRequested() }
        }
        .defaultSize(width: 1180, height: 760)
    }
}

/// Proves the toolchain end to end. Replaced by the real window in the next milestone.
struct HelloView: View {
    var body: some View {
        VStack(spacing: 14) {
            Text(verbatim: Initials.from("Amina Okello"))
                .font(.system(size: 27, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 76, height: 76)
                .background(Color(red: 0.427, green: 0.290, blue: 0.878), in: .circle)
                .accessibilityHidden(true)
            Text("Hello from Cram")
                .font(.system(size: 32, weight: .bold))
            Text("If you can read this, the Mac build works.")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(minWidth: 960, minHeight: 600)
        .background(Color(nsColor: .textBackgroundColor))
    }
}
