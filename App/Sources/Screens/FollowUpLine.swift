import CramCore
import SwiftUI

struct FollowUpLine: View {
    @Environment(AppModel.self) private var model
    let person: Person
    /// False where the day is already told beside the person's name.
    var showsDay = true
    @State private var pickingDate = false

    private var late: Bool { person.followUp.map { $0 < model.today } == true }

    var body: some View {
        Group {
            if showsDay {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { due; pills }
                    VStack(alignment: .leading, spacing: 10) { due; pills }
                }
            } else {
                pills
            }
        }
        .popover(isPresented: $pickingDate, arrowEdge: .bottom) {
            DayCalendar(title: "Follow-up", day: person.followUp ?? model.today) {
                model.setFollowUp($0, for: person.id)
            }
            if person.followUp != nil {
                Button("No follow-up") {
                    model.setFollowUp(nil, for: person.id)
                    pickingDate = false
                }
                .padding(.bottom, 20)
            }
        }
    }

    private var due: some View {
        Button { pickingDate = true } label: {
            HStack(spacing: 9) {
                Image(systemName: "calendar").font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Palette.rose).accessibilityHidden(true)
                Text(person.followUp.map { DueText.long($0, today: model.today) } ?? "Set a follow-up")
                    .foregroundStyle(late ? Palette.late : Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .font(.bodyStrong)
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
            if !showsDay {
                Button("Another day") { pickingDate = true }.buttonStyle(PillButtonStyle())
            }
        }
    }

    private func pill(_ title: String, day: CalendarDay) -> some View {
        let date = DueText.dateWithWeekday(day, today: model.today)
        return Button(title) { model.setFollowUp(day, for: person.id) }
            .buttonStyle(PillButtonStyle())
            .help(date)
            .accessibilityHint(date)
    }
}

/// The circle beside an open promise: a click marks it as kept. Shared by the person's page and
/// the line on the Today screen.
struct PromiseKeepButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let person: Person
    @State private var keeping = false

    var body: some View {
        Button {
            keeping = true
            let promise = person.promised
            Task {
                try? await Task.sleep(for: .milliseconds(350))
                model.keepPromise(promise, for: person.id)
                keeping = false
            }
        } label: {
            ZStack {
                Circle().stroke(Palette.secondary, lineWidth: 1.5)
                if keeping {
                    Circle().fill(Palette.done)
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 16, height: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(keeping || model.isReadOnly)
        .accessibilityLabel("Mark as kept")
        .accessibilityHint(person.promised)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: keeping)
    }
}

/// A month to pick a day from: any day for a follow-up, today or earlier for something that happened.
struct DayCalendar: View {
    @Environment(AppModel.self) private var model
    let title: String
    let day: CalendarDay
    var pastOnly = false
    let onPick: (CalendarDay) -> Void

    var body: some View {
        Group {
            if pastOnly {
                DatePicker(title, selection: date, in: ...model.today.date(hour: 23), displayedComponents: .date)
            } else {
                DatePicker(title, selection: date, displayedComponents: .date)
            }
        }
        .datePickerStyle(.graphical)
        .labelsHidden()
        .accessibilityLabel(title)
        .padding(20)
    }

    private var date: Binding<Date> {
        Binding(get: { day.date(hour: 12) }, set: { onPick(CalendarDay($0)) })
    }
}
