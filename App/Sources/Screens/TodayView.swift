import CramCore
import SwiftUI

/// The day on one page: who to talk to, what was promised, whose birthday comes, who deserves a
/// hello and what is done. The note for a person unfolds in their line, so nothing opens elsewhere.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState.Binding var focus: WindowFocus?
    @State private var allWaiting = false
    @State private var allPromises = false
    @State private var allBirthdays = false
    /// How often "Someone else" was asked for.
    @State private var skippedHellos = 0
    /// The line a page was opened from, so that the screen comes back there.
    @State private var lastLine: String?

    private var day: DayPlan { model.day }

    var body: some View {
        if let id = model.pageInToday, let person = model.library.person(id) {
            PersonPageView(person: person, focus: $focus, onBack: { model.pageInToday = nil })
                .onAppear { focus = .person }
                .onKeyPress(.escape) {
                    model.pageInToday = nil
                    return .handled
                }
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
                        // Once everybody is reached, what was done stands first.
                        if day.waiting.isEmpty { done }
                        promises
                        birthdays
                        hello
                        if !day.waiting.isEmpty { done }
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.3),
                           value: [day.waiting.map(\.id), day.done.map(\.id)])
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
                guard focus == .list else { return .ignored }
                focus = .sidebar
                return .handled
            }
            .onKeyPress(.escape) {
                guard focus == .list, model.openInToday != nil else { return .ignored }
                fold()
                return .handled
            }
            .onChange(of: model.selection) { _, id in
                if let id { proxy.scrollTo(waitingLine(id), anchor: nil) }
            }
            .onChange(of: model.openInToday) { _, id in
                if id == nil { window.noteFocused = false }
            }
            .onAppear {
                if focus != .sidebar { focus = .list }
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

    private func move(by step: Int) {
        let ids = shownWaiting.map(\.id)
        guard focus == .list, !ids.isEmpty else { return }
        guard let current = model.selection.flatMap({ ids.firstIndex(of: $0) }) else {
            model.selection = step > 0 ? ids.first : ids.last
            return
        }
        model.selection = ids[max(0, min(ids.count - 1, current + step))]
    }

    private func openSelection(_ press: KeyPress) -> KeyPress.Result {
        guard focus == .list, let id = model.selection else { return .ignored }
        if press.modifiers.contains(.command) { openPage(id, from: waitingLine(id)) } else { unfold(id) }
        return .handled
    }

    private func unfold(_ id: Person.ID) {
        withAnimation(folding) { model.openInToday = id }
        window.noteFocused = true
    }

    private func fold() {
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
            DaySun(done: day.done.count, total: day.waiting.count + day.done.count)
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

    /// A greeting and the day in one sentence. Once the last person is done, the sentence is the finish.
    private var sentence: some View {
        let finished = day.waiting.isEmpty && !day.done.isEmpty
        return TimelineView(.everyMinute) { context in
            Text(finished ? day.summary : "\(greeting(at: context.date)) \(day.summary)")
                .font(.system(size: finished ? 19 : 17, weight: finished ? .semibold : .regular))
                .foregroundStyle(finished ? Palette.ink : Palette.secondary)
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
            part("Talk to", spread: true) {
                ForEach(shownWaiting) { waiting in
                    WaitingLine(waiting: waiting, last: waiting.id == shownWaiting.last?.id,
                                toggle: { model.openInToday == waiting.id ? close() : unfold(waiting.id) },
                                openPage: { openPage(waiting.id, from: waitingLine(waiting.id)) },
                                onLeaveNote: { focus = .list })
                        .id(waitingLine(waiting.id))
                }
                showAll(day.waiting.count, over: 7, $allWaiting)
            }
        }
    }

    /// A click that folds a line leaves nobody selected; the keyboard keeps its place.
    private func close() {
        fold()
        model.selection = nil
    }

    @ViewBuilder private var promises: some View {
        if !day.promises.isEmpty {
            part("You promised") {
                ForEach(allPromises ? day.promises : Array(day.promises.prefix(5))) { person in
                    HStack(alignment: .top, spacing: 9) {
                        PromiseKeepButton(person: person).padding(.top, 9)
                        line(person, id: "promise \(person.id)") {
                            Text(person.promised).foregroundStyle(Palette.ink)
                                .multilineTextAlignment(.leading).lineLimit(3)
                            Spacer(minLength: 8)
                            Text(person.name).foregroundStyle(Palette.secondary).lineLimit(1).layoutPriority(1)
                        }
                    }
                }
                showAll(day.promises.count, over: 5, $allPromises)
            }
        }
    }

    @ViewBuilder private var birthdays: some View {
        if !day.birthdays.isEmpty {
            part("Birthdays") {
                ForEach(allBirthdays ? day.birthdays : Array(day.birthdays.prefix(5))) { coming in
                    line(coming.person, id: "birthday \(coming.id)") {
                        Text(coming.when).foregroundStyle(Palette.secondary)
                            .frame(width: 160, alignment: .leading)
                        (Text(coming.text).foregroundStyle(Palette.ink)
                            + Text("  \(coming.detail)").foregroundStyle(Palette.secondary))
                            .multilineTextAlignment(.leading).lineLimit(2)
                    }
                }
                showAll(day.birthdays.count, over: 5, $allBirthdays)
            }
        }
    }

    @ViewBuilder private var hello: some View {
        if !day.hellos.isEmpty {
            let hello = day.hellos[skippedHellos % day.hellos.count]
            part("Worth a hello") {
                HStack(alignment: .top, spacing: 14) {
                    PersonCircle(initials: hello.person.initials,
                                 colour: model.library.group(hello.person.groupID)?.colour, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        PersonCardButton(person: hello.person, openProfile: { openPage(hello.person.id, from: "hello") }) {
                            VStack(alignment: .leading, spacing: 3) {
                                PersonName(person: hello.person)
                                if !hello.text.isEmpty {
                                    Text("“\(hello.text)”").font(.note).foregroundStyle(Palette.ink)
                                        .multilineTextAlignment(.leading).lineLimit(3)
                                }
                                Text(hello.when).font(.bodyText).foregroundStyle(Palette.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .modifier(HoverSurface(outside: 8))
                        HStack(spacing: 8) {
                            Button("In a week") {
                                model.setFollowUp(model.today.adding(days: 7), for: hello.person.id)
                            }
                            if day.hellos.count > 1 {
                                Button("Someone else") { skippedHellos += 1 }
                            }
                        }
                        .buttonStyle(PillButtonStyle())
                        .padding(.top, 9)
                    }
                }
                .padding(.top, 10)
                .id("hello")
            }
        }
    }

    @ViewBuilder private var done: some View {
        if !day.done.isEmpty {
            part("Done today") {
                ForEach(day.done) { done in
                    line(done.person, id: "done \(done.person.id)", alignment: .center) {
                        PersonCircle(initials: done.person.initials,
                                     colour: model.library.group(done.person.groupID)?.colour, size: 30)
                            .overlay(alignment: .bottomTrailing) { DoneBadge().offset(x: 4, y: 3) }
                            .padding(.trailing, 5)
                        Text(done.person.name).foregroundStyle(Palette.ink).lineLimit(1).layoutPriority(1)
                        Text(done.entry.text).foregroundStyle(Palette.secondary).lineLimit(1)
                        Spacer(minLength: 8)
                        if let next = done.next {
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

    private func part<Content: View>(
        _ title: String, spread: Bool = false, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.sectionTitle).foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if spread { SpreadOutButton() }
            }
            .padding(.bottom, 4)
            content()
        }
        .padding(.top, 36)
    }

    /// One line that shows a person's card when clicked.
    private func line<Content: View>(
        _ person: Person, id: String, alignment: VerticalAlignment = .firstTextBaseline,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        PersonCardButton(person: person, openProfile: { openPage(person.id, from: id) }) {
            HStack(alignment: alignment, spacing: 9) { content() }
                .font(.bodyText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
                .modifier(HoverSurface())
        }
        .id(id)
    }

    @ViewBuilder private func showAll(_ count: Int, over limit: Int, _ all: Binding<Bool>) -> some View {
        if count > limit, !all.wrappedValue {
            Button("Show all \(count)") { all.wrappedValue = true }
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
                .padding(.leading, 58).padding(.bottom, 18)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(Palette.line).frame(height: 1) }
        }
        .transition(.opacity)
    }

    private var summary: some View {
        HStack(alignment: .top, spacing: 14) {
            PersonCircle(initials: person.initials, colour: model.library.group(person.groupID)?.colour, size: 44)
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
                if !person.promised.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        PromiseKeepButton(person: person).padding(.top, 1)
                        Text(person.promised).font(.bodyStrong).foregroundStyle(Palette.ink).lineLimit(3)
                    }
                }
                if let entry = person.lastInteraction {
                    Text("\(DueText.date(entry.day, today: model.today)): \(entry.text)")
                        .font(.bodyText).foregroundStyle(Palette.secondary).lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 14) {
                if let late = waiting.late {
                    Text(late).font(.small).foregroundStyle(Palette.late).accessibilityHidden(true)
                }
                GotInTouchCircle(person: person)
            }
            .padding(.top, 7)
        }
        .padding(.vertical, 14)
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

    private var label: String {
        [person.name, person.organisation, waiting.late ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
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

/// The small green tick on the circle of someone who is done.
private struct DoneBadge: View {
    var body: some View {
        Image(systemName: "checkmark").font(.system(size: 7.5, weight: .heavy)).foregroundStyle(.white)
            .frame(width: 14, height: 14)
            .background(Palette.done, in: Circle())
            .padding(2)
            .background(Palette.background, in: Circle())
            .accessibilityHidden(true)
    }
}

/// "Got in touch" as a round tick. It fills, a ring runs out from it, and then the person moves to
/// "Done today".
private struct GotInTouchCircle: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let person: Person
    @State private var hovering = false
    @State private var touched = false

    var body: some View {
        Button(action: touch) {
            ZStack {
                Circle().strokeBorder(Palette.doneText, lineWidth: 1.5)
                    .scaleEffect(touched && !reduceMotion ? 1.7 : 1)
                    .opacity(touched ? 0 : 1)
                Circle().fill(hovering || touched ? Palette.done : Color.clear)
                if touched {
                    AnimatedCheckMark()
                } else {
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
                        .foregroundStyle(hovering ? .white : Palette.doneText)
                }
            }
            .frame(width: 30, height: 30)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(model.isReadOnly)
        .onHover { hovering = $0 }
        .accessibilityLabel("Got in touch with \(person.name)")
        .help("Got in touch")
    }

    private func touch() {
        guard !touched else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.45)) { touched = true }
        // Not tied to this view, so the person is logged even when the line has left by then.
        Task { [model, id = person.id] in
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 200 : 450))
            model.gotInTouch(id)
        }
    }
}
