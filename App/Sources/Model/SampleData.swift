import AlliesCore
import Foundation

enum SampleData {
    static let day = CalendarDay(year: 2026, month: 12, day: 30)!

    static let library: Library = {
        let funders = PersonGroup(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            name: "Funders", colour: .violet, order: 0, modified: date(daysAgo: 210)
        )
        let partners = PersonGroup(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            name: "Partners", colour: .teal, order: 1, modified: date(daysAgo: 210)
        )
        let friends = PersonGroup(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
            name: "Friends", colour: .coral, order: 2, modified: date(daysAgo: 210)
        )
        let sofieMaas = UUID(uuidString: "00000000-0000-0000-0000-000000000015")!
        var people = [
            person(
                "00000000-0000-0000-0000-000000000011", "Amina Okello",
                role: "Investment director", organisation: "Baobab Growth Fund",
                photo: SamplePortraits.amina,
                group: funders.id, followUpIn: -3,
                caresAbout: "Patient capital, strong governance and the resilience of local currencies.",
                promised: "Send the repayment figures and a note on the currency hedge.",
                family: [
                    FamilyMember(relation: .partner, name: "Tobias Okello"),
                    FamilyMember(
                        relation: .child, name: "Leo",
                        birthday: Birthday(day: 9, month: 1, year: 2025), note: "Loves trains"
                    ),
                ],
                history: [
                    (24, "Call. Likes the structure, worried about currency risk. Asked for repayment figures.", .call),
                    (96, "Met at a conference dinner. Offered to introduce her credit lead.", .meal),
                    (210, "Introduced by Jonas over email.", .email),
                ]
            ),
            person(
                "00000000-0000-0000-0000-000000000012", "Jonas Lindqvist",
                role: "Partner", organisation: "Norrsken Advisory",
                group: partners.id, followUpIn: 0,
                caresAbout: "Founders with a clear plan for sustainable growth across the Nordics.",
                promised: "Share the shortlist of founders interested in the Stockholm programme.",
                family: [FamilyMember(relation: .partner, personID: sofieMaas, name: "Sofie Maas")],
                history: [
                    (18, "Coffee. Compared notes on the founders we both met at the summit.", .meal),
                    (73, "Call. He is refining the investment committee paper.", .call),
                ]
            ),
            person(
                "00000000-0000-0000-0000-000000000013", "Mei Tanaka",
                role: "Head of sourcing", organisation: "Harbour Textiles",
                photo: SamplePortraits.mei,
                group: partners.id, followUpIn: 0,
                caresAbout: "Traceable materials and long-term relationships with mills.",
                promised: "Introduce her to the regenerative cotton cooperative.",
                birthday: Birthday(day: 30, month: 12, year: 1988),
                history: [
                    (12, "Lunch. Talked through the new supplier standards and her plans for Osaka.", .meal),
                    (61, "Video call. The mill visit went better than expected.", .call),
                    (240, "Met at a trade workshop and exchanged sample books.", .meeting),
                ]
            ),
            person(
                "00000000-0000-0000-0000-000000000014", "Rafael Costa",
                role: "Credit officer", organisation: "Banco Verde",
                photo: SamplePortraits.rafael,
                group: funders.id, followUpIn: 2,
                caresAbout: "Careful underwriting and lending that helps small farms thrive.",
                promised: "Send the updated cash-flow template in Portuguese.",
                history: [
                    (0, "Email. Sent the updated cash-flow template in Portuguese.", .email),
                    (8, "Call. Asked whether the repayment schedule changes during harvest.", .call),
                    (47, "Dinner with colleagues. Agreed to compare their credit checklist.", .meal),
                    (182, "Met at a rural finance roundtable. Offered to review our figures.", .meeting),
                ]
            ),
            person(
                sofieMaas.uuidString, "Sofie Maas",
                role: "Programme lead", organisation: "Delta Foundation",
                group: funders.id, followUpIn: 5,
                caresAbout: "Practical support for community organisations and measurable learning.",
                promised: "Send the evaluation from the pilot and suggest a time to debrief.",
                history: [
                    (6, "Email. Shared the pilot results and a thoughtful list of questions.", .email),
                    (39, "Workshop. Worked through how the next cohort should be chosen.", .meeting),
                    (300, "Call. Introduced the programme and asked about our research plans.", .call),
                ]
            ),
            person(
                "00000000-0000-0000-0000-000000000016", "Daniel Mensah",
                role: "Researcher", organisation: "Accra Policy Lab",
                group: friends.id, followUpIn: nil,
                caresAbout: "Open research and evidence that reflects the people it describes.",
                promised: "Read his paper on informal markets and send comments.",
                history: [
                    (128, "Met for lunch near the lab. Talked about the new archive.", .meal),
                    (365, "Email. Sent his reading list and invited me to a seminar.", .email),
                ]
            ),
            person(
                "00000000-0000-0000-0000-000000000017", "Priti Sharma",
                role: "Founder", organisation: "Kheti Finance",
                group: friends.id, followUpIn: nil,
                caresAbout: "Simple financial tools for farmers and the stories behind the numbers.",
                promised: "Make an introduction to Amina once the pilot is ready.",
                history: [
                    (190, "Met at a founder dinner. She described the next stage of the pilot.", .meal),
                    (400, "Call after her talk. Compared notes on lending to small producers.", .call),
                ]
            ),
            person(
                "00000000-0000-0000-0000-000000000018", "Grace Nakato",
                role: "Anthropologist", organisation: "Makerere Survey Lab",
                photo: SamplePortraits.grace,
                group: friends.id, followUpIn: nil,
                caresAbout: "How market stalls really work, from the people who run them.",
                promised: "",
                history: [
                    (365, "Long lunch after her seminar. She wants to compare notes on Kampala's markets.", .meal),
                ]
            ),
        ]
        people[0].metThrough = PersonLink(personID: people[1].id, name: people[1].name)
        var library = Library(people: people, groups: [funders, partners, friends])
        // One entry that stands on both pages, Jonas's and Mei's.
        library.log(
            note: "Introduced Jonas to Mei Tanaka, who looks for buyers in the Nordics.", for: people[1].id,
            today: day.adding(days: -155), ignoreFollowUp: true, introduced: [people[2].id], now: date(daysAgo: 155)
        )
        return library
    }()

    private static func person(
        _ uuid: String, _ name: String, role: String, organisation: String, photo: Data? = nil,
        group: PersonGroup.ID, followUpIn days: Int?, caresAbout: String, promised: String,
        birthday: Birthday? = nil, family: [FamilyMember] = [],
        history: [(daysAgo: Int, text: String, kind: InteractionKind)]
    ) -> Person {
        let entries = history.map { entry in
            Interaction(
                day: day.adding(days: -entry.daysAgo), text: entry.text, kind: entry.kind,
                kindIsChosen: false, created: date(daysAgo: entry.daysAgo)
            )
        }
        return Person(
            id: UUID(uuidString: uuid)!, name: name, role: role, organisation: organisation,
            birthday: birthday, photo: photo, groupID: group, followUp: days.map { day.adding(days: $0) },
            caresAbout: caresAbout, promised: promised, family: family, history: entries,
            created: date(daysAgo: (history.last?.daysAgo ?? 0) + 1),
            modified: date(daysAgo: history.first?.daysAgo ?? 0)
        )
    }

    private static func date(daysAgo: Int) -> Date {
        day.adding(days: -daysAgo).date(hour: 12, in: TimeZone(identifier: "UTC")!)
    }
}
