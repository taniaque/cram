import CramCore
import SwiftUI

enum EditorRoute: Hashable, Identifiable {
    case person(Person?)
    case group(PersonGroup?)
    case importPeople, quickLog
    var id: String { "editor" }
}

struct EditorSheets: View {
    @Binding var route: EditorRoute?

    var body: some View {
        EmptyView()
        .frame(minWidth: 480, minHeight: 360)
        .sheet(item: $route) { route in
            switch route {
            case .person(let person): PersonEditor(person: person)
            case .group(let group): GroupEditor(group: group)
            case .importPeople: ImportFlow()
            case .quickLog: QuickLog()
            }
        }
    }
}

enum ScreenAction: String {
    case newPerson, newGroup, importPeople, quickLog, find, clearSearch, focusNote
}

enum ScreenActions {
    static let name = Notification.Name("cram.screenAction")
    static func send(_ action: ScreenAction) {
        NotificationCenter.default.post(name: name, object: action.rawValue)
    }
}

struct ScreenCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItems) {
            Button("New person") { ScreenActions.send(.newPerson) }.keyboardShortcut("n", modifiers: .command)
            Button("New group") { ScreenActions.send(.newGroup) }
            Button("Import…") { ScreenActions.send(.importPeople) }.keyboardShortcut("i", modifiers: .command)
            Button("Log a note") { ScreenActions.send(.quickLog) }.keyboardShortcut("l", modifiers: [.shift, .command])
        }
        CommandMenu("People") {
            Button("Got in touch") {
                if let id = model.selection { model.gotInTouch(id) }
            }
            .keyboardShortcut("d", modifiers: .command)
            .disabled(model.selection == nil)
            Button("In a week") { setFollowUp(model.today.adding(days: 7)) }
            Button("In a month") { setFollowUp(model.today.adding(months: 1)) }
            Button("In 3 months") { setFollowUp(model.today.adding(months: 3)) }
            Divider()
            Button("Today") { model.filter = .today }.keyboardShortcut("1", modifiers: .command)
            Button("Upcoming") { model.filter = .upcoming }.keyboardShortcut("2", modifiers: .command)
            Button("Everyone") { model.filter = .everyone }.keyboardShortcut("3", modifiers: .command)
        }
        CommandMenu("View") {
            Button("Find someone") { ScreenActions.send(.find) }.keyboardShortcut("f", modifiers: .command)
            Button("Clear Search") { ScreenActions.send(.clearSearch) }.keyboardShortcut(.escape, modifiers: [])
            Button("Edit Note") {
                ScreenActions.send(.focusNote)
            }
            .keyboardShortcut("l", modifiers: .command)
            .disabled(model.selection == nil)
        }
        CommandGroup(replacing: .undoRedo) {
            Button("Undo \(model.undoManager?.undoActionName ?? "")") { model.undoManager?.undo() }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(model.undoManager?.canUndo != true)
        }
    }

    private func setFollowUp(_ day: CalendarDay) {
        guard let id = model.selection else { return }
        model.setFollowUp(day, for: id)
    }
}
