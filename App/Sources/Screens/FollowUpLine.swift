import CramCore
import SwiftUI

struct FollowUpLine: View {
    @Environment(AppModel.self) private var model
    let person: Person
    @State private var pickingDate = false

    private var late: Bool { person.followUp.map { $0 < model.today } == true }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { due; pills }
            VStack(alignment: .leading, spacing: 10) { due; pills }
        }
        .popover(isPresented: $pickingDate, arrowEdge: .bottom) {
            FollowUpCalendar(day: Binding(
                get: { person.followUp },
                set: { model.setFollowUp($0, for: person.id) }
            )) { pickingDate = false }
        }
    }

    private var due: some View {
        Button { pickingDate = true } label: {
            HStack(spacing: 9) {
                Image(systemName: "calendar").foregroundStyle(Palette.rose)
                Text(person.followUp.map { DueText.long($0, today: model.today, locale: Locale(identifier: "en_GB")) } ?? "Set a follow-up")
                    .foregroundStyle(late ? Palette.late : Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .font(.bodyText)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Choose a follow-up date")
    }

    private var pills: some View {
        FlowLayout(spacing: 8) {
            pill("In a week", day: model.today.adding(days: 7))
            pill("In a month", day: model.today.adding(months: 1))
            pill("In 3 months", day: model.today.adding(months: 3))
        }
    }

    private func pill(_ title: String, day: CalendarDay) -> some View {
        Button(title) { model.setFollowUp(day, for: person.id) }
            .buttonStyle(PillButtonStyle())
            .help(dayText(day))
            .accessibilityHint(dayText(day))
    }

    private func dayText(_ day: CalendarDay) -> String {
        let template = abs(day.days(until: model.today)) > 300 ? "EEEE, d MMMM yyyy" : "EEEE, d MMMM"
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.calendar = {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC")!
            return calendar
        }()
        formatter.timeZone = TimeZone(identifier: "UTC")!
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: day.date(hour: 0, in: TimeZone(identifier: "UTC")!))
            .replacingOccurrences(of: ", ", with: " ")
    }
}

struct FollowUpCalendar: View {
    @Environment(AppModel.self) private var model
    @Binding var day: CalendarDay?
    let canClear = true
    let allowsFuture = true
    let done: () -> Void

    init(day: Binding<CalendarDay?>, canClear: Bool = true, allowsFuture: Bool = true,
         done: @escaping () -> Void) {
        _day = day
        self.canClear = canClear
        self.allowsFuture = allowsFuture
        self.done = done
    }

    var body: some View {
        VStack(spacing: 14) {
            DatePicker("Follow-up", selection: dateBinding, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .in(allowsFuture ? ...Date.distantFuture : ...model.today.date(hour: 23))
                .onKeyPress(.leftArrow) { move(-1); return .handled }
                .onKeyPress(.rightArrow) { move(1); return .handled }
                .onKeyPress(.upArrow) { move(-7); return .handled }
                .onKeyPress(.downArrow) { move(7); return .handled }
                .onKeyPress(.return) { done(); return .handled }
                .onKeyPress(.escape) { done(); return .handled }
            if canClear {
                Button("No follow-up") {
                    day = nil
                    done()
                }
            }
        }
        .padding(20)
    }

    private var dateBinding: Binding<Date> {
        Binding(get: { (day ?? model.today).date(hour: 12) },
                set: { day = CalendarDay($0) })
    }

    private func move(_ days: Int) {
        let next = (day ?? model.today).adding(days: days)
        if next <= model.today || canClear { day = next }
    }
}
