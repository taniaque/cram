import AppKit
import CramCore
import SwiftUI

/// Shows every main screen in a real window, one after the other, and prints the number of each
/// window. The build script takes the pictures, so they show what the owner sees.
enum Snapshots {
    static func takeIfRequested() async {
        guard CommandLine.arguments.contains("--snapshots") else { return }
        if CommandLine.arguments.contains("--store") { await StorePictures.show(); exit(0) }
        let large = NSSize(width: 1180, height: 760)
        let tall = NSSize(width: 1180, height: 1240)
        let cases: [(name: String, size: NSSize, view: @MainActor () -> AnyView)] = [
            ("today", tall, { SnapshotContent.mode(.today) }),
            ("today-open", tall, { SnapshotContent.mode(.todayOpen) }),
            ("today-card", large, { SnapshotContent.mode(.todayCard) }),
            ("today-done", large, { SnapshotContent.mode(.todayDone) }),
            ("today-page", large, { SnapshotContent.mode(.todayPage) }),
            ("person-late", large, { SnapshotContent.mode(.person) }),
            ("composing", large, { SnapshotContent.mode(.composing) }),
            ("introducing", large, { SnapshotContent.mode(.introducing) }),
            ("introduced-by", tall, { SnapshotContent.mode(.introducedBy) }),
            ("introduced", tall, { SnapshotContent.mode(.introduced) }),
            ("everyone", large, { SnapshotContent.mode(.everyone) }),
            ("everyone-due", large, { SnapshotContent.mode(.everyoneDue) }),
            ("no-reply", large, { SnapshotContent.mode(.noReply) }),
            ("not-suggested", large, { SnapshotContent.mode(.notSuggested) }),
            ("search", large, { SnapshotContent.mode(.search) }),
            ("search-notes", large, { SnapshotContent.mode(.searchNotes) }),
            ("many-late", large, { SnapshotContent.mode(.manyLate) }),
            ("empty", large, { SnapshotContent.mode(.empty) }),
            ("first-day", large, { SnapshotContent.mode(.firstDay) }),
            ("caught-up", large, { SnapshotContent.mode(.caughtUp) }),
            ("long-list", large, { SnapshotContent.mode(.longList) }),
            ("notice", large, { SnapshotContent.mode(.notice) }),
            ("narrow", NSSize(width: 960, height: 600), { SnapshotContent.mode(.person) }),
            ("import", NSSize(width: 640, height: 560), { SnapshotContent.sheet { _ in ImportFlow.sample() } }),
            ("person-editor", NSSize(width: 480, height: 700), { SnapshotContent.sheet { PersonEditor(person: $0) } }),
            ("family-editor", NSSize(width: 340, height: 560), { SnapshotContent.sheet { person in
                // The sample library always has Amina, with Leo on her record.
                let amina = person!
                let family = FamilyIndex(people: SampleData.library.people).entries(for: amina.id)
                let entry = family.first { $0.name == "Leo" }
                return FamilyEditor(
                    page: amina, entry: entry, draft: .constant(FamilyDraft(entry: entry, page: amina)),
                    impossibleDate: .constant(false),
                    onSave: {}, onRemove: {}, onCancel: {}
                )
            } }),
            ("met-through-editor", NSSize(width: 340, height: 180), { SnapshotContent.sheet { person in
                MetThroughEditor(
                    page: person!, name: .constant("Jonas Lindqvist"), linkedID: .constant(person?.metThrough?.personID),
                    onSave: {}, onRemove: {}, onCancel: {}
                )
            } }),
            ("group-editor", NSSize(width: 360, height: 250), { SnapshotContent.sheet { _ in GroupEditor(group: nil) } }),
            ("quick-log", NSSize(width: 520, height: 460), { SnapshotContent.sheet { _ in QuickLog() } }),
            ("quick-note", NSSize(width: 520, height: 460), {
                SnapshotContent.sheet(quickPerson: "Mei Tanaka", quickNote: "Call about the spring order. Follow up in 3 weeks") { _ in QuickLog() }
            }),
            ("rhythm", large, { SnapshotContent.mode(.notice, selecting: "Jonas Lindqvist") }),
            ("settings", NSSize(width: 460, height: 600), { SnapshotContent.sheet { _ in SettingsView() } }),
            ("from-assistants", NSSize(width: 640, height: 560), { SnapshotContent.assistantReview(empty: false) }),
            ("from-assistants-empty", NSSize(width: 640, height: 560), { SnapshotContent.assistantReview(empty: true) }),
            ("settings-assistants", NSSize(width: 460, height: 600), { SnapshotContent.settingsAssistants() }),
            ("today-assistants", large, { SnapshotContent.mainWithAssistants() }),
            ("gallery", large, { AnyView(DesignGallery()) }),
        ]
        for item in cases {
            for (appearanceName, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                let window = SnapshotWindow(size: item.size, view: item.view(), isSheet: item.size.width < 900)
                window.appearance = NSAppearance(named: appearance)
                NSApp.activate()
                window.makeKeyAndOrderFront(nil)
                await pause(700)
                report("window \(window.windowNumber) \(item.name)-\(appearanceName)")
                // Long enough for the script to take the picture.
                await pause(900)
                window.close()
            }
        }
        report("done")
        // Not `terminate`: called from a task, it would wait for a save that cannot start before it returns.
        exit(0)
    }

    /// Written at once, so the log shows how far a run came even when it had to be stopped.
    static func report(_ line: String) {
        FileHandle.standardOutput.write(Data("\(line)\n".utf8))
    }

    static func pause(_ milliseconds: Int) async {
        try? await Task.sleep(for: .milliseconds(milliseconds))
    }
}

enum SnapshotMode {
    case today, todayOpen, todayCard, todayDone, todayPage, person, composing, introducing, introducedBy, introduced,
         everyone, everyoneDue, noReply, notSuggested, search, searchNotes, manyLate, empty, firstDay, caughtUp, longList, notice
}

enum SnapshotContent {
    /// The sample people. Amina's portrait goes the way of a photo from Contacts, so the pictures
    /// prove that way too: were it broken, her initials would stand there.
    @MainActor
    private static let sample: Library = {
        var library = SampleData.library
        guard var amina = library.people.first(where: { $0.name == "Amina Okello" }) else { return library }
        amina.photo = amina.photo.flatMap { NSImage(data: $0)?.tiffRepresentation }.flatMap(PhotoData.square)
        // A second later, so that a circle drawn before keeps no older picture.
        library.put(amina, now: amina.modified.addingTimeInterval(1))
        let fixed = Date(timeIntervalSince1970: 1_800_000_000)
        for (name, title) in [("Jonas Lindqvist", "Every 3 months"), ("Amina Okello", "Every 6 weeks")] {
            guard let person = library.people.first(where: { $0.name == name }),
                  let rhythm = Rhythm.choices.first(where: { $0.title == title }) else { continue }
            library.setRhythm(rhythm, for: person.id, now: fixed)
        }
        return library
    }()

    @MainActor
    static func sheet(quickPerson: String? = nil, quickNote: String = "", _ content: (Person?) -> some View) -> AnyView {
        let model = AppModel(library: sample, saver: nil, today: { SampleData.day })
        let state = WindowState(keepsDrafts: false)
        let person = model.library.people.first { $0.name == "Amina Okello" }
        if let quickPerson, let chosen = model.library.people.first(where: { $0.name == quickPerson }) {
            state.quickLogDraft.personID = chosen.id
            state.quickLogDraft.personText = chosen.name
            state.quickLogDraft.note = quickNote
        }
        return AnyView(content(person).environment(model).environment(state))
    }

    /// Today with the line at the bottom of the sidebar.
    @MainActor
    static func mainWithAssistants() -> AnyView {
        let model = AppModel(library: sample, saver: nil, today: { SampleData.day })
        seedAssistants(into: model)
        return AnyView(MainWindowView()
            .environment(model)
            .environment(WindowState(keepsDrafts: false)))
    }

    /// The review sheet, with three waiting pictures and three changes from Claude on the sample people.
    @MainActor
    static func assistantReview(empty: Bool) -> AnyView {
        let model = AppModel(library: sample, saver: nil, today: { SampleData.day })
        if !empty { seedAssistants(into: model) }
        return AnyView(AssistantReview()
            .environment(model)
            .environment(WindowState(keepsDrafts: false)))
    }

    /// Settings with assistants on and Claude allowed, scrolled to the section.
    @MainActor
    static func settingsAssistants() -> AnyView {
        let model = AppModel(library: sample, saver: nil, today: { SampleData.day })
        model.assistantsEnabled = true
        model.allowAssistant("Claude")
        seedAssistants(into: model)
        let state = WindowState(keepsDrafts: false)
        return AnyView(SettingsView(scrollToAssistants: true)
            .environment(model)
            .environment(state))
    }

    /// Three pictures from the sample portraits and three changes, all from Claude.
    @MainActor
    private static func seedAssistants(into model: AppModel) {
        let fixed = Date(timeIntervalSince1970: 1_800_000_000)
        let people = model.library.people
        guard let jonas = people.first(where: { $0.name == "Jonas Lindqvist" }),
              let mei = people.first(where: { $0.name == "Mei Tanaka" }),
              let amina = people.first(where: { $0.name == "Amina Okello" }),
              let priti = people.first(where: { $0.name == "Priti Sharma" }),
              let grace = people.first(where: { $0.name == "Grace Nakato" })
        else { return }
        model.seedSnapshotAssistants(
            pictures: [
                (jonas.id, SamplePortraits.rafael, "https://norrsken.example/team/jonas.jpg"),
                (priti.id, SamplePortraits.mei, "https://kheti.example/about/priti.jpg"),
                (grace.id, SamplePortraits.amina, "https://surveylab.example/grace.jpg"),
            ],
            changes: [
                (amina.id, .added),
                (jonas.id, .note(jonas.history.first?.id ?? UUID(), followUp: nil)),
                (mei.id, .followUp(.init(before: mei.followUp, after: SampleData.day.adding(days: 14)))),
            ],
            made: fixed)
    }

    /// Something the owner does once the window is on screen.
    private static func after(_ action: @escaping @MainActor () -> Void) {
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            action()
        }
    }

    @MainActor
    static func mode(_ mode: SnapshotMode, selecting name: String? = nil, searching words: String = "growth") -> AnyView {
        let state = WindowState(keepsDrafts: false)
        let model = AppModel(library: sample, saver: nil, today: { SampleData.day })
        let amina = model.library.people.first(where: { $0.name == "Amina Okello" })?.id
        switch mode {
        case .today, .todayOpen, .todayCard, .todayDone, .todayPage, .caughtUp:
            break
        case .person, .composing, .introducing, .introducedBy, .introduced, .everyone, .everyoneDue, .noReply,
             .notSuggested, .search, .searchNotes, .notice:
            model.filter = .everyone
            model.selection = amina
        case .manyLate:
            var library = sample
            let fixed = Date(timeIntervalSince1970: 1_800_000_000)
            // By name, so that every run gives the same picture.
            for (index, person) in library.people.sorted(by: { $0.name < $1.name }).enumerated() {
                library.setFollowUp(SampleData.day.adding(days: -3 * (index + 1)), for: person.id, now: fixed)
            }
            let late = AppModel(library: library, saver: nil, today: { SampleData.day })
            late.selection = library.people.first?.id
            after { state.catchUpOpen = true }
            return AnyView(MainWindowView().environment(late).environment(state))
        case .empty:
            let empty = AppModel(library: Library(), saver: nil, today: { SampleData.day })
            return AnyView(TodayWelcome()
                .environment(empty)
                .environment(state)
                .frame(maxWidth: Metrics.dayWidth)
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Palette.background))
        case .firstDay:
            // No birthdays here, so all five are new suggestions on their first day.
            let names = ["Amina Okello", "Jonas Lindqvist", "Rafael Costa", "Daniel Mensah", "Priti Sharma"]
            let created = SampleData.day.date(hour: 12)
            let people = names.compactMap { name in
                SampleData.library.people.first(where: { $0.name == name }).map { person in
                    Person(
                        id: person.id, name: person.name, role: person.role,
                        organisation: person.organisation, emails: person.emails, phones: person.phones,
                        linkedIn: person.linkedIn, birthday: person.birthday, photo: person.photo,
                        groupID: person.groupID, tags: person.tags, rhythm: nil,
                        isQuiet: person.isQuiet, isPrivate: person.isPrivate,
                        caresAbout: person.caresAbout, promised: person.promised, family: [],
                        metThrough: person.metThrough, history: [], created: created, modified: created
                    )
                }
            }
            let firstDay = AppModel(
                library: Library(people: people, groups: SampleData.library.groups),
                saver: nil, today: { SampleData.day }
            )
            return AnyView(MainWindowView().environment(firstDay).environment(state))
        case .longList:
            break
        }
        if let name { model.selection = model.library.people.first { $0.name == name }?.id }
        if mode == .everyoneDue {
            model.filter = .due
        } else if mode == .noReply, let sofie = model.library.people.first(where: { $0.name == "Sofie Maas" }),
                  let entry = sofie.lastInteraction {
            var library = sample
            library.setNoReply(true, interaction: entry.id, for: sofie.id, now: Date(timeIntervalSince1970: 1_800_000_000))
            let noReply = AppModel(library: library, saver: nil, today: { SampleData.day })
            noReply.filter = .noReply
            noReply.selection = sofie.id
            return AnyView(MainWindowView().environment(noReply).environment(state))
        } else if mode == .search {
            model.search = "ba"
        } else if mode == .searchNotes {
            model.search = words
        }
        if mode == .todayOpen, let amina {
            model.openInToday = amina
            state.noteDrafts[amina] = "Coffee, wants the term sheet. Follow up in 2 weeks"
        }
        if mode == .todayCard {
            state.cardInSnapshot = model.library.people.first { $0.name == "Mei Tanaka" }?.id
        }
        if mode == .todayPage, let amina {
            model.pageInToday = amina
        }
        if mode == .todayDone {
            var library = sample
            let fixed = Date(timeIntervalSince1970: 1_800_000_000)
            for person in library.people {
                library.setFollowUp(SampleData.day.adding(days: 30), for: person.id, now: fixed)
            }
            if let amina, let jonas = library.people.first(where: { $0.name == "Jonas Lindqvist" })?.id {
                library.log("Call. Likes the structure, worried about currency risk.", for: amina,
                            today: SampleData.day, followUp: nil, kind: .call, now: fixed)
                library.log("Coffee. Compared notes on the founders we both met at the summit.", for: jonas,
                            today: SampleData.day, followUp: nil, kind: .meal, now: fixed)
            }
            if let mei = library.people.first(where: { $0.name == "Mei Tanaka" })?.id {
                library.log("Call. Wished her a happy birthday.", for: mei,
                            today: SampleData.day, followUp: nil, kind: .call, now: fixed)
            }
            let done = AppModel(library: library, saver: nil, today: { SampleData.day })
            return AnyView(MainWindowView().environment(done).environment(state))
        }
        if mode == .longList {
            let people = (1...500).map { Person(name: "Person \(String(format: "%03d", $0)) Example", organisation: "Example Ltd") }
            let long = AppModel(library: Library(people: people, groups: []), saver: nil, today: { SampleData.day })
            long.filter = .everyone
            after { long.selection = people[399].id }
            return AnyView(MainWindowView().environment(long).environment(state))
        }
        if mode == .caughtUp {
            var library = sample
            let fixed = Date(timeIntervalSince1970: 1_800_000_000)
            for person in library.people {
                library.setFollowUp(SampleData.day.adding(days: 30), for: person.id, now: fixed)
            }
            let caughtUp = AppModel(library: library, saver: nil, today: { SampleData.day })
            return AnyView(MainWindowView().environment(caughtUp).environment(state))
        }
        if mode == .notSuggested, let daniel = model.library.people.first(where: { $0.name == "Daniel Mensah" })?.id {
            after {
                model.setQuiet(true, for: daniel)
                model.selection = daniel
            }
        }
        if mode == .notice, let id = model.selection {
            after { model.gotInTouch(id) }
        }
        if mode == .introducing, let id = model.selection {
            state.noteDrafts[id] = "Coffee. Introduced her to Rafael about the harvest loans. Follow up in 2 weeks"
        }
        if mode == .introducedBy, let mei = model.library.people.first(where: { $0.name == "Mei Tanaka" })?.id {
            model.selection = mei
            state.noteDrafts[mei] = "Lunch at the harbour. Jonas introduced us"
        }
        if mode == .introduced {
            model.selection = model.library.people.first { $0.name == "Jonas Lindqvist" }?.id
        }
        if mode == .composing, let id = model.selection {
            state.noteDrafts[id] = "Coffee, wants the term sheet. Follow up in 2 weeks"
        }
        return AnyView(MainWindowView().environment(model).environment(state))
    }
}

class SnapshotWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    override var canBecomeKey: Bool { true }

    init(size: NSSize, view: AnyView, isSheet: Bool) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: isSheet ? [.borderless] : [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        contentView = NSHostingView(rootView: view.ignoresSafeArea(.container, edges: .top))
        setContentSize(size)
    }
}
