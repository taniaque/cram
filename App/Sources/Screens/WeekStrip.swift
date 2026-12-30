import CramCore
import SwiftUI
import UniformTypeIdentifiers

/// The seven days of the week between two thin lines, with the people due on each day. A person
/// dragged onto a day gets that follow-up.
struct WeekStrip: View {
    @Environment(AppModel.self) private var model
    /// The day a dragged person is over, so its number turns to the action colour.
    @State private var dropTarget: CalendarDay?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(model.day.week) { day in
                dayColumn(day)
            }
        }
        .padding(.vertical, 10)
        .overlay {
            VStack(spacing: 0) {
                Rectangle().fill(Palette.line).frame(height: 1)
                Spacer(minLength: 0)
                Rectangle().fill(Palette.line).frame(height: 1)
            }
        }
    }

    private func dayColumn(_ day: DayPlan.Day) -> some View {
        let isToday = day.day == model.today
        return VStack(spacing: 5) {
            Text(day.weekday).font(.small)
                .foregroundStyle(isToday ? AppIcon.today.colour : Palette.secondary)
            Text("\(day.day.day)").font(.system(size: 17, weight: .semibold))
                .foregroundStyle(dropTarget == day.day ? Palette.action : Palette.ink)
            HStack(spacing: -6) {
                ForEach(Array(day.people.prefix(3))) { person in
                    Button { model.pageInToday = person.id } label: {
                        PersonCircle(initials: person.initials,
                                     colour: model.library.group(person.groupID)?.colour, size: 26)
                            .overlay(Circle().strokeBorder(Palette.background, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(person.name)
                }
                if day.people.count > 3 {
                    Text("+\(day.people.count - 3)").font(.small).foregroundStyle(Palette.secondary)
                        .padding(.leading, 8)
                        .accessibilityHidden(true)
                }
                if !day.birthdays.isEmpty {
                    Image(systemName: "gift").font(.system(size: 13)).foregroundStyle(Palette.rose)
                        .padding(.leading, day.people.isEmpty ? 0 : 8)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 2)
        .onDrop(of: [CramDrag.person], delegate: DayDrop(model: model, day: day.day, target: $dropTarget))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label(for: day))
    }

    /// "Saturday 2 January, Priti Sharma, 1 birthday".
    private func label(for day: DayPlan.Day) -> String {
        var parts = [DueText.dateWithWeekday(day.day, today: model.today)]
        if !day.people.isEmpty { parts.append(day.people.map(\.name).joined(separator: ", ")) }
        if !day.birthdays.isEmpty {
            let count = day.birthdays.count
            parts.append("\(count) \(count == 1 ? "birthday" : "birthdays")")
        }
        return parts.joined(separator: ", ")
    }
}

private struct DayDrop: DropDelegate {
    let model: AppModel
    let day: CalendarDay
    @Binding var target: CalendarDay?

    private func holdsPerson(_ info: DropInfo) -> Bool { info.hasItemsConforming(to: [CramDrag.person]) }

    func dropEntered(info: DropInfo) {
        if holdsPerson(info) { target = day }
    }

    func dropExited(info: DropInfo) {
        if target == day { target = nil }
    }

    func performDrop(info: DropInfo) -> Bool {
        target = nil
        guard let id = CramDrag.id, holdsPerson(info) else { return false }
        model.setFollowUp(day, for: id)
        return true
    }
}
