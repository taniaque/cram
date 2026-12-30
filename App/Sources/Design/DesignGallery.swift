import CramCore
import SwiftUI

/// Every shared building block in one 900 x 760 view, for checking in screenshots. Made-up people only.
struct DesignGallery: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                section("Palette") { paletteSwatches }
                section("Group dots") { groupDots }
                section("Type") { typeSamplesView }
                section("People") { peopleCircles }
                section("Sidebar icons") { sidebarIcons }
                section("Interaction kinds") { kindIcons }
                section("Buttons") { buttons }
            }
            .padding(30)
            .frame(width: 900)
        }
        .frame(width: 900, height: 760)
        .background(Palette.background)
    }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.listHeading)
                .foregroundStyle(Palette.secondary)
            content()
        }
    }

    private let swatches: [(String, Color)] = [
        ("background", Palette.background), ("sidebar", Palette.sidebar), ("ink", Palette.ink),
        ("secondary", Palette.secondary), ("line", Palette.line), ("field", Palette.field),
        ("selection", Palette.selection), ("hover", Palette.hover), ("action", Palette.action),
        ("actionFill", Palette.actionFill), ("done", Palette.done), ("late", Palette.late),
        ("amber", Palette.amber), ("rose", Palette.rose), ("people", Palette.people),
    ]

    private var paletteSwatches: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))], spacing: 12) {
            ForEach(swatches, id: \.0) { name, colour in
                VStack(alignment: .leading, spacing: 4) {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(colour)
                        .frame(width: 100, height: 42)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.line))
                    Text(name).font(.tiny).foregroundStyle(Palette.secondary)
                }
            }
        }
    }

    private var groupDots: some View {
        HStack(spacing: 18) {
            ForEach(GroupColour.allCases, id: \.self) { colour in
                VStack(spacing: 4) {
                    Circle().fill(colour.dot).frame(width: 14, height: 14)
                    Text(colour.title).font(.tiny).foregroundStyle(Palette.secondary)
                }
            }
        }
    }

    private let typeSamples: [(String, Font)] = [
        ("pageTitle", .pageTitle), ("listTitle", .listTitle), ("sectionTitle", .sectionTitle),
        ("composerTitle", .composerTitle), ("bodyText", .bodyText), ("bodyStrong", .bodyStrong),
        ("note", .note), ("listHeading", .listHeading), ("small", .small), ("tiny", .tiny),
    ]

    private var typeSamplesView: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(typeSamples, id: \.0) { name, font in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text("Amina Okello").font(font).foregroundStyle(Palette.ink)
                    Text(name).font(.tiny).foregroundStyle(Palette.secondary)
                }
            }
        }
    }

    private let people: [(String, GroupColour?)] = [
        ("Amina Okello", .violet),
        ("Jonas Weber", .teal),
        ("Priya Raman", .coral),
        ("Tomás Silva", nil),
    ]

    private var peopleCircles: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 22) {
                ForEach(people, id: \.0) { name, colour in
                    VStack(spacing: 6) {
                        PersonCircle(initials: Initials.from(name), colour: colour, size: Metrics.circleLarge)
                        Text(name).font(.small).foregroundStyle(Palette.ink)
                    }
                }
            }
            HStack(spacing: 22) {
                ForEach(people, id: \.0) { name, colour in
                    HStack(spacing: 8) {
                        PersonCircle(initials: Initials.from(name), colour: colour, size: Metrics.circleSmall)
                        Text(name).font(.bodyText).foregroundStyle(Palette.ink)
                    }
                }
            }
        }
    }

    private var sidebarIcons: some View {
        HStack(spacing: 26) {
            iconBadge(AppIcon.today.symbol, colour: AppIcon.today.colour, label: "today")
            iconBadge(AppIcon.upcoming.symbol, colour: AppIcon.upcoming.colour, label: "upcoming")
            iconBadge(AppIcon.everyone.symbol, colour: AppIcon.everyone.colour, label: "everyone")
        }
    }

    private func iconBadge(_ symbol: String, colour: Color, label: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(colour)
                .frame(width: 34, height: 34)
            Text(label).font(.tiny).foregroundStyle(Palette.secondary)
        }
    }

    private var kindIcons: some View {
        HStack(spacing: 26) {
            ForEach(InteractionKind.allCases, id: \.self) { kind in
                VStack(spacing: 4) {
                    KindIcon(kind: kind)
                    Text(kind.title).font(.tiny).foregroundStyle(Palette.secondary)
                }
            }
        }
    }

    private var buttons: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                Button("Mark as done") {}
                    .buttonStyle(DoneButtonStyle())
                Button("Send email") {}
                    .buttonStyle(ActionButtonStyle())
                Button("Remind later") {}
                    .buttonStyle(PillButtonStyle())
            }
            HStack(spacing: 16) {
                Button("Disabled done") {}
                    .buttonStyle(DoneButtonStyle())
                    .disabled(true)
                Button("Disabled action") {}
                    .buttonStyle(ActionButtonStyle())
                    .disabled(true)
                Button("Disabled pill") {}
                    .buttonStyle(PillButtonStyle())
                    .disabled(true)
            }
        }
    }
}
