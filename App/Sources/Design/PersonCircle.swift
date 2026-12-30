import AppKit
import CramCore
import SwiftUI

/// A person's picture on their group's colour, or their initials when there is no usable picture.
/// The name is always next to it, so it is hidden from VoiceOver.
struct PersonCircle: View {
    @Environment(AppModel.self) private var model
    let person: Person
    let size: CGFloat

    private var colour: GroupColour? { model.library.group(person.groupID)?.colour }

    var body: some View {
        InitialsCircle(initials: person.initials, colour: colour, size: size)
            .overlay {
                if let image = PhotoCache.image(for: person) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size, height: size)
                        .clipShape(.circle)
                        .overlay {
                            let width = colour == nil ? 1 : max(1.5, size * 0.04)
                            Circle()
                                .strokeBorder(colour?.fill ?? Palette.line, lineWidth: width)
                                .padding(width / 2)
                        }
                }
            }
            .accessibilityHidden(true)
    }
}

/// Initials alone, also used by the design gallery without an AppModel.
struct InitialsCircle: View {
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

@MainActor
enum PhotoCache {
    private static let cache = NSCache<NSString, NSImage>()

    static func image(for person: Person) -> NSImage? {
        guard let data = person.photo else { return nil }
        let key = "\(person.id) \(person.modified.timeIntervalSinceReferenceDate)" as NSString
        if let image = cache.object(forKey: key) { return image }
        guard let image = NSImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}
