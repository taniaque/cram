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
                Text(isNew ? "New group" : "Group")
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
                    .onMoveCommand { direction in
                        switch direction {
                        case .left, .up: move(-1)
                        case .right, .down: move(1)
                        default: break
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
                draft.order = model.library.groups.count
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
        }
        .buttonStyle(.plain)
        .focusable()
        .onKeyPress(.leftArrow) { move(-1); return .handled }
        .onKeyPress(.upArrow) { move(-1); return .handled }
        .onKeyPress(.rightArrow) { move(1); return .handled }
        .onKeyPress(.downArrow) { move(1); return .handled }
        .accessibilityLabel(colour.title)
        .accessibilityValue(chosen ? "Chosen" : "Not chosen")
    }

    private func move(_ amount: Int) {
        let colours = GroupColour.allCases
        guard let index = colours.firstIndex(of: draft.colour) else { return }
        draft.colour = colours[max(0, min(colours.count - 1, index + amount))]
    }

    private var trimmedName: String {
        draft.name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        draft.name = trimmedName
        model.save(draft)
        dismiss()
    }

    private func cancel() {
        if let original {
            if draft.name != original.name || draft.colour != original.colour { showingDiscard = true } else { dismiss() }
        } else if !draft.name.isEmpty {
            showingDiscard = true
        } else {
            dismiss()
        }
    }
}
