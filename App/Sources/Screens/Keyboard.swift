import AppKit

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
