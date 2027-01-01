import SwiftUI

/// Blue button that saves or adds what was entered.
struct ActionButtonStyle: ButtonStyle {
    var height: CGFloat = 38

    func makeBody(configuration: Configuration) -> some View {
        SolidFace(configuration: configuration, fill: Palette.actionFill, height: height, radius: 10, font: .bodyStrong)
    }
}

/// Outlined pill. The outline and text turn to the action colour on hover.
struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PillFace(configuration: configuration)
    }
}

/// The quiet "Got in touch": an outlined pill whose words and outline are green.
struct QuietDoneButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PillFace(configuration: configuration, outline: Palette.line, hover: Palette.done,
                 words: Palette.doneText, font: .system(size: 13, weight: .semibold))
    }
}

private struct SolidFace: View {
    let configuration: ButtonStyleConfiguration
    let fill: Color
    let height: CGFloat
    let radius: CGFloat
    let font: Font
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool

    private var anim: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.15) }

    var body: some View {
        configuration.label
            .font(font)
            .foregroundStyle(.white)
            .frame(height: height)
            .padding(.horizontal, 16)
            .background {
                RoundedRectangle(cornerRadius: radius).fill(fill)
                if configuration.isPressed {
                    RoundedRectangle(cornerRadius: radius).fill(Color.black.opacity(0.16))
                }
            }
            .opacity(isEnabled ? 1 : 0.4)
            .overlay {
                if focused {
                    RoundedRectangle(cornerRadius: radius).stroke(Palette.ink, lineWidth: 2)
                }
            }
            .focused($focused)
            .animation(anim, value: configuration.isPressed)
            .animation(anim, value: isEnabled)
    }
}

private struct PillFace: View {
    let configuration: ButtonStyleConfiguration
    var outline = Palette.line
    var hover = Palette.action
    var words = Palette.ink
    var font = Font.system(size: 13.5)
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool

    private var anim: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.15) }
    private var ink: Color { hovering ? hover : words }

    var body: some View {
        configuration.label
            .font(font)
            .foregroundStyle(ink)
            .frame(height: 34)
            .padding(.horizontal, 14)
            .background {
                Capsule().strokeBorder(hovering ? hover : outline, lineWidth: 1)
                if configuration.isPressed {
                    Capsule().fill(Color.black.opacity(0.06))
                }
            }
            .opacity(isEnabled ? 1 : 0.4)
            .overlay {
                if focused {
                    Capsule().stroke(Palette.ink, lineWidth: 2)
                }
            }
            .focused($focused)
            .onHover { hovering = $0 }
            .animation(anim, value: hovering)
            .animation(anim, value: configuration.isPressed)
            .animation(anim, value: isEnabled)
    }
}
