import CramCore
import SwiftUI
import UniformTypeIdentifiers

/// The Today screen: one calm column, at most 700 wide and centred, on which the owner works
/// through the day. It takes the keyboard focus of the list.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @FocusState.Binding var focus: WindowFocus?
    /// True while the keyboard moved the selection; only then the line shows as selected.
    @State private var keyboardMoved = false
    /// The cursor in the note of the unfolded line.
    @State private var noteFocused = false
    @State private var showAllWaiting = false
    @State private var showAllPromises = false
    @State private var showAllBirthdays = false
    @State private var helloIndex = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var day: DayPlan { model.day }

    var body: some View {
        Group {
            if let pageID = model.pageInToday, let person = model.library.person(pageID) {
                PersonPageView(person: person, focus: $focus) { model.pageInToday = nil }
            } else {
                screen
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background)
        .onMoveCommand { direction in
            guard focus == .list, !noteFocused, model.pageInToday == nil else { return }
            let ids = day.waiting.map(\.person.id)
            guard !ids.isEmpty else { return }
            let current = model.selection.flatMap { ids.firstIndex(of: $0) } ?? -1
            model.selection = ids[max(0, min(ids.count - 1, current + (direction == .up ? -1 : 1)))]
            keyboardMoved = true
        }
        .onKeyPress(phases: .down) { press in
            switch press.key {
            case .escape:
                if model.pageInToday != nil { model.pageInToday = nil; return .handled }
                guard focus == .list, !noteFocused, model.openInToday != nil else { return .ignored }
                model.openInToday = nil
                return .handled
            case "[":
                guard press.modifiers.contains(.command), model.pageInToday != nil else { return .ignored }
                model.pageInToday = nil
                return .handled
            case .return:
                guard focus == .list, !noteFocused, model.pageInToday == nil,
                      let id = model.selection, day.waiting.contains(where: { $0.person.id == id })
                else { return .ignored }
                if press.modifiers.contains(.command) {
                    model.pageInToday = id
                } else {
                    model.openInToday = id
                    noteFocused = true
                }
                return .handled
            case .rightArrow:
                guard focus == .list, !noteFocused, model.pageInToday == nil,
                      let id = model.selection, day.waiting.contains(where: { $0.person.id == id })
                else { return .ignored }
                model.openInToday = id
                noteFocused = true
                return .handled
            case .leftArrow:
                guard focus == .list, model.pageInToday == nil else { return .ignored }
                focus = .sidebar
                return .handled
            default:
                return .ignored
            }
        }
    }

    private var screen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                Text(day.summary).font(.system(size: 17)).foregroundStyle(Palette.secondary)
                    .padding(.top, 8)
                    .padding(.bottom, 18)
                WeekStrip()
                talkTo
                promises
                birthdaysSection
                hellos
                done
                if model.list.count(.everyone) == 0 {
                    LibraryWelcome().frame(maxWidth: .infinity).padding(.top, 48)
                }
            }
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 28)
            .padding(.top, 54)
            .padding(.bottom, 48)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focus, equals: .list)
        .focusSection()
        .typeToSearch(focus: $focus)
    }

    // MARK: Title

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: AppIcon.today.symbol).font(.system(size: 24, weight: .semibold))
                .foregroundStyle(AppIcon.today.colour)
                .accessibilityHidden(true)
            Text(DueText.dateWithWeekday(model.today, today: model.today))
                .font(.pageTitle).foregroundStyle(Palette.ink).lineLimit(1)
                .accessibilityIdentifier("list-title")
            Spacer(minLength: 0)
            Button {
                model.filter = .everyone
                focus = .search
            } label: {
                Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Palette.secondary)
                    .accessibilityHidden(true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Find someone")
            .help("Find someone")
        }
        .frame(height: 34)
    }

    /// A heading with a thin line under it, and room at the right for a quiet action.
    private func heading(_ title: String, spread: Bool = false) -> some View {
        @Bindable var window = window
        return HStack {
            Text(title).font(.listHeading).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if spread {
                Button { window.catchUpOpen = true } label: {
                    Text("Spread out").font(.small).foregroundStyle(Palette.action)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Spread out late people")
                .popover(isPresented: $window.catchUpOpen, arrowEdge: .bottom) {
                    CatchUpView()
                }
            }
        }
        .padding(.top, 28)
        .padding(.bottom, 4)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
    }

    // MARK: Talk to

    private var talkTo: some View {
        let waiting = day.waiting
        let lateCount = waiting.filter { $0.late != nil }.count
        let shown = showAllWaiting ? waiting : Array(waiting.prefix(7))
        return Group {
            if !waiting.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    heading("Talk to", spread: lateCount >= 5 || window.catchUpOpen)
                    ForEach(shown) { waitingRow($0) }
                        .transition(leaving)
                    if waiting.count > 7 && !showAllWaiting {
                        Button("Show all \(waiting.count)") { showAllWaiting = true }
                            .buttonStyle(.plain)
                            .font(.small).foregroundStyle(Palette.action)
                            .padding(.top, 10)
                    }
                }
            }
        }
    }

    private func waitingRow(_ waiting: DayPlan.Waiting) -> some View {
        let person = waiting.person
        let open = model.openInToday == person.id
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                PersonCircle(initials: person.initials,
                             colour: model.library.group(person.groupID)?.colour, size: 44)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(person.name).font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.ink).lineLimit(1)
                        if !person.organisation.isEmpty {
                            Text(person.organisation).font(.bodyText)
                                .foregroundStyle(Palette.secondary).lineLimit(1)
                        }
                    }
                    if let birthday = waiting.birthday {
                        Text(birthday).font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.rose).lineLimit(1)
                    }
                    if !person.promised.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            PromiseKeepButton(person: person)
                            Text(person.promised).font(.bodyText).foregroundStyle(Palette.ink).lineLimit(2)
                        }
                    }
                    if let last = person.lastInteraction {
                        Text("\(last.kind.title), \(DueText.date(last.day, today: model.today)): \(last.text)")
                            .font(.bodyText).foregroundStyle(Palette.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 10) {
                    if let late = waiting.late {
                        Text(late).font(.small).foregroundStyle(Palette.late).lineLimit(1)
                    }
                    GotInTouchButton(person: person)
                }
            }
            .padding(.vertical, 14)
            .background(keyboardMoved && model.selection == person.id ? Palette.selection : Color.clear)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
            .contentShape(Rectangle())
            .onTapGesture {
                keyboardMoved = false
                model.openInToday = open ? nil : person.id
            }
            if open {
                VStack(alignment: .leading, spacing: 16) {
                    FollowUpLine(person: person)
                    NoteBox(person: person, focus: $noteFocused, onLeave: { focus = .list })
                    Button("Open page") { model.pageInToday = person.id }
                        .buttonStyle(.plain)
                        .font(.small).foregroundStyle(Palette.action)
                }
                .padding(.leading, 56)
                .padding(.bottom, 14)
                .transition(folding)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: open)
        .personContextMenu(person)
        .personRowActions(person)
        .onDrag { CramDrag.start(person.id, as: CramDrag.person) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rowLabel(person, waiting: waiting))
        .accessibilityAddTraits(model.selection == person.id ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction {
            keyboardMoved = false
            model.openInToday = open ? nil : person.id
        }
    }

    private func rowLabel(_ person: Person, waiting: DayPlan.Waiting) -> String {
        var parts = [person.name]
        if !person.organisation.isEmpty { parts.append(person.organisation) }
        if let birthday = waiting.birthday { parts.append(birthday) }
        if let late = waiting.late { parts.append(late) }
        return parts.joined(separator: ", ")
    }

    // MARK: You promised

    private var promises: some View {
        let people = day.promises
        let shown = showAllPromises ? people : Array(people.prefix(5))
        return Group {
            if !people.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    heading("You promised")
                    ForEach(shown) { person in
                        HStack(alignment: .top, spacing: 10) {
                            Button { model.keepPromise(person.promised, for: person.id) } label: {
                                PersonCircle(initials: person.initials,
                                             colour: model.library.group(person.groupID)?.colour, size: 30)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Mark as kept")
                            Button { model.pageInToday = person.id } label: {
                                HStack(alignment: .top, spacing: 8) {
                                    Text(person.promised).font(.bodyText).foregroundStyle(Palette.ink)
                                        .lineLimit(2)
                                    Spacer(minLength: 8)
                                    Text(person.name).font(.small).foregroundStyle(Palette.secondary)
                                        .lineLimit(1)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 8)
                    }
                    if people.count > 5 && !showAllPromises {
                        Button("Show all") { showAllPromises = true }
                            .buttonStyle(.plain)
                            .font(.small).foregroundStyle(Palette.action)
                            .padding(.top, 4)
                    }
                }
            }
        }
    }

    // MARK: Birthdays

    private var birthdaysSection: some View {
        let coming = day.birthdays
        let shown = showAllBirthdays ? coming : Array(coming.prefix(5))
        return Group {
            if !coming.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    heading("Birthdays")
                    ForEach(shown) { entry in
                        Button { model.pageInToday = entry.person.id } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Text(entry.when).font(.bodyText).foregroundStyle(Palette.secondary)
                                    .frame(width: 150, alignment: .leading)
                                Text(entry.text).font(.bodyText).foregroundStyle(Palette.ink).lineLimit(2)
                                Spacer(minLength: 8)
                                Text(entry.detail).font(.bodyText).foregroundStyle(Palette.secondary)
                                    .lineLimit(1)
                            }
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if coming.count > 5 && !showAllBirthdays {
                        Button("Show all") { showAllBirthdays = true }
                            .buttonStyle(.plain)
                            .font(.small).foregroundStyle(Palette.action)
                            .padding(.top, 4)
                    }
                }
            }
        }
    }

    // MARK: Worth a hello

    private var hellos: some View {
        let all = day.hellos
        return Group {
            if let hello = all.indices.contains(helloIndex) ? all[helloIndex] : all.first {
                VStack(alignment: .leading, spacing: 0) {
                    heading("Worth a hello")
                    Button { model.pageInToday = hello.person.id } label: {
                        HStack(alignment: .top, spacing: 12) {
                            PersonCircle(initials: hello.person.initials,
                                         colour: model.library.group(hello.person.groupID)?.colour, size: 44)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(hello.person.name).font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(Palette.ink).lineLimit(1)
                                    if !hello.person.organisation.isEmpty {
                                        Text(hello.person.organisation).font(.bodyText)
                                            .foregroundStyle(Palette.secondary).lineLimit(1)
                                    }
                                }
                                Text(hello.reason).font(.bodyText).foregroundStyle(Palette.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    HStack(spacing: 8) {
                        Button("In a week") { model.setFollowUp(model.today.adding(days: 7), for: hello.person.id) }
                            .buttonStyle(PillButtonStyle())
                        if all.count > 1 {
                            Button("Someone else") { helloIndex = (helloIndex + 1) % all.count }
                                .buttonStyle(PillButtonStyle())
                        }
                    }
                    .padding(.bottom, 6)
                }
            }
        }
    }

    // MARK: Done today

    private var done: some View {
        Group {
            if !day.done.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    heading("Done today")
                    ForEach(day.done) { entry in
                        Button { model.pageInToday = entry.person.id } label: {
                            HStack(alignment: .center, spacing: 10) {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Palette.doneText)
                                    .accessibilityHidden(true)
                                Text(entry.person.name).font(.bodyText).foregroundStyle(Palette.ink).lineLimit(1)
                                Text(entry.entry.text).font(.bodyText).foregroundStyle(Palette.secondary)
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                if let next = entry.next {
                                    Text(next).font(.small).foregroundStyle(Palette.secondary).lineLimit(1)
                                }
                            }
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(entry.person.name), \(entry.entry.text)")
                    }
                }
            }
        }
    }

    // MARK: Motion

    /// A line leaving the day fades over 0.3 s; under Reduce Motion it only fades.
    private var leaving: AnyTransition {
        reduceMotion ? .opacity : .opacity.animation(.easeOut(duration: 0.3))
    }

    /// The unfolded part of a line; under Reduce Motion it only fades in and out.
    private var folding: AnyTransition {
        reduceMotion ? .opacity : .opacity
    }
}

/// The round tick at the right of a "Talk to" line: "Got in touch". Filled on hover.
private struct GotInTouchButton: View {
    @Environment(AppModel.self) private var model
    let person: Person
    @State private var hovering = false

    var body: some View {
        Button { model.gotInTouch(person.id) } label: {
            Image(systemName: "checkmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(hovering ? .white : Palette.doneText)
                .frame(width: 30, height: 30)
                .background {
                    Circle().strokeBorder(Palette.doneText, lineWidth: 1.5)
                    if hovering { Circle().fill(Palette.done) }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel("Got in touch")
    }
}
