import SwiftUI

/// The full sun beside the date. Reaching somebody turns it once and swells its middle.
struct DaySun: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let inTouch: Int
    @State private var turns = 0
    @State private var swollen = false

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { ray in
                Capsule().fill(Palette.amber)
                    .frame(width: 3, height: 6)
                    .offset(y: -15)
                    .rotationEffect(.degrees(Double(ray) * 45))
            }
            .rotationEffect(.degrees(Double(turns) * 45))
            Circle().fill(Palette.amber).frame(width: 16, height: 16)
                .scaleEffect(swollen ? 1.2 : 1)
        }
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
        .onChange(of: inTouch) { old, new in
            if new > old { finish() }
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
