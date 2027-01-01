import AppKit

/// The Dock icon jumps when an assistant asks for the owner's yes. Cram itself is never brought to
/// the front: the question waits in the main window until the owner looks.
enum AssistantAttention {
    static func request() {
        #if os(macOS)
        NSApp.requestUserAttention(.criticalRequest)
        #endif
    }
}
