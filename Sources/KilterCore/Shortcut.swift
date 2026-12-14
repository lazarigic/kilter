/// A global shortcut: a physical key (virtual key code) plus Carbon modifiers.
public struct Shortcut: Codable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    // Carbon masks (cmdKey, shiftKey, optionKey, controlKey from HIToolbox/Events.h).
    public static let command: UInt32 = 1 << 8
    public static let shift: UInt32 = 1 << 9
    public static let option: UInt32 = 1 << 11
    public static let control: UInt32 = 1 << 12

    /// Modifier symbols in the standard macOS order: ⌃⌥⇧⌘.
    public var modifierSymbols: String {
        var s = ""
        if modifiers & Shortcut.control != 0 { s += "⌃" }
        if modifiers & Shortcut.option != 0 { s += "⌥" }
        if modifiers & Shortcut.shift != 0 { s += "⇧" }
        if modifiers & Shortcut.command != 0 { s += "⌘" }
        return s
    }
}

/// Virtual key codes (kVK_* from HIToolbox/Events.h). They name the physical position of a key,
/// whatever the keyboard layout. Add the codes you need for new default shortcuts here.
public enum KeyCode {
    public static let a: UInt32 = 0x00
    public static let d: UInt32 = 0x02
    public static let f: UInt32 = 0x03
    public static let g: UInt32 = 0x05
    public static let c: UInt32 = 0x08
    public static let e: UInt32 = 0x0E
    public static let r: UInt32 = 0x0F
    public static let t: UInt32 = 0x11
    public static let one: UInt32 = 0x12
    public static let two: UInt32 = 0x13
    public static let three: UInt32 = 0x14
    public static let u: UInt32 = 0x20
    public static let i: UInt32 = 0x22
    public static let j: UInt32 = 0x26
    public static let k: UInt32 = 0x28
    public static let returnKey: UInt32 = 0x24
    public static let delete: UInt32 = 0x33
    public static let escape: UInt32 = 0x35
    public static let forwardDelete: UInt32 = 0x75
    public static let left: UInt32 = 0x7B
    public static let right: UInt32 = 0x7C
    public static let down: UInt32 = 0x7D
    public static let up: UInt32 = 0x7E

    /// F1 to F20: these may be shortcuts without any modifier.
    public static let functionKeys: Set<UInt32> = [
        0x7A, 0x78, 0x63, 0x76, 0x60, 0x61, 0x62, 0x64, 0x65, 0x6D,
        0x67, 0x6F, 0x69, 0x6B, 0x71, 0x6A, 0x40, 0x4F, 0x50, 0x5A,
    ]
}

extension WindowAction {
    /// Default shortcuts: ⌃⌥ for layouts, ⌃⌥⌘ for displays.
    /// Return nil for an action that should have no shortcut until the user sets one.
    public var defaultShortcut: Shortcut? {
        let co = Shortcut.control | Shortcut.option
        let cos = co | Shortcut.shift
        let coc = co | Shortcut.command
        switch self {
        case .leftHalf: return Shortcut(keyCode: KeyCode.left, modifiers: co)
        case .rightHalf: return Shortcut(keyCode: KeyCode.right, modifiers: co)
        case .topHalf: return Shortcut(keyCode: KeyCode.up, modifiers: co)
        case .bottomHalf: return Shortcut(keyCode: KeyCode.down, modifiers: co)
        case .topLeft: return Shortcut(keyCode: KeyCode.u, modifiers: co)
        case .topRight: return Shortcut(keyCode: KeyCode.i, modifiers: co)
        case .bottomLeft: return Shortcut(keyCode: KeyCode.j, modifiers: co)
        case .bottomRight: return Shortcut(keyCode: KeyCode.k, modifiers: co)
        case .firstThird: return Shortcut(keyCode: KeyCode.d, modifiers: co)
        case .centerThird: return Shortcut(keyCode: KeyCode.f, modifiers: co)
        case .lastThird: return Shortcut(keyCode: KeyCode.g, modifiers: co)
        case .firstTwoThirds: return Shortcut(keyCode: KeyCode.e, modifiers: co)
        case .lastTwoThirds: return Shortcut(keyCode: KeyCode.t, modifiers: co)
        case .maximize: return Shortcut(keyCode: KeyCode.returnKey, modifiers: co)
        case .almostMaximize: return Shortcut(keyCode: KeyCode.returnKey, modifiers: cos)
        case .maximizeHeight: return Shortcut(keyCode: KeyCode.up, modifiers: cos)
        case .center: return Shortcut(keyCode: KeyCode.c, modifiers: co)
        case .restore: return Shortcut(keyCode: KeyCode.delete, modifiers: co)
        case .previousDisplay: return Shortcut(keyCode: KeyCode.left, modifiers: coc)
        case .nextDisplay: return Shortcut(keyCode: KeyCode.right, modifiers: coc)
        case .display1: return Shortcut(keyCode: KeyCode.one, modifiers: coc)
        case .display2: return Shortcut(keyCode: KeyCode.two, modifiers: coc)
        case .display3: return Shortcut(keyCode: KeyCode.three, modifiers: coc)
        case .tileScreen: return Shortcut(keyCode: KeyCode.r, modifiers: co)
        case .tileAllScreens: return Shortcut(keyCode: KeyCode.r, modifiers: cos)
        }
    }
}

/// The shortcut map: the defaults plus the user's changes (including an explicit "no shortcut").
public struct ShortcutMap: Codable, Equatable, Sendable {
    /// Action rawValue → shortcut. `nil` means the user removed the shortcut.
    public private(set) var overrides: [String: Shortcut?]

    public init(overrides: [String: Shortcut?] = [:]) {
        self.overrides = overrides
    }

    public func shortcut(for action: WindowAction) -> Shortcut? {
        if let override = overrides[action.rawValue] { return override }
        return action.defaultShortcut
    }

    public var all: [WindowAction: Shortcut] {
        var result: [WindowAction: Shortcut] = [:]
        for action in WindowAction.allCases {
            if let s = shortcut(for: action) { result[action] = s }
        }
        return result
    }

    /// Sets a shortcut. If another action already has it, that action loses it.
    public mutating func set(_ shortcut: Shortcut?, for action: WindowAction) {
        if let shortcut {
            for other in WindowAction.allCases where other != action && self.shortcut(for: other) == shortcut {
                overrides[other.rawValue] = .some(nil)
            }
        }
        if shortcut == action.defaultShortcut {
            overrides.removeValue(forKey: action.rawValue)
        } else {
            overrides[action.rawValue] = .some(shortcut)
        }
    }

    public mutating func resetToDefaults() {
        overrides = [:]
    }
}
