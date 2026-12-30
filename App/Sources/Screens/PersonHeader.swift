import CramCore
import SwiftUI

struct PersonHeader: View {
    @Environment(AppModel.self) private var model
    let person: Person
    @State private var checkID = 0

    var body: some View {
        HStack(alignment: .center, spacing: 22) {
            PersonCircle(initials: person.initials, colour: model.library.group(person.groupID)?.colour,
                         size: Metrics.circleLarge)
            VStack(alignment: .leading, spacing: 6) {
                Text(person.name)
                    .font(.pageTitle).foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.bodyText).foregroundStyle(Palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                model.gotInTouch(person.id)
                checkID += 1
            } label: {
                HStack(spacing: 7) {
                    AnimatedCheckMark().id(checkID)
                    Text("Got in touch")
                }
            }
            .buttonStyle(DoneButtonStyle())
            .fixedSize()
            .disabled(model.isReadOnly)
            .accessibilityElement(children: .contain)
        }
    }

    private var subtitle: String {
        [person.role, person.organisation].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

private struct AnimatedCheckMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false

    var body: some View {
        CheckMark()
            .trim(from: 0, to: reduceMotion || drawn ? 1 : 0)
            .opacity(reduceMotion ? (drawn ? 1 : 0) : 1)
            .stroke(Palette.background, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .frame(width: 14, height: 12)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(reduceMotion ? .easeOut(duration: 0.12)
                             : .spring(response: 0.35, dampingFraction: 0.7)) {
                    drawn = true
                }
            }
    }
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
