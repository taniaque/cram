import CramCore
import SwiftUI

struct PersonPageView: View {
    @Environment(AppModel.self) private var model
    let person: Person?
    @FocusState.Binding var focus: WindowFocus?

    var body: some View {
        GeometryReader { geometry in
            Group {
                if let person {
                    page(person, width: geometry.size.width)
                } else if model.library.people.isEmpty {
                    Spacer().frame(maxWidth: .infinity, maxHeight: .infinity)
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

    private func page(_ person: Person, width: CGFloat) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    PersonHeader(person: person).id(Self.top)
                    // A calendar left open must never change the next person.
                    FollowUpLine(person: person).id(person.id)
                    NoteBox(person: person, focus: noteFocus, onSave: {})
                    Brief(person: person)
                    HistoryList(person: person)
                }
                .padding(.top, 36)
                .padding(.horizontal, max(28, min(56, (width - Metrics.readingWidth) / 2)))
                .padding(.bottom, 48)
                .frame(maxWidth: Metrics.readingWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: person.id) { _, _ in proxy.scrollTo(Self.top, anchor: .top) }
        }
    }

    private static let top = "top"

    private var noteFocus: Binding<Bool> {
        Binding(get: { focus == .note }, set: { if $0 { focus = .note } else if focus == .note { focus = .list } })
    }
}
