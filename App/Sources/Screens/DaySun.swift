import SwiftUI

/// The sun beside the date. Its rays show how much of the day is done: a share of today's people
/// each, and all of them when nobody is waiting. With the last person it turns once.
struct DaySun: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let done: Int
    let total: Int
    @State private var lit = 0
    /// The rays that were lit before, so that new ones follow each other from there.
    @State private var litBefore = 0
    @State private var turns = 0
    @State private var swollen = false

    /// Between nobody and everybody there is always at least one ray lit and one still to come.
    private var share: Int {
        if done >= total { return 8 }
        return done == 0 ? 0 : min(7, max(1, done * 8 / total))
    }

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { ray in
                Capsule().fill(Palette.amber)
                    .frame(width: 3, height: 6)
                    .scaleEffect(ray < lit ? 1 : 0.6)
                    .opacity(ray < lit ? 1 : 0.35)
                    .offset(y: -15)
                    .rotationEffect(.degrees(Double(ray) * 45))
                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.55)
                        .delay(Double(max(0, ray - litBefore)) * 0.06), value: lit)
            }
            .rotationEffect(.degrees(Double(turns) * 45))
            Circle().fill(Palette.amber).frame(width: 16, height: 16)
                .scaleEffect(swollen ? 1.2 : 1)
        }
        .frame(width: 40, height: 40)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("In touch with \(done) of \(total) people today")
        .accessibilityHidden(total == 0)
        .onAppear { lit = share }
        .onChange(of: [done, total]) { old, _ in
            litBefore = min(lit, share)
            lit = share
            // Only a person who is done finishes the day, not one who was moved to another day.
            if done == total, done > old[0] { finish() }
        }
    }

    private func finish() {
        guard !reduceMotion else { return }
        withAnimation(.easeInOut(duration: 0.9)) { turns += 1 }
        withAnimation(.easeOut(duration: 0.45)) { swollen = true } completion: {
            withAnimation(.easeInOut(duration: 0.45)) { swollen = false }
        }
    }
}
