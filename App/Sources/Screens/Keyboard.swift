import AppKit
import SwiftUI

/// What macOS knows about the keyboard. SwiftUI only knows its own part of it.
enum Keyboard {
    /// True while the cursor stands in a field or a note. SwiftUI counts a note as part of the list
    /// it stands in and asks the list about every key first, so the list has to let those keys go.
    static var isWriting: Bool { NSApp.keyWindow?.firstResponder is NSTextView }

    /// True when a key or the mouse was pressed after `moment`, in seconds since the Mac started.
    static func wasUsed(after moment: TimeInterval) -> Bool {
        guard let event = NSApp.currentEvent, event.type == .keyDown || event.type == .leftMouseDown
        else { return false }
        return event.timestamp > moment
    }
}

/// SwiftUI gives a scroll view the keyboard but does nothing with its keys, so the scroll view of
/// AppKit behind it is moved instead.
final class PageScroller {
    static let keys: Set<KeyEquivalent> = [.upArrow, .downArrow, .pageUp, .pageDown, .home, .end]
    fileprivate weak var content: NSView?

    func scroll(_ key: KeyEquivalent) -> KeyPress.Result {
        guard !Keyboard.isWriting, let view = content?.enclosingScrollView?.contentView else { return .ignored }
        let page = view.bounds.height - 60
        let far: CGFloat = 1_000_000
        let distance: [KeyEquivalent: CGFloat] = [
            .upArrow: -50, .downArrow: 50, .pageUp: -page, .pageDown: page, .home: -far, .end: far,
        ]
        guard let distance = distance[key] else { return .ignored }
        let place = view.constrainBoundsRect(view.bounds.offsetBy(dx: 0, dy: distance)).origin
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        (still ? view : view.animator()).setBoundsOrigin(place)
        return .handled
    }
}

/// Stands behind the content of the scroll view that `scroller` moves.
struct ScrollerContent: NSViewRepresentable {
    let scroller: PageScroller

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        scroller.content = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { scroller.content = view }
}
