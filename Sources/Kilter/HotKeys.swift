import AppKit
import Carbon.HIToolbox
import KilterCore

/// Global shortcuts through Carbon `RegisterEventHotKey`. They work whatever app is in front
/// and need no extra permission to watch the keyboard.
final class HotKeyManager: ObservableObject {
    static let shared = HotKeyManager()

    var onAction: ((WindowAction) -> Void)?

    /// Shortcuts the system refused (usually because another app already uses them).
    @Published private(set) var failed: Set<WindowAction> = []

    private var refs: [EventHotKeyRef] = []
    private var actionsByID: [UInt32: WindowAction] = [:]
    private var handlerInstalled = false
    private var suspended = false
    private var current: [WindowAction: Shortcut] = [:]
    private let signature: OSType = 0x4B4C_5452 // 'KLTR'

    func register(_ shortcuts: [WindowAction: Shortcut]) {
        current = shortcuts
        guard !suspended else { return }
        installHandlerIfNeeded()
        unregisterAll()

        var failures = Set<WindowAction>()
        for (index, action) in WindowAction.allCases.enumerated() {
            guard let shortcut = shortcuts[action] else { continue }
            let id = UInt32(index + 1)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers,
                                             EventHotKeyID(signature: signature, id: id),
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                refs.append(ref)
                actionsByID[id] = action
            } else {
                failures.insert(action)
            }
        }
        failed = failures
    }

    /// While the user records a new shortcut, the existing ones must not swallow the key press.
    func suspend() {
        suspended = true
        unregisterAll()
    }

    func resume() {
        suspended = false
        register(current)
    }

    private func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        actionsByID.removeAll()
    }

    private func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            guard let event else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard status == noErr else { return status }
            HotKeyManager.shared.handle(id: hotKeyID.id)
            return noErr
        }, 1, &spec, nil, nil)
    }

    private func handle(id: UInt32) {
        guard let action = actionsByID[id] else { return }
        onAction?(action)
    }
}

// MARK: - Key names

enum KeyNames {
    private static let special: [UInt32: String] = [
        0x7B: "←", 0x7C: "→", 0x7D: "↓", 0x7E: "↑",
        0x24: "↩", 0x4C: "⌤", 0x33: "⌫", 0x75: "⌦", 0x35: "⎋", 0x30: "⇥", 0x31: "Space",
        0x73: "↖", 0x77: "↘", 0x74: "⇞", 0x79: "⇟",
        0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4", 0x60: "F5", 0x61: "F6", 0x62: "F7", 0x64: "F8",
        0x65: "F9", 0x6D: "F10", 0x67: "F11", 0x6F: "F12", 0x69: "F13", 0x6B: "F14", 0x71: "F15",
        0x6A: "F16", 0x40: "F17", 0x4F: "F18", 0x50: "F19", 0x5A: "F20",
    ]

    static func display(_ shortcut: Shortcut) -> String {
        shortcut.modifierSymbols + name(for: shortcut.keyCode)
    }

    static func name(for keyCode: UInt32) -> String {
        if let s = special[keyCode] { return s }
        return character(for: keyCode)?.uppercased() ?? "#\(keyCode)"
    }

    /// The character a key produces on the current keyboard layout (QWERTZ and QWERTY differ, for example).
    static func character(for keyCode: UInt32) -> String? {
        var sources: [TISInputSource] = []
        if let s = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() { sources.append(s) }
        if let s = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() { sources.append(s) }

        for source in sources {
            guard let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { continue }
            let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
            var deadKeyState: UInt32 = 0
            var chars = [UniChar](repeating: 0, count: 4)
            var length = 0
            let status = data.withUnsafeBytes { buffer -> OSStatus in
                guard let layout = buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return -1 }
                return UCKeyTranslate(layout, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0,
                                      UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit),
                                      &deadKeyState, chars.count, &length, &chars)
            }
            if status == noErr, length > 0 {
                let s = String(utf16CodeUnits: chars, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty { return s }
            }
        }
        return nil
    }

    /// The NSMenuItem key equivalent (so that the menu shows the shortcut on the right), if there is one.
    static func menuKeyEquivalent(for keyCode: UInt32) -> String? {
        func scalar(_ value: Int) -> String { String(Character(UnicodeScalar(UInt32(value))!)) }
        switch keyCode {
        case 0x7B: return scalar(NSLeftArrowFunctionKey)
        case 0x7C: return scalar(NSRightArrowFunctionKey)
        case 0x7D: return scalar(NSDownArrowFunctionKey)
        case 0x7E: return scalar(NSUpArrowFunctionKey)
        case 0x24: return "\r"
        case 0x33: return "\u{8}"
        case 0x75: return scalar(NSDeleteFunctionKey)
        case 0x73: return scalar(NSHomeFunctionKey)
        case 0x77: return scalar(NSEndFunctionKey)
        case 0x74: return scalar(NSPageUpFunctionKey)
        case 0x79: return scalar(NSPageDownFunctionKey)
        case 0x31: return " "
        default:
            if special[keyCode] != nil { return nil }
            return character(for: keyCode)?.lowercased()
        }
    }

    static func modifierFlags(fromCarbon carbon: UInt32) -> NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if carbon & Shortcut.command != 0 { flags.insert(.command) }
        if carbon & Shortcut.shift != 0 { flags.insert(.shift) }
        if carbon & Shortcut.option != 0 { flags.insert(.option) }
        if carbon & Shortcut.control != 0 { flags.insert(.control) }
        return flags
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var carbon: UInt32 = 0
        if flags.contains(.command) { carbon |= Shortcut.command }
        if flags.contains(.shift) { carbon |= Shortcut.shift }
        if flags.contains(.option) { carbon |= Shortcut.option }
        if flags.contains(.control) { carbon |= Shortcut.control }
        return carbon
    }
}
