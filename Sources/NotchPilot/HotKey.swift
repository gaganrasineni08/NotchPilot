import AppKit
import Carbon.HIToolbox

enum HotKeyChoice: String, CaseIterable, Identifiable {
    case off, ctrlOptN, ctrlOptSpace, optShiftSpace, ctrlCmdN
    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .ctrlOptN: return "⌃⌥N"
        case .ctrlOptSpace: return "⌃⌥Space"
        case .optShiftSpace: return "⌥⇧Space"
        case .ctrlCmdN: return "⌃⌘N"
        }
    }

    var combo: (key: UInt32, modifiers: UInt32)? {
        switch self {
        case .off: return nil
        case .ctrlOptN: return (UInt32(kVK_ANSI_N), UInt32(controlKey | optionKey))
        case .ctrlOptSpace: return (UInt32(kVK_Space), UInt32(controlKey | optionKey))
        case .optShiftSpace: return (UInt32(kVK_Space), UInt32(optionKey | shiftKey))
        case .ctrlCmdN: return (UInt32(kVK_ANSI_N), UInt32(controlKey | cmdKey))
        }
    }
}

/// System-wide shortcut that opens and closes the island. Needs no permission: macOS only tells the app
/// when this exact combination is pressed.
final class HotKey {
    static let shared = HotKey()
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?

    func apply() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        guard let c = AppSettings.shared.hotKey.combo else { return }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                onMain { NotchController.shared.toggleFromKeyboard() }
                return noErr
            }, 1, &spec, nil, &handler)
        }
        RegisterEventHotKey(c.key, c.modifiers, EventHotKeyID(signature: 0x4E50_4C54, id: 1), GetApplicationEventTarget(), 0, &ref)
    }
}
