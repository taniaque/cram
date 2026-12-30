import CramCore
import SwiftUI

struct FollowUpLine: View {
    @Environment(AppModel.self) private var model
    let person: Person
    @State private var pickingDate = false

    private var late: Bool { person.followUp.map { $0 < model.today } == true }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { due; rhythmMenu; pills }
            VStack(alignment: .leading, spacing: 10) { due; HStack(spacing: 10) { rhythmMenu; pills } }
            VStack(alignment: .leading, spacing: 10) { due; rhythmMenu; pills }
        }
        .popover(isPresented: $pickingDate, arrowEdge: .bottom) {
            VStack(spacing: 14) {
                DatePicker("Follow-up", selection: dateBinding, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                Button("No follow-up") {
                    model.setFollowUp(nil, for: person.id)
                    pickingDate = false
                }
            }
            .padding(20)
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
        HStack(spacing: 8) {
            Button("In a week") { model.setFollowUp(model.today.adding(days: 7), for: person.id) }
            Button("In a month") { model.setFollowUp(model.today.adding(months: 1), for: person.id) }
            Button("In 3 months") { model.setFollowUp(model.today.adding(months: 3), for: person.id) }
        }
        .buttonStyle(PillButtonStyle())
    }

    /// The rhythm, as one quiet menu between the due text and the pills: no icon, no box.
    private var rhythmMenu: some View {
        Menu {
            ForEach(Rhythm.choices, id: \.self) { choice in
                Button { model.setRhythm(choice, for: person.id) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                            .opacity(person.rhythm == choice ? 1 : 0)
                        Text(choice.title)
                    }
                }
            }
            Divider()
            Button("No rhythm") { model.setRhythm(nil, for: person.id) }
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

    private var dateBinding: Binding<Date> {
        Binding(get: { (person.followUp ?? model.today).date(hour: 12) },
                set: { model.setFollowUp(CalendarDay($0), for: person.id) })
    }
}
