import CramCore
import SwiftUI

/// Seven days between two thin lines, with who is due on each. A person dropped on a day gets that
/// follow-up.
struct WeekStrip: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let openPage: (Person.ID) -> Void
    @State private var dropTarget: CalendarDay?
    @State private var hoveredDay: CalendarDay?
    @State private var hoveredPerson: Person.ID?
    @State private var showingMore: CalendarDay?

    private var motion: Animation? { reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.7) }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(model.day.week) { column($0) }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Rectangle().fill(Palette.line).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
    }

    private func column(_ day: DayPlan.Day) -> some View {
        let isToday = day.day == model.today
        let hovered = hoveredDay == day.day
        // A seventh of the width holds three circles, or two with both a count and a present.
        let shown = visibleCount(for: day)
        return VStack(alignment: .leading, spacing: 2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(day.weekday).font(.small)
                    .foregroundStyle(isToday ? Palette.amberText : Palette.secondary)
                Text("\(day.day.day)").font(.composerTitle)
                    .foregroundStyle(dropTarget == day.day ? Palette.action : isToday ? Palette.amberText : Palette.ink)
                    .scaleEffect(dropTarget == day.day ? 1.2 : 1, anchor: .leading)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label(for: day))
            HStack(spacing: 5) {
                HStack(spacing: hovered ? -3 : -10) {
                    ForEach(day.people.prefix(shown)) { circle($0) }
                }
                if day.people.count > shown {
                    Button {
                        showingMore = day.day
                    } label: {
                        Text("+\(day.people.count - shown)")
                            .font(.small).foregroundStyle(Palette.secondary).fixedSize()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(day.people.count - shown) more on \(DueText.dateWithWeekday(day.day, today: model.today))")
                    .accessibilityIdentifier("week-more")
                    .popover(isPresented: Binding(
                        get: { showingMore == day.day },
                        set: { if !$0 { showingMore = nil } }
                    ), arrowEdge: .bottom) {
                        morePeople(on: day, after: shown).popoverSurface()
                    }
                }
                if !day.birthdays.isEmpty {
                    Image(systemName: "gift").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.rose)
                        .scaleEffect(hovered ? 1.25 : 1)
                        .accessibilityHidden(true)
                }
            }
            .frame(height: 30)
            // The ring of the first circle reaches out, so the circle itself stands under the number.
            .padding(.leading, day.people.isEmpty ? 0 : -2)
            .padding(.top, 5)
        }
        .animation(motion, value: hoveredDay)
        .animation(motion, value: hoveredPerson)
        .animation(motion, value: dropTarget)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { hoveredDay = day.day } else if hoveredDay == day.day { hoveredDay = nil }
        }
        .onDrop(of: [CramDrag.person], delegate: DayDrop(model: model, day: day.day, target: $dropTarget))
        .help(tooltip(for: day))
    }

    private func circle(_ person: Person) -> some View {
        PersonCardButton(person: person, openProfile: { openPage(person.id) }) {
            PersonCircle(person: person, size: 26)
                .padding(2)
                .background(Palette.background, in: Circle())
        }
        .accessibilityLabel(person.name)
        .accessibilityIdentifier("week-circle")
        .scaleEffect(hoveredPerson == person.id ? 1.12 : 1)
        .onHover { inside in
            if inside { hoveredPerson = person.id } else if hoveredPerson == person.id { hoveredPerson = nil }
        }
        .onDrag { CramDrag.start(person.id, as: CramDrag.person) }
    }

    private func morePeople(on day: DayPlan.Day, after count: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(day.people.dropFirst(count)) { person in
                Button {
                    showingMore = nil
                    openPage(person.id)
                } label: {
                    HStack(spacing: 8) {
                        PersonCircle(person: person, size: 26)
                        Text(person.name).font(.bodyText)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
    }

    private func visibleCount(for day: DayPlan.Day) -> Int {
        day.people.count > 3 && !day.birthdays.isEmpty ? 2 : 3
    }

    /// The circles speak their own names; the day speaks only what has no circle.
    private func label(for day: DayPlan.Day) -> String {
        ([DueText.dateWithWeekday(day.day, today: model.today)] + birthdayWords(for: day)
            + day.people.dropFirst(visibleCount(for: day)).map(\.name))
            .joined(separator: ", ")
    }

    /// The tooltip keeps every name, including the circles.
    private func tooltip(for day: DayPlan.Day) -> String {
        ([DueText.dateWithWeekday(day.day, today: model.today)] + day.people.map(\.name) + birthdayWords(for: day))
            .joined(separator: ", ")
    }

    private func birthdayWords(for day: DayPlan.Day) -> [String] {
        let birthdays = day.birthdays.count
        return birthdays == 0 ? [] : ["\(birthdays) \(birthdays == 1 ? "birthday" : "birthdays")"]
    }
}

private struct DayDrop: DropDelegate {
    let model: AppModel
    let day: CalendarDay
    @Binding var target: CalendarDay?

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [CramDrag.person]) }

    func dropEntered(info: DropInfo) { target = day }

    func dropExited(info: DropInfo) {
        if target == day { target = nil }
    }

    func performDrop(info: DropInfo) -> Bool {
        target = nil
        guard let id = CramDrag.id else { return false }
        model.setFollowUp(day, for: id)
        return true
    }
}
