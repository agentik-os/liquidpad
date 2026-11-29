import AppKit
import Carbon.HIToolbox

/// A user-configurable global shortcut (Carbon key code + Carbon modifier mask).
struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32      // Carbon mask: cmdKey/optionKey/controlKey/shiftKey
    var display: String        // pre-rendered glyphs, e.g. "⌘←"

    /// Single shortcut that both opens and closes the panel. ⌘← is a global hotkey;
    /// in-panel navigation uses ⌘⌥←/→/↑/↓, so the two never collide.
    static let toggleDefault = Shortcut(keyCode: UInt32(kVK_LeftArrow),
                                        modifiers: UInt32(cmdKey), display: "⌘←")
    /// In-page navigation (local to the panel), configurable in Settings.
    static let backDefault = Shortcut(keyCode: UInt32(kVK_LeftArrow),
                                      modifiers: UInt32(optionKey), display: "⌥←")
    static let forwardDefault = Shortcut(keyCode: UInt32(kVK_RightArrow),
                                         modifiers: UInt32(optionKey), display: "⌥→")

    /// The character a menu item uses for this key (arrows → function-key glyphs),
    /// so a configurable shortcut can drive a local menu key-equivalent.
    var menuKeyEquivalent: String {
        switch Int(keyCode) {
        case kVK_LeftArrow:  return String(UnicodeScalar(NSLeftArrowFunctionKey)!)
        case kVK_RightArrow: return String(UnicodeScalar(NSRightArrowFunctionKey)!)
        case kVK_UpArrow:    return String(UnicodeScalar(NSUpArrowFunctionKey)!)
        case kVK_DownArrow:  return String(UnicodeScalar(NSDownArrowFunctionKey)!)
        case kVK_Space:      return " "
        case kVK_Return:     return "\r"
        case kVK_Tab:        return "\t"
        default:             return display.last.map { String($0).lowercased() } ?? ""
        }
    }
    /// AppKit modifier flags matching the Carbon `modifiers` mask.
    var menuModifierMask: NSEvent.ModifierFlags {
        var m: NSEvent.ModifierFlags = []
        if modifiers & UInt32(cmdKey) != 0     { m.insert(.command) }
        if modifiers & UInt32(optionKey) != 0  { m.insert(.option) }
        if modifiers & UInt32(controlKey) != 0 { m.insert(.control) }
        if modifiers & UInt32(shiftKey) != 0   { m.insert(.shift) }
        return m
    }
}

/// Persists named shortcuts in UserDefaults.
enum ShortcutStore {
    private static func key(_ name: String) -> String { "liquidpad.shortcut.\(name)" }

    static func get(_ name: String, default def: Shortcut) -> Shortcut {
        guard let data = UserDefaults.standard.data(forKey: key(name)),
              let sc = try? JSONDecoder().decode(Shortcut.self, from: data) else { return def }
        return sc
    }

    static func set(_ name: String, _ sc: Shortcut) {
        if let data = try? JSONEncoder().encode(sc) {
            UserDefaults.standard.set(data, forKey: key(name))
        }
    }

    static func reset(_ name: String) {
        UserDefaults.standard.removeObject(forKey: key(name))
    }
}

/// Registers/rebinds any number of named global hot keys via Carbon
/// (no Accessibility permission required).
final class HotKeyManager {
    static let shared = HotKeyManager()

    private var handlerInstalled = false
    private var refs: [String: EventHotKeyRef] = [:]
    private var ids: [String: UInt32] = [:]
    private var actions: [UInt32: () -> Void] = [:]
    private var nextID: UInt32 = 1

    private func installHandler() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject),
                              EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hk)
            HotKeyManager.shared.fire(hk.id)
            return noErr
        }, 1, &spec, nil, nil)
    }

    private func fire(_ id: UInt32) { actions[id]?() }

    /// (Re)bind a named shortcut to an action. Replaces any previous binding.
    func bind(_ name: String, to shortcut: Shortcut, action: @escaping () -> Void) {
        installHandler()

        if let ref = refs[name] {
            UnregisterEventHotKey(ref)
            refs[name] = nil
        }

        let id: UInt32
        if let existing = ids[name] { id = existing }
        else { id = nextID; ids[name] = id; nextID += 1 }
        actions[id] = action

        var ref: EventHotKeyRef?
        let hkID = EventHotKeyID(signature: OSType(0x4C515044), id: id) // 'LQPD'
        if RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, hkID,
                               GetApplicationEventTarget(), 0, &ref) == noErr {
            refs[name] = ref
        }
    }

    /// Remove a named binding (e.g. the slide-summon shortcut has no purpose in desktop mode).
    func unbind(_ name: String) {
        if let ref = refs[name] { UnregisterEventHotKey(ref); refs[name] = nil }
        if let id = ids[name] { actions[id] = nil }
    }
}
