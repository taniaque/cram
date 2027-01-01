import AlliesCore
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

    /// Sizes at which the three look equally large; the symbols fill their squares differently.
    var size: CGFloat {
        switch self {
        case .today: return 17
        case .upcoming: return 18
        case .everyone: return 15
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
        case .call: return Palette.call
        case .meal: return Palette.meal
        case .email: return Palette.email
        case .meeting: return Palette.meeting
        case .note: return Palette.note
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
