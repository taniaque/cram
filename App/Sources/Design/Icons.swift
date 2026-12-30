import CramCore
import SwiftUI

/// The three sidebar destinations.
enum AppIcon {
    case today, upcoming, everyone

    var symbol: String {
        switch self {
        case .today: return "sun.max.fill"
        case .upcoming: return "calendar"
        case .everyone: return "person.2.fill"
        }
    }

    var colour: Color {
        switch self {
        case .today: return Palette.amber
        case .upcoming: return Palette.rose
        case .everyone: return Palette.people
        }
    }
}

extension InteractionKind {
    var symbol: String {
        switch self {
        case .call: return "phone.fill"
        case .meal: return "cup.and.saucer.fill"
        case .email: return "envelope.fill"
        case .meeting: return "person.2.fill"
        case .note: return "note.text"
        }
    }

    /// The kind's colour, always behind a white icon, in both modes.
    var colour: Color {
        switch self {
        case .call: return rgb(0x2563EB)
        case .meal: return rgb(0xB45F06)
        case .email: return rgb(0x6D4AE0)
        case .meeting: return rgb(0x0B7F72)
        case .note: return rgb(0x5B6479)
        }
    }

    var title: String {
        switch self {
        case .call: return "Call"
        case .meal: return "Over a meal"
        case .email: return "Email"
        case .meeting: return "Meeting"
        case .note: return "Note"
        }
    }
}

/// A 34 point circle in the kind's colour with a white symbol.
struct KindIcon: View {
    let kind: InteractionKind

    var body: some View {
        Image(systemName: kind.symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 34, height: 34)
            .background(kind.colour, in: .circle)
            .accessibilityLabel(kind.title)
    }
}

private func rgb(_ value: Int) -> Color {
    Color(red: CGFloat((value >> 16) & 0xFF) / 255,
          green: CGFloat((value >> 8) & 0xFF) / 255,
          blue: CGFloat(value & 0xFF) / 255)
}
