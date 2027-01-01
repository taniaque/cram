import Carbon.HIToolbox
import Foundation
import Observation

/// The shortcuts to choose from. Control-Option is left out, since VoiceOver uses it.
enum QuickNoteShortcut: String, CaseIterable {
    case controlCommandL, shiftCommandSpace, optionCommandN, off

    var title: String {
        switch self {
        case .controlCommandL: "⌃⌘L"
        case .shiftCommandSpace: "⇧⌘Space"
        case .optionCommandN: "⌥⌘N"
        case .off: "Off"
        }
    }

    fileprivate var keys: (code: Int, modifiers: Int)? {
        switch self {
        case .controlCommandL: (kVK_ANSI_L, controlKey | cmdKey)
        case .shiftCommandSpace: (kVK_Space, shiftKey | cmdKey)
        case .optionCommandN: (kVK_ANSI_N, optionKey | cmdKey)
        case .off: nil
        }
    }
}

/// One shortcut that works in every app. Carbon is old, but it is the only way that does not
/// need the permission to watch everything the owner types.
@Observable
final class GlobalShortcut {
    static let shared = GlobalShortcut()

    var choice: QuickNoteShortcut {
        didSet {
            UserDefaults.standard.set(choice.rawValue, forKey: Self.key)
            register()
        }
    }
    /// True when another app already has the chosen shortcut.
    private(set) var isTaken = false

    @ObservationIgnored
    fileprivate var action: (() -> Void)?
    @ObservationIgnored
    private var hotKey: EventHotKeyRef?
    private static let key = "allies.globalShortcut"

    private init() {
        choice = UserDefaults.standard.string(forKey: Self.key).flatMap(QuickNoteShortcut.init) ?? .controlCommandL
    }

    func start(_ action: @escaping () -> Void) {
        self.action = action
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), shortcutPressed, 1, &pressed, nil, nil)
        register()
    }

    private func register() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        isTaken = false
        guard action != nil, let keys = choice.keys else { return }
        let status = RegisterEventHotKey(
            UInt32(keys.code), UInt32(keys.modifiers), EventHotKeyID(signature: 0x4372_616D, id: 1),
            GetApplicationEventTarget(), 0, &hotKey
        )
        isTaken = status != noErr
    }
}

/// Carbon calls this on the main thread.
private nonisolated func shortcutPressed(
    _ call: EventHandlerCallRef?, _ event: EventRef?, _ context: UnsafeMutableRawPointer?
) -> OSStatus {
    MainActor.assumeIsolated { GlobalShortcut.shared.action?() }
    return OSStatus(noErr)
}
