import AlliesCore
import SwiftUI

/// The question behind "Spread out": give everyone whose day has passed a new day over the next two weeks.
struct CatchUpView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window

    private var passedCount: Int {
        model.day.waiting.filter(\.passed).count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(passedCount == 1 ? "Give 1 person a new day?" : "Give \(passedCount) people a new day?")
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
