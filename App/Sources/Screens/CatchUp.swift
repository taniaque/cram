import CramCore
import SwiftUI

/// The question behind "Spread out": give all the late people a new day over the next two weeks.
struct CatchUpView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window

    private var lateCount: Int {
        model.list.sections(.today).first { $0.id == .late }?.people.count ?? 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Give \(lateCount == 1 ? "1 late person" : "\(lateCount) late people") a new day?")
                .font(.bodyStrong)
                .foregroundStyle(Palette.ink)
            Text("They are spread over the next two weeks, the longest waiting first. Everyone else stays as they are.")
                .font(.bodyText)
                .foregroundStyle(Palette.secondary)
            HStack {
                Spacer()
                Button("Spread them out") {
                    model.spreadLatePeople()
                    window.catchUpOpen = false
                }
                .buttonStyle(ActionButtonStyle(height: 32))
                .keyboardShortcut(.return)
            }
        }
        .frame(width: 260)
        .padding(20)
        .popoverSurface()
    }
}
