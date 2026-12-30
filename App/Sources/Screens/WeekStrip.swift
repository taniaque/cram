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

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(model.day.week) { column($0) }
        }
        .padding(.vertical, 12)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.7), value: hoveredPerson)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.7), value: hoveredDay)
        .overlay(alignment: .top) { Rectangle().fill(Palette.line).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
    }

    private func column(_ day: DayPlan.Day) -> some View {
        let isToday = day.day == model.today
        return VStack(alignment: .leading, spacing: 2) {
            Text(day.weekday).font(.small)
                .foregroundStyle(isToday ? AppIcon.today.colour : Palette.secondary)
            Text("\(day.day.day)").font(.composerTitle)
                .foregroundStyle(dropTarget == day.day ? Palette.action : isToday ? AppIcon.today.colour : Palette.ink)
                .modifier(SparkScale(scale: dropTarget == day.day ? 1.15 : 1))
            HStack(spacing: 5) {
                HStack(spacing: hoveredDay == day.day && day.people.count > 1 ? -3 : -10) {
                    ForEach(day.people.prefix(3)) { circle($0, on: day.day) }
                }
                if day.people.count > 3 {
                    Text("+\(day.people.count - 3)").font(.small).foregroundStyle(Palette.secondary)
                }
                if !day.birthdays.isEmpty {
                    #if os(macOS)
                    Image(systemName: "gift").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.rose)
                        .symbolEffect(.bounce, value: hoveredDay == day.day)
                    #else
                    Image(systemName: "gift").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.rose)
                    #endif
                }
            }
            .frame(height: 30)
            // The ring of the first circle reaches out, so the circle itself stands under the number.
            .padding(.leading, day.people.isEmpty ? 0 : -2)
            .padding(.top, 5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onHover {
            hoveredDay = $0 ? day.day : nil
            hoveredPerson = nil
        }
        .onDrop(of: [CramDrag.person], delegate: DayDrop(model: model, day: day.day, target: $dropTarget))
        .help(label(for: day))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label(for: day))
    }

    private func circle(_ person: Person, on day: CalendarDay) -> some View {
        PersonCardButton(person: person, openProfile: { openPage(person.id) }) {
            PersonCircle(initials: person.initials, colour: model.library.group(person.groupID)?.colour, size: 26)
                .padding(2)
                .background(Palette.background, in: Circle())
        }
        .accessibilityLabel("Open \(person.name)")
        .onHover { hovering in
            hoveredDay = hovering ? day : nil
            hoveredPerson = hovering ? person.id : nil
        }
        .modifier(SparkScale(scale: hoveredPerson == person.id ? 1.12 : 1))
        .onDrag { CramDrag.start(person.id, as: CramDrag.person) }
    }

    /// "Saturday 2 January, Priti Sharma, 1 birthday".
    private func label(for day: DayPlan.Day) -> String {
        let birthdays = day.birthdays.count
        return ([DueText.dateWithWeekday(day.day, today: model.today)] + day.people.map(\.name)
            + (birthdays == 0 ? [] : ["\(birthdays) \(birthdays == 1 ? "birthday" : "birthdays")"]))
            .joined(separator: ", ")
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
