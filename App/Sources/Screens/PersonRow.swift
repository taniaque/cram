import CramCore
import SwiftUI

struct PersonRowView: View {
    @Environment(AppModel.self) private var model
    @FocusState.Binding var focus: WindowFocus?
    let person: Person
    var late = false

    private var selected: Bool { model.selection == person.id }

    var body: some View {
        Button { model.selection = person.id; focus = .list } label: {
            HStack(spacing: 10) {
                PersonCircle(initials: person.initials, colour: model.library.group(person.groupID)?.colour, size: Metrics.circleSmall)
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).font(.bodyStrong).foregroundStyle(Palette.ink).lineLimit(1)
                    if !person.organisation.isEmpty {
                        Text(person.organisation).font(.small).foregroundStyle(Palette.secondary).lineLimit(1)
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                if let due = person.followUp {
                    Text(DueText.short(due, today: model.today))
                        .font(.tiny).foregroundStyle(late ? Palette.late : Palette.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 50)
            .background(selected ? Palette.selection : Color.clear, in: RoundedRectangle(cornerRadius: Metrics.rowRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .contextMenu {
            Button("Got in touch") { model.gotInTouch(person.id) }
            Button("In a week") { model.setFollowUp(model.today.adding(days: 7), for: person.id) }
            Button("In a month") { model.setFollowUp(model.today.adding(months: 1), for: person.id) }
            Button("In 3 months") { model.setFollowUp(model.today.adding(months: 3), for: person.id) }
        }
        .animation(reduced ? nil : .spring(response: 0.35, dampingFraction: 0.85), value: person.followUp)
    }

    @Environment(\.accessibilityReduceMotion) private var reduced
}
