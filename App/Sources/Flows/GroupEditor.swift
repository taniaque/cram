import CramCore
import SwiftUI

struct GroupEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var draft: PersonGroup
    private let original: PersonGroup?
    @State private var needsColour = false
    @State private var showingDiscard = false
    @FocusState private var nameFocused: Bool
    @FocusState private var focusedColour: GroupColour?

    init(group: PersonGroup?) {
        isNew = group == nil
        if let group {
            _draft = State(initialValue: group)
            original = group
        } else {
            _draft = State(initialValue: PersonGroup(name: "", colour: .violet))
            original = nil
            needsColour = true
        }
    }

    private let isNew: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") { cancel() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.ink)
                Spacer()
                Text(isNew ? "New group" : "Edit group")
                    .font(.composerTitle)
                Spacer()
                Button("Save") { save() }
                    .buttonStyle(DoneButtonStyle())
                    .disabled(trimmedName.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            Divider()
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Name").font(.small).foregroundStyle(Palette.secondary)
                    TextField("Group name", text: $draft.name)
                        .textFieldStyle(.plain)
                        .frame(maxWidth: .infinity)
                        .font(.bodyText)
                        .foregroundStyle(Palette.ink)
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .onSubmit(save)
                        .accessibilityLabel("Name")
                }
                VStack(alignment: .leading, spacing: 14) {
                    Text("Colour").font(.small).foregroundStyle(Palette.secondary)
                    HStack(spacing: 8) {
                        ForEach(GroupColour.allCases, id: \.self) { colour in
                            colourButton(colour)
                        }
                    }
                }
            }
            .padding(24)
            Spacer()
        }
        .frame(width: 360)
        .background(Palette.background)
        .onAppear {
            if needsColour {
                let used = Set(model.library.groups.map(\.colour))
                draft.colour = GroupColour.allCases.first { !used.contains($0) } ?? .violet
                let highest = model.library.groups.map(\.order).max() ?? -1
                draft.order = highest == Int.max ? highest : highest + 1
                needsColour = false
            }
            nameFocused = true
        }
        .onExitCommand { cancel() }
        .confirmationDialog("Discard your changes?", isPresented: $showingDiscard, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        }
    }

    private func colourButton(_ colour: GroupColour) -> some View {
        let chosen = colour == draft.colour
        return Button { draft.colour = colour } label: {
            ZStack {
                Circle().fill(colour.dot).frame(width: 26, height: 26)
                if chosen {
                    Circle().strokeBorder(Palette.ink, lineWidth: 1.5).frame(width: 32, height: 32)
                    Image(systemName: "checkmark")
                        .font(.system(size: Metrics.circleSmall * 0.42, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 32, height: 32)
            .contentShape(Rectangle())
            .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($focusedColour, equals: colour)
        .onKeyPress(.leftArrow) { move(-1); return .handled }
        .onKeyPress(.upArrow) { move(-1); return .handled }
        .onKeyPress(.rightArrow) { move(1); return .handled }
        .onKeyPress(.downArrow) { move(1); return .handled }
        .accessibilityLabel(colour.title)
        .accessibilityValue(chosen ? "Chosen" : "Not chosen")
    }

    private func move(_ amount: Int) {
        let colours = GroupColour.allCases
        guard let index = colours.firstIndex(of: focusedColour ?? draft.colour) else { return }
        let next = max(0, min(colours.count - 1, index + amount))
        draft.colour = colours[next]
        focusedColour = draft.colour
    }

    private var trimmedName: String {
        draft.name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        draft.name = trimmedName
        guard model.save(draft) else { return }
        dismiss()
    }

    private func cancel() {
        let changed = if let original {
            !trimmedName.isEmpty && (trimmedName != original.name || draft.colour != original.colour)
        } else {
            !trimmedName.isEmpty
        }
        if changed { showingDiscard = true } else { dismiss() }
    }
}
