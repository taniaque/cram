import SwiftUI

/// The top of every sheet: Cancel on the left, the title in the middle of the sheet, Save on the right.
struct SheetHeader: View {
    let title: String
    let canSave: Bool
    let cancel: () -> Void
    let save: () -> Void

    var body: some View {
        ZStack {
            Text(title).font(.composerTitle).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button("Cancel", action: cancel)
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.plain)
                    .font(.bodyText)
                    .foregroundStyle(Palette.ink)
                Spacer()
                Button("Save", action: save)
                    .buttonStyle(ActionButtonStyle(height: 32))
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!canSave)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        Divider()
    }
}
