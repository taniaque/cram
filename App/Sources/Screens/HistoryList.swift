import CramCore
import SwiftUI

struct HistoryList: View {
    @Environment(AppModel.self) private var model
    let person: Person
    @State private var editing: Interaction.ID?
    @State private var editingPersonID: Person.ID?
    @State private var draft = ""
    @State private var cancelling = false
    @State private var ignoredFocusLoss: Interaction.ID?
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
                        Menu {
                            ForEach(InteractionKind.allCases, id: \.self) { kind in
                                Button(kind.title) { model.setKind(kind, interaction: entry.id, person: person.id) }
                            }
                        } label: {
                            KindIcon(kind: entry.kind)
                        }
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .help("Correct history type")
                        .accessibilityLabel("\(entry.kind.title), change type")

                        VStack(alignment: .leading, spacing: 4) {
                            if editing == entry.id {
                                TextField("History entry", text: $draft, axis: .vertical)
                                    .textFieldStyle(.plain).font(.bodyText)
                                    .focused($textFocused, equals: entry.id)
                                    .onSubmit(save)
                                    .onKeyPress(.escape) {
                                        cancelling = true
                                        editing = nil
                                        editingPersonID = nil
                                        textFocused = nil
                                        return .handled
                                    }
                            } else {
                                Text(entry.text).font(.bodyText).foregroundStyle(Palette.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Text("\(entry.kind.title), \(DueText.date(entry.day, today: model.today, locale: Locale(identifier: "en_GB")))")
                                .font(.small).foregroundStyle(Palette.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background {
                        if index < person.history.count - 1 {
                            GeometryReader { geometry in
                                Rectangle().fill(Palette.line)
                                    .frame(width: 2, height: max(0, geometry.size.height - 17))
                                    .offset(x: 16, y: 17)
                            }
                        }
                    }
                    .contextMenu {
                        Button("Edit entry") { begin(entry) }
                        Button("Delete entry", role: .destructive) {
                            if editing == entry.id { cancel() }
                            model.delete(interaction: entry.id, person: person.id)
                        }
                    }
                }
            }
        }
        .onChange(of: person.id) { _, _ in
            save()
        }
        .onChange(of: textFocused) { old, new in
            if let ignoredFocusLoss, old == ignoredFocusLoss {
                self.ignoredFocusLoss = nil
                return
            }
            guard old != nil, old != new, editing != nil else { return }
            if cancelling {
                cancelling = false
                editing = nil
                editingPersonID = nil
            } else {
                save()
            }
        }
    }

    private func begin(_ entry: Interaction) {
        let previous = editing
        if previous != nil { save() }
        ignoredFocusLoss = previous == entry.id ? nil : previous
        cancelling = false
        editingPersonID = person.id
        editing = entry.id
        draft = entry.text
        textFocused = entry.id
    }

    private func save() {
        guard let id = editing, let personID = editingPersonID,
              var entry = model.library.person(personID)?.history.first(where: { $0.id == id }) else {
            editing = nil
            editingPersonID = nil
            ignoredFocusLoss = nil
            textFocused = nil
            return
        }
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        editing = nil
        editingPersonID = nil
        ignoredFocusLoss = nil
        textFocused = nil
        guard !value.isEmpty else { return }
        entry.text = value
        model.save(entry, person: personID)
    }

    private func cancel() {
        cancelling = true
        editing = nil
        editingPersonID = nil
        ignoredFocusLoss = nil
        textFocused = nil
    }
}
