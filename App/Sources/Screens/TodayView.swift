import Accessibility
import CramCore
import SwiftUI

/// The day on one page: who to talk to, whose birthday comes, who deserves a hello and who you
/// were in touch with. The note for a person unfolds in their line, so nothing opens elsewhere.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState.Binding var focus: WindowFocus?
    @State private var allWaiting = false
    @State private var allBirthdays = false
    /// Where the current group of Worth a hello cards begins.
    @State private var skippedHellos = 0
    /// The line a page was opened from, so that the screen comes back there.
    @State private var lastLine: String?

    private var day: DayPlan { model.day }

    var body: some View {
        if let person = model.todayPage {
            PersonPageView(person: person, focus: $focus, onBack: { model.pageInToday = nil })
        } else {
            screen
        }
    }

    private var screen: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    title
                    if model.list.count(.everyone) == 0 {
                        LibraryWelcome().frame(maxWidth: .infinity).padding(.top, 90)
                    } else {
                        sentence
                        WeekStrip(openPage: { openPage($0) })
                        talkTo
                        hello
                        birthdays
                        inTouchToday
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.3).delay(0.25),
                           value: [day.waiting.map(\.id), day.inTouch.map(\.id)])
                .frame(maxWidth: Metrics.dayWidth)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 28)
                .padding(.top, 54)
                .padding(.bottom, 60)
            }
            .focusable()
            .focusEffectDisabled()
            .focused($focus, equals: .list)
            .onMoveCommand { direction in
                if direction == .up { move(by: -1) }
                if direction == .down { move(by: 1) }
            }
            .onKeyPress(keys: [.return, .rightArrow], phases: .down, action: openSelection)
            .onKeyPress(.leftArrow) {
                guard hasKeyboard else { return .ignored }
                focus = .sidebar
                return .handled
            }
            .onKeyPress(.escape) {
                guard hasKeyboard, model.openInToday != nil else { return .ignored }
                fold()
                return .handled
            }
            .onChange(of: model.selection) { _, id in
                if let id { proxy.scrollTo(waitingLine(id), anchor: nil) }
            }
            .onChange(of: model.openInToday) { _, id in
                // The open line can leave while the cursor stands in its note.
                guard id == nil, window.noteFocused else { return }
                window.noteFocused = false
                window.focusRequest = .list
            }
            .onAppear {
                if let lastLine { proxy.scrollTo(lastLine, anchor: .center) }
                lastLine = nil
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background)
        .focusSection()
        .typeToSearch(focus: $focus)
    }

    // MARK: What the keyboard and the lines do

    private var hasKeyboard: Bool { focus == .list && !Keyboard.isWriting }

    private func move(by step: Int) {
        let ids = shownWaiting.map(\.id)
        guard hasKeyboard, !ids.isEmpty else { return }
        let before = model.selection
        if let current = model.selection.flatMap({ ids.firstIndex(of: $0) }) {
            model.selection = ids[max(0, min(ids.count - 1, current + step))]
        } else if let place = model.placeInToday {
            model.selection = ids[max(0, min(ids.count - 1, step > 0 ? place : place - 1))]
        } else {
            model.selection = step > 0 ? ids.first : ids.last
        }
        if let after = model.selection, let waiting = day.waiting.first(where: { $0.id == after }) {
            announceListSelection(WaitingLine.label(for: waiting), from: before, to: after)
        }
    }

    private func openSelection(_ press: KeyPress) -> KeyPress.Result {
        guard hasKeyboard, let id = model.selection else { return .ignored }
        if press.modifiers.contains(.command) { openPage(id, from: waitingLine(id)) } else { unfold(id) }
        return .handled
    }

    private func unfold(_ id: Person.ID) {
        withAnimation(folding) { model.openInToday = id }
        window.noteFocused = true
    }

    private func fold() {
        window.noteFocused = false
        withAnimation(folding) { model.openInToday = nil }
    }

    private var folding: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.25) }

    private func openPage(_ id: Person.ID, from line: String? = nil) {
        window.noteFocused = false
        lastLine = line
        model.pageInToday = id
    }

    // MARK: The parts

    private var title: some View {
        HStack(spacing: 14) {
            DaySun(inTouch: day.inTouch.count)
            Text(DueText.dateWithWeekday(model.today, today: model.today))
                .font(.pageTitle).foregroundStyle(Palette.ink).lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("list-title")
            Spacer(minLength: 0)
            Button { window.focusRequest = .search } label: {
                Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Palette.secondary)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Find someone")
            .help("Find someone")
        }
        .frame(height: 34)
    }

    /// A greeting and the day in one sentence, with the same look whatever the day brings.
    private var sentence: some View {
        TimelineView(.everyMinute) { context in
            Text("\(greeting(at: context.date)) \(day.summary)")
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 12).padding(.bottom, 26)
    }

    private func greeting(at time: Date) -> String {
        switch Calendar.current.component(.hour, from: time) {
        case ..<12: "Good morning."
        case ..<18: "Good afternoon."
        default: "Good evening."
        }
    }

    /// The first seven, or all when asked for or when a reminder unfolds a line further down.
    private var shownWaiting: [DayPlan.Waiting] {
        let first = Array(day.waiting.prefix(7))
        guard !allWaiting, model.openInToday == nil || first.contains(where: { $0.id == model.openInToday })
        else { return day.waiting }
        return first
    }

    /// The same person can stand in several parts, so a line is named after its part too.
    private func waitingLine(_ id: Person.ID) -> String { "waiting \(id)" }

    @ViewBuilder private var talkTo: some View {
        if !day.waiting.isEmpty {
            part("Talk to", trailing: { SpreadOutButton() }) {
                ForEach(shownWaiting) { waiting in
                    WaitingLine(waiting: waiting, last: waiting.id == shownWaiting.last?.id,
                                toggle: { model.openInToday == waiting.id ? close() : unfold(waiting.id) },
                                openPage: { openPage(waiting.id, from: waitingLine(waiting.id)) },
                                onLeaveNote: { window.focusRequest = .list })
                        .id(waitingLine(waiting.id))
                }
                showAll(day.waiting.count, over: 7, $allWaiting, focusList: true)
            }
        }
    }

    /// A click that folds a line leaves nobody selected; the keyboard keeps its place.
    private func close() {
        fold()
        model.selection = nil
    }

    @ViewBuilder private var birthdays: some View {
        if !day.birthdays.isEmpty {
            part("Birthdays") {
                ForEach(allBirthdays ? day.birthdays : Array(day.birthdays.prefix(5))) { coming in
                    line(coming.person, id: "birthday \(coming.id)") {
                        PersonCircle(person: coming.person, size: 34).padding(.trailing, 5)
                        (Text(coming.text).foregroundStyle(Palette.ink)
                            + Text("  \(coming.detail)").foregroundStyle(Palette.secondary))
                            .multilineTextAlignment(.leading).lineLimit(2)
                        Spacer(minLength: 8)
                        Text(coming.when).foregroundStyle(Palette.secondary).lineLimit(1).layoutPriority(1)
                    }
                }
                showAll(day.birthdays.count, over: 5, $allBirthdays)
            }
        }
    }

    @ViewBuilder private var hello: some View {
        if !day.hellos.isEmpty {
            // Fewer people than were skipped, for example after a change elsewhere, begins again.
            let start = skippedHellos < day.hellos.count ? skippedHellos : 0
            let shown = day.hellos.dropFirst(start).prefix(3)
            part("Worth a hello", trailing: {
                if day.hellos.count > 3 {
                    Button("Others") {
                        skippedHellos = start + 3
                        let names = day.hellos.dropFirst(start + 3).prefix(3).map { $0.person.name }
                        if !names.isEmpty {
                            AccessibilityNotification.Announcement(names.joined(separator: ", ")).post()
                        }
                    }
                        .buttonStyle(.plain).font(.small).foregroundStyle(Palette.action)
                        .accessibilityLabel("Show others worth a hello")
                }
            }) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 30, alignment: .topLeading)],
                          spacing: 30) {
                    ForEach(shown) { hello in
                        PersonCardButton(person: hello.person, openProfile: { openPage(hello.person.id, from: "hello") }) {
                            VStack(alignment: .leading, spacing: 3) {
                                PersonCircle(person: hello.person, size: 56).padding(.bottom, 7)
                                Text(hello.person.name).font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Palette.ink)
                                Text(hello.when).font(.small).foregroundStyle(Palette.secondary)
                                if !hello.text.isEmpty {
                                    Text(hello.isNew ? hello.text : "“\(hello.text)”").font(.bodyText).foregroundStyle(Palette.ink)
                                        .multilineTextAlignment(.leading).lineLimit(4)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .contentShape(Rectangle())
                        }
                        .modifier(HoverSurface(outside: 10))
                    }
                }
                .padding(.top, 10)
                .id("hello")
            }
        }
    }

    @ViewBuilder private var inTouchToday: some View {
        if !day.inTouch.isEmpty {
            part("In touch today") {
                ForEach(day.inTouch) { touched in
                    line(touched.person, id: "in touch \(touched.person.id)") {
                        PersonCircle(person: touched.person, size: 34).padding(.trailing, 5)
                        Text(touched.person.name).foregroundStyle(Palette.ink).lineLimit(1).layoutPriority(1)
                        if !touched.text.isEmpty {
                            Text(touched.text).foregroundStyle(Palette.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        if let next = touched.next {
                            Text(next).foregroundStyle(Palette.secondary).lineLimit(1).layoutPriority(1)
                        }
                    }
                    .transition(reduceMotion ? .opacity
                        : .opacity.combined(with: .scale(scale: 0.96, anchor: .leading)))
                }
            }
        }
    }

    // MARK: What the parts share

    private func part<Trailing: View, Content: View>(
        _ title: String, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.sectionTitle).foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                trailing()
            }
            .padding(.bottom, 4)
            content()
        }
        .padding(.top, 36)
    }

    private func part<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        part(title, trailing: { EmptyView() }, content: content)
    }

    /// One line that shows a person's card when clicked.
    private func line<Content: View>(
        _ person: Person, id: String, @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        PersonCardButton(person: person, openProfile: { openPage(person.id, from: id) }) {
            HStack(spacing: 9) { content() }
                .font(.bodyText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
                .modifier(HoverSurface())
        }
        .id(id)
    }

    @ViewBuilder private func showAll(
        _ count: Int, over limit: Int, _ all: Binding<Bool>, focusList: Bool = false
    ) -> some View {
        if count > limit, !all.wrappedValue {
            Button("Show all \(count)") {
                all.wrappedValue = true
                if focusList { window.focusRequest = .list }
            }
                .buttonStyle(.plain).font(.small).foregroundStyle(Palette.action)
                .padding(.top, 10)
        }
    }
}

/// The quiet way to give late people a new day. It appears with five or more, and stays while its
/// popover is open even when fewer are late, so the popover has something to point at.
private struct SpreadOutButton: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window

    var body: some View {
        @Bindable var window = window
        if model.day.waiting.filter({ $0.late != nil }).count >= 5 || window.catchUpOpen {
            Button("Spread out") { window.catchUpOpen = true }
                .buttonStyle(.plain).font(.small).foregroundStyle(Palette.action)
                .accessibilityLabel("Spread out late people")
                .popover(isPresented: $window.catchUpOpen, arrowEdge: .bottom) { CatchUpView() }
        }
    }
}

/// The name in bold and the organisation after it.
private struct PersonName: View {
    let person: Person

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(person.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.ink)
                .layoutPriority(1)
            Text(person.organisation).font(.bodyText).foregroundStyle(Palette.secondary)
        }
        .lineLimit(1)
    }
}

/// One person to talk to. A click unfolds the follow-up and the note below their line.
private struct WaitingLine: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    let waiting: DayPlan.Waiting
    let last: Bool
    let toggle: () -> Void
    let openPage: () -> Void
    let onLeaveNote: () -> Void

    private var person: Person { waiting.person }
    private var open: Bool { model.openInToday == person.id }
    private var selected: Bool { model.selection == person.id }

    var body: some View {
        @Bindable var window = window
        VStack(alignment: .leading, spacing: 0) {
            summary
            if open {
                VStack(alignment: .leading, spacing: 16) {
                    FollowUpLine(person: person, showsDay: false)
                    NoteBox(person: person, focus: $window.noteFocused, onLeave: onLeaveNote)
                    Button("Open full profile", action: openPage)
                        .buttonStyle(.plain).font(.small).foregroundStyle(Palette.action)
                }
                .padding(.leading, 72).padding(.bottom, 18)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(Palette.line).frame(height: 1) }
        }
        .transition(.opacity)
    }

    private var summary: some View {
        HStack(spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                PersonCircle(person: person, size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    PersonName(person: person)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(label)
                        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                        .accessibilityHint(open ? "Closes the note" : "Opens a note")
                        .accessibilityAction(.default, toggle)
                        .personRowActions(person)
                    if let birthday = waiting.birthday {
                        BirthdayWords(words: birthday)
                    }
                    if let last = waiting.last, !last.text.isEmpty {
                        Text(last.text).font(.bodyText).foregroundStyle(Palette.ink)
                            .multilineTextAlignment(.leading).lineLimit(2)
                    }
                    if !context.isEmpty {
                        Text(context).font(.small).foregroundStyle(Palette.secondary)
                            .multilineTextAlignment(.leading).lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            GotInTouchButton(person: person)
        }
        .padding(.vertical, 18)
        .background {
            // Reaches outside the line, so the names stay under the heading.
            if selected && !open {
                RoundedRectangle(cornerRadius: Metrics.rowRadius).fill(Palette.selection)
                    .padding(.horizontal, -10).padding(.vertical, 4)
            }
        }
        .modifier(HoverSurface(enabled: !open && !selected, inset: 4))
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
        .onDrag { CramDrag.start(person.id, as: CramDrag.person) }
        .personContextMenu(person)
    }

    private var context: String {
        var words = waiting.last?.ago ?? ""
        if !person.promised.isEmpty {
            if !words.isEmpty { words += ". " }
            words += "You promised: \(person.promised)"
        }
        return words
    }

    private var label: String { Self.label(for: waiting) }

    static func label(for waiting: DayPlan.Waiting) -> String {
        [waiting.person.name, waiting.person.organisation, waiting.late ?? ""]
            .filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// A quiet surface behind a line under the pointer. It reaches outside, so the text stays in place.
private struct HoverSurface: ViewModifier {
    var enabled = true
    var outside: CGFloat = 10
    var inset: CGFloat = 0
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background {
                if hovering, enabled {
                    RoundedRectangle(cornerRadius: Metrics.rowRadius).fill(Palette.hover)
                        .padding(.horizontal, -outside).padding(.vertical, inset)
                }
            }
            .onHover { hovering = $0 }
    }
}

/// "Got in touch" fills briefly, then the person moves to "In touch today".
private struct GotInTouchButton: View {
    @Environment(AppModel.self) private var model
    let person: Person
    @State private var hovering = false
    @State private var touched = false

    var body: some View {
        Button(action: touch) {
            Text(touched ? "In touch" : "Got in touch")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(touched ? .white : Palette.doneText)
                .frame(width: 112, height: 34)
                .background {
                    Capsule().fill(touched ? Palette.done : Color.clear)
                    Capsule().strokeBorder(hovering || touched ? Palette.done : Palette.line, lineWidth: 1)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(model.isReadOnly)
        .onHover { hovering = $0 }
        .accessibilityLabel("Got in touch with \(person.name)")
        .help("Got in touch")
    }

    private func touch() {
        guard !touched else { return }
        touched = true
        // Two frames, so that the filled pill is drawn before its line begins to leave.
        Task { [model, id = person.id] in
            try? await Task.sleep(for: .milliseconds(30))
            model.gotInTouch(id)
        }
    }
}
