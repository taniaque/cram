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
    var body: some View {
        Group {
            if showsDay {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { due; rhythmMenu; pills }
                    VStack(alignment: .leading, spacing: 10) { due; HStack(spacing: 10) { rhythmMenu; pills } }
                    VStack(alignment: .leading, spacing: 10) { due; rhythmMenu; pills }
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { rhythmMenu; pills }
                    VStack(alignment: .leading, spacing: 10) { rhythmMenu; pills }
                }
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

    /// The rhythm, as one quiet menu between the due text and the pills: no icon, no box.
    /// The choices are a Picker, so macOS draws the mark of the current one itself.
    private var rhythmMenu: some View {
        Menu {
            Picker("", selection: Binding(get: { person.rhythm }, set: { model.setRhythm($0, for: person.id) })) {
                ForEach(Rhythm.choices, id: \.self) { choice in
                    Text(choice.title).tag(choice as Rhythm?)
                }
                Text("No rhythm").tag(nil as Rhythm?)
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Text(person.rhythm.map { $0.title } ?? "Set a rhythm")
                .foregroundStyle(Palette.secondary)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .font(.bodyText)
        .accessibilityLabel("Rhythm, " + (person.rhythm.map { $0.title.lowercased() } ?? "set a rhythm"))
        .help("Choose a rhythm")
    }

    private func pill(_ title: String, day: CalendarDay) -> some View {
        let date = DueText.dateWithWeekday(day, today: model.today)
        return Button(title) { model.setFollowUp(day, for: person.id) }
            .buttonStyle(PillButtonStyle())
            .help(date)
            .accessibilityHint(date)
    }
}

/// The word beside an open promise. Shared by the person's page and their card.
struct PromiseKeepButton: View {
    @Environment(AppModel.self) private var model
    let person: Person

    var body: some View {
        Button("Kept") { model.keepPromise(person.promised, for: person.id) }
            .buttonStyle(.plain).font(.small).foregroundStyle(Palette.action)
            .disabled(model.isReadOnly)
            .accessibilityHint(person.promised)
            .help("You kept this promise")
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
