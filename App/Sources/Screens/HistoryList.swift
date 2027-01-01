import AlliesCore
import SwiftUI

struct HistoryList: View {
    @Environment(AppModel.self) private var model
    let person: Person

    private var sections: [HistorySection] {
        HistoryGrouping.sections(person.history, today: model.today)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("History").font(.sectionTitle).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            if person.history.isEmpty {
                Text("Your first note will appear here.").font(.bodyText).foregroundStyle(Palette.secondary)
            }
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                    if let year = section.year {
                        Text(String(year)).font(.listHeading).foregroundStyle(Palette.secondary)
                            .padding(.top, 8).padding(.bottom, 10)
                            .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(Array(section.entries.enumerated()), id: \.element.id) { index, entry in
                        HistoryRow(entry: entry, person: person,
                                   connectsToNext: index < section.entries.count - 1)
                    }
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
    @State private var pickingDate = false
    @State private var hoveringDate = false
    @FocusState private var textFocused: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Menu {
                Picker("Type", selection: Binding(
                    get: { entry.kind },
                    set: { model.setKind($0, interaction: entry.id, person: person.id) }
                )) {
                    ForEach(InteractionKind.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                KindIcon(kind: entry.kind)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Change the type")
            .accessibilityLabel("\(entry.kind.title), change type")

            VStack(alignment: .leading, spacing: 4) {
                if editing {
                    TextField("History entry", text: $draft, axis: .vertical)
                        .textFieldStyle(.plain).font(.bodyText)
                        .focused($textFocused)
                        .onSubmit(save)
                        .onKeyPress(.escape) {
                            cancel()
                            return .handled
                        }
                } else {
                    EditableText(value: entry.text) { begin() }
                    if !entry.introduced.isEmpty {
                        LinkedNames(lead: "Introduced to", links: entry.introduced).font(.small)
                    }
                }
                Button { pickingDate = true } label: {
                    Text("\(entry.kind.title), \(date)\(entry.noReply ? ", no reply" : "")")
                        .font(.small)
                        .foregroundStyle(hoveringDate ? Palette.action : Palette.secondary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hoveringDate = $0 }
                .help("Change the date")
                .accessibilityLabel("\(entry.kind.title), \(date)\(entry.noReply ? ", no reply" : ""), change the date")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 5)
            .padding(.bottom, 18)
        }
        .background(alignment: .topLeading) {
            if connectsToNext {
                // Runs from this icon's centre to the next one's, so the circles read as joined.
                Rectangle().fill(Palette.line).frame(width: 2).offset(x: 16, y: 17)
            }
        }
        .popover(isPresented: $pickingDate, arrowEdge: .bottom) {
            DayCalendar(title: "Date", day: entry.day, pastOnly: true) { day in
                guard var current = model.library.person(person.id)?.history.first(where: { $0.id == entry.id })
                else { return }
                current.day = day
                model.save(current, person: person.id)
            }
        }
        .contextMenu {
            Button("Edit entry") { begin() }
            Button(entry.noReply ? "They replied" : "No reply") {
                model.setNoReply(!entry.noReply, interaction: entry.id, person: person.id)
            }
            Button(deleteTitle, role: .destructive) {
                model.delete(interaction: entry.id, person: person.id)
            }
        }
        .accessibilityActions {
            Button("Edit entry") { begin() }
            Button(entry.noReply ? "They replied" : "No reply") {
                model.setNoReply(!entry.noReply, interaction: entry.id, person: person.id)
            }
            Button(deleteTitle, role: .destructive) {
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
        .onReceive(NotificationCenter.default.publisher(for: .alliesWillQuit)) { _ in save() }
    }

    private func begin() {
        draft = entry.text
        editing = true
        textFocused = true
    }

    private var deleteTitle: String {
        entry.introduced.isEmpty ? "Delete entry" : "Delete entry from every page"
    }

    private var date: String {
        DueText.date(entry.day, today: model.today)
    }

    private func cancel() {
        draft = entry.text
        editing = false
        textFocused = false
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
