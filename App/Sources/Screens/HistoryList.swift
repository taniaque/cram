import CramCore
import SwiftUI

struct HistoryList: View {
    @Environment(AppModel.self) private var model
    let person: Person

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("History").font(.sectionTitle).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            if person.history.isEmpty {
                Text("Your first note will appear here.").font(.bodyText).foregroundStyle(Palette.secondary)
            }
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(person.history.enumerated()), id: \.element.id) { index, entry in
                    HistoryRow(entry: entry, person: person, connectsToNext: index < person.history.count - 1)
                }
            }
        }
    }
}

private struct HistoryRow: View {
    @Environment(AppModel.self) private var model
    let entry: Interaction
    let person: Person
    let connectsToNext: Bool
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var textFocused: Bool

    var body: some View {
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
                if editing {
                    TextField("History entry", text: $draft, axis: .vertical)
                        .textFieldStyle(.plain).font(.bodyText)
                        .focused($textFocused)
                        .onSubmit(save)
                        .onKeyPress(.escape) {
                            editing = false
                            textFocused = false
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
        .background(alignment: .topLeading) {
            if connectsToNext {
                // Runs from this icon's centre to the next one's, so the circles read as joined.
                Rectangle().fill(Palette.line).frame(width: 2).offset(x: 16, y: 17)
            }
        }
        .contextMenu {
            Button("Edit entry") { begin() }
            Button("Delete entry", role: .destructive) {
                model.delete(interaction: entry.id, person: person.id)
            }
        }
        .accessibilityActions {
            Button("Edit entry") { begin() }
            Button("Delete entry", role: .destructive) {
                model.delete(interaction: entry.id, person: person.id)
            }
        }
        .onChange(of: textFocused) { old, new in
            guard old, !new, editing else { return }
            save()
        }
        .onDisappear {
            if editing { save() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .cramWillQuit)) { _ in save() }
    }

    private func begin() {
        draft = entry.text
        editing = true
        textFocused = true
    }

    private func save() {
        guard editing else { return }
        editing = false
        textFocused = false
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, let saved = model.library.person(person.id),
              var current = saved.history.first(where: { $0.id == entry.id }) else { return }
        current.text = value
        model.save(current, person: person.id)
    }
}
