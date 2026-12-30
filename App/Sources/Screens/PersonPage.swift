import CramCore
import SwiftUI

struct PersonPageView: View {
    let person: Person?
    @FocusState.Binding var focus: WindowFocus?

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                if let person {
                    VStack(alignment: .leading, spacing: 30) {
                        PersonHeader(person: person)
                        FollowUpLine(person: person)
                        NoteBox(person: person, focus: noteFocus, onSave: {})
                        Brief(person: person)
                        HistoryList(person: person)
                    }
                    .padding(.top, 36)
                    .padding(.horizontal, max(28, min(56, (geometry.size.width - Metrics.readingWidth) / 2)))
                    .padding(.bottom, 48)
                    .frame(maxWidth: Metrics.readingWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                } else {
                    EmptyStateView(symbol: "person", title: "Choose someone",
                                   message: "Their notes and follow-ups will appear here.")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(Palette.background)
            .focusable()
            .focusEffectDisabled()
            .focused($focus, equals: .person)
        }
        .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
        .focusSection()
    }

    private var noteFocus: Binding<Bool> {
        Binding(get: { focus == .note }, set: { if $0 { focus = .note } else if focus == .note { focus = .list } })
    }
}
