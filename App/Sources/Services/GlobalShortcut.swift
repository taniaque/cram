import AppKit
import Carbon.HIToolbox

enum QuickNoteShortcut: String, CaseIterable, Identifiable {
    case controlCommandL, shiftCommandSpace, optionCommandN, off

    static let `default` = QuickNoteShortcut.controlCommandL
    static let defaultsKey = "cram.globalShortcut"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .controlCommandL: "⌃⌘L"
        case .shiftCommandSpace: "⇧⌘Space"
        case .optionCommandN: "⌥⌘N"
        case .off: "Off"
        }
    }

    var storedValue: String { rawValue }

    static func stored(in defaults: UserDefaults = .standard) -> QuickNoteShortcut {
        QuickNoteShortcut(rawValue: defaults.string(forKey: defaultsKey) ?? "") ?? .default
    }

    private var keyCode: UInt32 {
        switch self {
        case .controlCommandL: 37
        case .shiftCommandSpace: 49
        case .optionCommandN: 45
        case .off: 0
        }
    }

    private var modifiers: UInt32 {
        switch self {
        case .controlCommandL: cramControlKey | cramCommandKey
        case .shiftCommandSpace: cramShiftKey | cramCommandKey
        case .optionCommandN: cramOptionKey | cramCommandKey
        case .off: 0
        }
    }
}

@MainActor
final class GlobalShortcut: NSObject {
    static let shared = GlobalShortcut()

    var failed = false
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    var showPanel: (() -> Void)?

    func register() {
        unregister()
        failed = false
        guard !CommandLine.arguments.contains("--snapshots") else { return }
        let choice = QuickNoteShortcut.stored()
        guard choice != .off else { return }
        let id = EventHotKeyID(signature: 0x4372616d, id: 1) // Cram
        var installed: EventHotKeyRef?
        let status = RegisterEventHotKey(choice.keyCode, choice.modifiers, id, GetApplicationEventTarget(), 0, &installed)
        guard status == noErr, let installed else {
            failed = true
            return
        }
        hotKey = installed
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installedHandler = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let event, let context else { return }
                var hotKeyID = EventHotKeyID()
                let size = MemoryLayout<EventHotKeyID>.size
                if GetEventParameter(event, EventParamName(kEventParamDirectObject), typeEventParamRef,
                                     nil, UInt32(size), nil, &hotKeyID) == noErr {
                    // Carbon dispatches application event handlers on the main thread.
                    MainActor.assumeIsolated {
                        Unmanaged<GlobalShortcut>.fromOpaque(context).takeUnretainedValue().showPanel?()
                    }
                }
            },
            1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler
        )
        if installedHandler != noErr {
            UnregisterEventHotKey(installed)
            self.hotKey = nil
            failed = true
        } else {
            failed = false
        }
    }

    func unregister() {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        if let handler {
            RemoveEventHandler(handler)
            self.handler = nil
        }
    }
}

private let cramControlKey = UInt32(1 << 12)
private let cramShiftKey = UInt32(1 << 9)
private let cramOptionKey = UInt32(1 << 11)
private let cramCommandKey = UInt32(1 << 8)
