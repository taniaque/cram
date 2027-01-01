import AppKit
import AlliesCore
import SwiftUI

/// Every colour in the app. Each one switches between light and dark by itself, on whichever thread
/// SwiftUI asks for it, so the functions below must not belong to the main actor.
enum Palette {
    static let background = lightDark("background", light: 0xFFFFFF, dark: 0x1B1F2C)
    static let sidebar = lightDark("sidebar", light: 0xEEF2FB, dark: 0x141824)
    static let ink = lightDark("ink", light: 0x1A2136, dark: 0xF1F3FA)
    static let secondary = contrastAware("secondary", light: 0x59627A, dark: 0xA3ACC4, lightStrong: 0x454E68, darkStrong: 0xC9D0E4)
    static let line = contrastAware("line", light: 0xE2E6F0, dark: 0x323950, lightStrong: 0x7F89A3, darkStrong: 0x7A85A6)
    static let field = lightDark("field", light: 0xFFFFFF, dark: 0x242A3B)
    static let selection = contrastAware("selection", light: 0xDFE8FF, dark: 0x2B3A66, lightStrong: 0xB9CCFF, darkStrong: 0x3E5296)
    static let hover = lightDark("hover", light: 0xF4F6FC, dark: 0x242A3B)
    static let action = contrastAware("action", light: 0x2563EB, dark: 0x8FB1FF, lightStrong: 0x1E40AF, darkStrong: 0xB3CCFF)
    static let actionFill = lightDark("actionFill", light: 0x2563EB, dark: 0x2563EB)
    static let done = lightDark("done", light: 0x0B7A5E, dark: 0x0B7A5E)
    /// The same green for words, lighter on dark so they stay easy to read.
    static let doneText = contrastAware("doneText", light: 0x0B7A5E, dark: 0x4CC9A4, lightStrong: 0x07573F, darkStrong: 0x8FE3CB)
    /// Only for something typed that cannot be, as an impossible day, and for removing.
    static let problem = contrastAware("problem", light: 0xC2321A, dark: 0xFF9279, lightStrong: 0x9E2410, darkStrong: 0xFFB8A6)
    static let amber = contrastAware("amber", light: 0xD98A00, dark: 0xFFC53D, lightStrong: 0xA86400, darkStrong: 0xFFD56B)
    static let rose = contrastAware("rose", light: 0xE0365E, dark: 0xFF6B8B, lightStrong: 0xB01E43, darkStrong: 0xFFA3B7)
    /// Amber and rose for words, deeper on light so they are easy to read, also on a chosen row.
    static let amberText = contrastAware("amberText", light: 0x9A5B00, dark: 0xFFC53D, lightStrong: 0x7A4700, darkStrong: 0xFFD56B)
    static let roseText = contrastAware("roseText", light: 0xBE2249, dark: 0xFF9BB0, lightStrong: 0x9C1A39, darkStrong: 0xFFC2D0)
    static let people = lightDark("people", light: 0x3B7BF6, dark: 0x6F9DFF)
    static let call = flat(0x2563EB)
    static let meal = flat(0xB45F06)
    static let email = flat(0x6D4AE0)
    static let meeting = flat(0x0B7F72)
    static let note = flat(0x5B6479)
}

extension GroupColour {
    /// The dot shown in the sidebar.
    var dot: Color {
        switch self {
        case .violet: return lightDark("group.violet", light: 0x6D4AE0, dark: 0xA68CFF)
        case .teal: return lightDark("group.teal", light: 0x0B7F72, dark: 0x3CC4B2)
        case .coral: return lightDark("group.coral", light: 0xC8431F, dark: 0xFF8A66)
        case .blue: return lightDark("group.blue", light: 0x2563EB, dark: 0x8FB1FF)
        case .green: return lightDark("group.green", light: 0x2E7D32, dark: 0x6CC871)
        case .amber: return lightDark("group.amber", light: 0xA86400, dark: 0xFFC53D)
        case .rose: return lightDark("group.rose", light: 0xC72C51, dark: 0xFF7F9C)
        case .slate: return lightDark("group.slate", light: 0x59627A, dark: 0xA3ACC4)
        }
    }

    /// The circle behind a person's initials. The light shade in both modes, so it stays rich on dark.
    var fill: Color {
        switch self {
        case .violet: return flat(0x6D4AE0)
        case .teal: return flat(0x0B7F72)
        case .coral: return flat(0xC8431F)
        case .blue: return flat(0x2563EB)
        case .green: return flat(0x2E7D32)
        case .amber: return flat(0xA86400)
        case .rose: return flat(0xC72C51)
        case .slate: return flat(0x59627A)
        }
    }

    var title: String { rawValue.capitalized }
}

private nonisolated func nsHex(_ value: Int) -> NSColor {
    NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
             green: CGFloat((value >> 8) & 0xFF) / 255,
             blue: CGFloat(value & 0xFF) / 255,
             alpha: 1)
}

private nonisolated func lightDark(_ name: String, light: Int, dark: Int) -> Color {
    Color(nsColor: NSColor(name: "allies.\(name)") { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? nsHex(dark) : nsHex(light)
    })
}

/// Stronger shades when the system Increase Contrast setting is on.
private nonisolated func contrastAware(_ name: String, light: Int, dark: Int, lightStrong: Int, darkStrong: Int) -> Color {
    Color(nsColor: NSColor(name: "allies.\(name)") { appearance in
        switch appearance.bestMatch(from: [.aqua, .accessibilityHighContrastAqua, .darkAqua, .accessibilityHighContrastDarkAqua]) {
        case .accessibilityHighContrastAqua: return nsHex(lightStrong)
        case .accessibilityHighContrastDarkAqua: return nsHex(darkStrong)
        case .darkAqua: return nsHex(dark)
        default: return nsHex(light)
        }
    })
}

private nonisolated func flat(_ value: Int) -> Color {
    Color(nsColor: nsHex(value))
}
