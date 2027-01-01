import AlliesCore
import SwiftUI

struct PersonPageView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    let person: Person?
    @FocusState.Binding var focus: WindowFocus?
    /// The way back to Today, when the page was opened there.
    var onBack: (() -> Void)?
    @State private var scroller = PageScroller()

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
        }
        .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
        .focusSection()
    }

    private func page(_ person: Person, width: CGFloat) -> some View {
        @Bindable var window = window
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    if let onBack {
                        Button(action: onBack) {
                            HStack(spacing: 5) {
                                Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold))
                                Text("Today").font(.bodyText)
                            }
                            .foregroundStyle(Palette.action)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut("[", modifiers: .command)
                        .accessibilityLabel("Back to Today")
                    }
                    PersonHeader(person: person)
                    // A calendar left open must never change the next person.
                    FollowUpLine(person: person).id(person.id)
                    NoteBox(person: person, focus: $window.noteFocused, onLeave: { window.focusRequest = onBack == nil ? .list : .person })
                    Brief(person: person)
                    HistoryList(person: person)
                }
                .padding(.top, 36)
                .padding(.horizontal, max(28, min(56, (width - Metrics.readingWidth) / 2)))
                .padding(.bottom, 48)
                // With the space above the name, so that another person starts at the very top.
                .id(Self.top)
                .frame(maxWidth: Metrics.readingWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
                .background(ScrollerContent(scroller: scroller))
            }
            .focusable()
            .focusEffectDisabled()
            .focused($focus, equals: .person)
            .onKeyPress(keys: PageScroller.keys) { scroller.scroll($0.key) }
            .onChange(of: person.id) { _, _ in proxy.scrollTo(Self.top, anchor: .top) }
        }
    }

    private static let top = "top"
}
