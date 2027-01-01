import AlliesCore
import SwiftUI

/// Every shared building block in one 900 x 760 view, for checking in screenshots. Made-up people only.
struct DesignGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 20) {
                    section("Palette") { paletteSwatches }
                    section("Type") { typeSamplesView }
                    section("Metrics") { metricsView }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)

                VStack(alignment: .leading, spacing: 20) {
                    section("Group dots and fills") { groupDots }
                    section("People") { peopleCircles }
                    section("Sidebar icons") { sidebarIcons }
                    section("Interaction kinds") { kindIcons }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            section("Buttons") { buttons }
        }
        .padding(30)
        .frame(width: 900, height: 760, alignment: .topLeading)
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
        ("actionFill", Palette.actionFill), ("done", Palette.done), ("problem", Palette.problem),
        ("amber", Palette.amber), ("rose", Palette.rose), ("people", Palette.people),
    ]

    private var paletteSwatches: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
            ForEach(swatches, id: \.0) { name, colour in
                VStack(alignment: .leading, spacing: 2) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(colour)
                        .frame(height: 30)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Palette.line))
                    Text(name).font(.tiny).foregroundStyle(Palette.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
    }

    private var groupDots: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 6) {
            ForEach(GroupColour.allCases, id: \.self) { colour in
                HStack(spacing: 6) {
                    Circle().fill(colour.dot).frame(width: 14, height: 14)
                    Circle().fill(colour.fill).frame(width: 14, height: 14)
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
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 2) {
            ForEach(typeSamples, id: \.0) { name, font in
                HStack(spacing: 6) {
                    Text(name).font(.tiny).foregroundStyle(Palette.secondary)
                        .frame(width: 76, alignment: .leading)
                    Text("Amina Okello").font(font).foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
    }

    private let metricSamples: [(String, String)] = [
        ("sidebarWidth", "\(Metrics.sidebarWidth)"), ("listWidth", "\(Metrics.listWidth)"),
        ("readingWidth", "\(Metrics.readingWidth)"), ("rowRadius", "\(Metrics.rowRadius)"),
        ("fieldRadius", "\(Metrics.fieldRadius)"), ("buttonRadius", "\(Metrics.buttonRadius)"),
        ("cardRadius", "\(Metrics.cardRadius)"), ("circles", "\(Int(Metrics.circleSmall)) / \(Int(Metrics.circleLarge))"),
    ]

    private var metricsView: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 4) {
            ForEach(metricSamples, id: \.0) { name, value in
                HStack {
                    Text(name).font(.tiny).foregroundStyle(Palette.secondary)
                    Spacer()
                    Text(value).font(.tiny).foregroundStyle(Palette.ink)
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
            HStack(spacing: 12) {
                ForEach(people, id: \.0) { name, colour in
                    VStack(spacing: 6) {
                        InitialsCircle(initials: Initials.from(name), colour: colour, size: Metrics.circleLarge)
                        Text(name).font(.small).foregroundStyle(Palette.ink)
                    }
                }
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                ForEach(people, id: \.0) { name, colour in
                    HStack(spacing: 8) {
                        InitialsCircle(initials: Initials.from(name), colour: colour, size: Metrics.circleSmall)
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
        HStack(spacing: 8) {
            ForEach(InteractionKind.allCases, id: \.self) { kind in
                VStack(spacing: 4) {
                    KindIcon(kind: kind)
                    Text(kind.title).font(.tiny).foregroundStyle(Palette.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
    }

    private var buttons: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                Button("Got in touch") {}
                    .buttonStyle(QuietDoneButtonStyle())
                Button("Send email") {}
                    .buttonStyle(ActionButtonStyle())
                Button("Remind later") {}
                    .buttonStyle(PillButtonStyle())
            }
            HStack(spacing: 16) {
                Button("Disabled in touch") {}
                    .buttonStyle(QuietDoneButtonStyle())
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
