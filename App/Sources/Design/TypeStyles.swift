import SwiftUI

extension Font {
    static var pageTitle: Font { .system(size: 32, weight: .bold) }
    static var listTitle: Font { .system(size: 25, weight: .bold) }
    static var sectionTitle: Font { .system(size: 18, weight: .bold) }
    static var composerTitle: Font { .system(size: 17, weight: .semibold) }
    /// SwiftUI's own `Font.body` is 13 pt, so the 15 pt body style has a distinct name.
    static var bodyText: Font { .system(size: 15) }
    static var bodyStrong: Font { .system(size: 15, weight: .semibold) }
    static var note: Font { .system(size: 16) }
    static var listHeading: Font { .system(size: 14, weight: .semibold) }
    static var small: Font { .system(size: 13) }
    static var tiny: Font { .system(size: 12.5) }
}

/// Shared widths, corner radii and circle sizes.
enum Metrics {
    static let sidebarWidth: CGFloat = 210
    /// Every sidebar symbol and dot sits in a column this wide, so the names start in one line.
    static let sidebarIcon: CGFloat = 22
    static let listWidth: CGFloat = 305
    static let readingWidth: CGFloat = 680
    static let dayWidth: CGFloat = 700
    static let rowRadius: CGFloat = 11
    static let fieldRadius: CGFloat = 9
    static let buttonRadius: CGFloat = 11
    static let cardRadius: CGFloat = 14
    static let circleSmall: CGFloat = 38
    static let circleLarge: CGFloat = 76
}
