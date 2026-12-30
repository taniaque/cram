import CramCore
import SwiftUI

/// A person's initials on their group's colour. The name is always next to it, so it is hidden from VoiceOver.
struct PersonCircle: View {
    let initials: String
    let colour: GroupColour?
    let size: CGFloat

    var body: some View {
        Text(initials)
            .font(.system(size: size * 0.355, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: size, height: size)
            .background(colour?.fill ?? GroupColour.slate.fill, in: .circle)
            .accessibilityHidden(true)
    }
}
