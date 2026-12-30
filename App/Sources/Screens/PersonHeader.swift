import CramCore
import SwiftUI

struct PersonHeader: View {
    @Environment(AppModel.self) private var model
    let person: Person
    @State private var checkProgress: CGFloat = 1

    var body: some View {
        HStack(alignment: .center, spacing: 22) {
            PersonCircle(initials: person.initials, colour: model.library.group(person.groupID)?.colour,
                         size: Metrics.circleLarge)
            VStack(alignment: .leading, spacing: 6) {
                Text(person.name)
                    .font(.pageTitle).foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle).font(.bodyText).foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                model.gotInTouch(person.id)
                checkProgress = 0
                withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7)) { checkProgress = 1 }
            } label: {
                HStack(spacing: 7) {
                    CheckMark().trim(from: 0, to: checkProgress).stroke(Palette.background, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 14, height: 12)
                    Text("Got in touch")
                }
            }
            .buttonStyle(DoneButtonStyle())
            .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7), value: checkProgress)
            .accessibilityElement(children: .contain)
    }

    private var subtitle: String {
        [person.role, person.organisation].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
}

private struct CheckMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.35, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}
