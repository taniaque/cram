import CramCore
import Observation
import SwiftUI

struct EditorRoute: Identifiable, Hashable {
    enum Destination: Hashable {
        case person(Person?)
        case group(PersonGroup?)
        case importPeople, quickLog
    }

    let destination: Destination
    let id = UUID()

    static func person(_ person: Person?) -> EditorRoute {
        EditorRoute(destination: .person(person))
    }

    static func group(_ group: PersonGroup?) -> EditorRoute {
        EditorRoute(destination: .group(group))
    }

    static var importPeople: EditorRoute { EditorRoute(destination: .importPeople) }
    static var quickLog: EditorRoute { EditorRoute(destination: .quickLog) }
}

@Observable
@MainActor
final class WindowState {
    var sheet: EditorRoute?
    var focusRequest: WindowFocus?
    var noteDrafts: [Person.ID: String] = [:]
}

struct ScreenCommands: Commands {
    let model: AppModel
    let window: WindowState

    var body: some Commands {
        CommandGroup(replacing: .newItems) {
            Button("New person") { window.sheet = .person(nil) }
                .keyboardShortcut("n", modifiers: .command)
            Button("New group") { window.sheet = .group(nil) }
            Button("Import…") { window.sheet = .importPeople }
            Button("Log a note") { window.sheet = .quickLog }
                .keyboardShortcut("l", modifiers: [.shift, .command])
        }
        CommandGroup(after: .pasteboard) {
            Button("Find someone") { window.focusRequest = .search }
                .keyboardShortcut("f", modifiers: .command)
        }
        CommandGroup(before: .toolbar) {
            Button("Today") { model.filter = .today }
                .keyboardShortcut("1", modifiers: .command)
            Button("Upcoming") { model.filter = .upcoming }
                .keyboardShortcut("2", modifiers: .command)
            Button("Everyone") { model.filter = .everyone }
                .keyboardShortcut("3", modifiers: .command)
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
            Button("Write a note") { window.focusRequest = .note }
                .keyboardShortcut("l", modifiers: .command)
                .disabled(model.selection == nil)
        }
    }

    private func setFollowUp(_ day: CalendarDay) {
        guard let id = model.selection else { return }
        model.setFollowUp(day, for: id)
    }
}
