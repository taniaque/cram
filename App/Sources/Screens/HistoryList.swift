import CramCore
import SwiftUI

struct HistoryList: View {
    @Environment(AppModel.self) private var model
    let person: Person
    @State private var editing: Interaction.ID?
    @State private var draft = ""
    @FocusState private var textFocused: Interaction.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("History").font(.sectionTitle).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            if person.history.isEmpty {
                Text("Your first note will appear here.").font(.bodyText).foregroundStyle(Palette.secondary)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(person.history.enumerated()), id: \.element.id) { index, entry in
                    HStack(alignment: .top, spacing: 14) {
                        VStack(spacing: 0) {
                            Menu {
                                ForEach(InteractionKind.allCases, id: \.self) { kind in
                                    Button(kind.title) { model.setKind(kind, interaction: entry.id, person: person.id) }
                                }
                            } label: { KindIcon(kind: entry.kind) }
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                            .help("Correct history type")
                            .accessibilityLabel("\(entry.kind.title), change type")
                            if index < person.history.count - 1 {
                                Rectangle().fill(Palette.line).frame(width: 2, height: 46)
                                    .accessibilityHidden(true)
                            }
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            if editing == entry.id {
                                TextField("History entry", text: $draft, axis: .vertical)
                                    .textFieldStyle(.plain).font(.bodyText)
                                    .focused($textFocused, equals: entry.id)
                                    .onSubmit(save)
                                    .onKeyPress(.escape) { editing = nil; return .handled }
                            } else {
                                Text(entry.text).font(.bodyText).foregroundStyle(Palette.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Text("\(entry.kind.title), \(DueText.date(entry.day, today: model.today))")
                                .font(.small).foregroundStyle(Palette.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contextMenu {
                        Button("Edit entry") { editing = entry.id; draft = entry.text }
                        Button("Delete entry", role: .destructive) { model.delete(interaction: entry.id, person: person.id) }
                    }
                }
            }
        }
    }

    private func save() {
        guard let editing, var entry = person.history.first(where: { $0.id == editing }) else { return }
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { self.editing = nil; return }
        entry.text = value
        model.save(entry, person: person.id)
        self.editing = nil
    }
}
