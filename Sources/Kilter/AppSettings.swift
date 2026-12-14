import Combine
import Foundation
import KilterCore
import ServiceManagement

/// User settings, stored in UserDefaults under the app's bundle identifier.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let gap = "gap"
        static let repeatBehavior = "repeatBehavior"
        static let autoSave = "autoSaveLayouts"
        static let autoRestore = "autoRestoreLayouts"
        static let shortcuts = "shortcuts"
    }

    /// Gap between windows and to the display edges, in points.
    @Published var gap: Double { didSet { defaults.set(gap, forKey: Keys.gap) } }

    @Published var repeatBehavior: RepeatBehavior {
        didSet { defaults.set(repeatBehavior.rawValue, forKey: Keys.repeatBehavior) }
    }

    /// Periodically remember where the windows are for the current display setup.
    @Published var autoSaveLayouts: Bool { didSet { defaults.set(autoSaveLayouts, forKey: Keys.autoSave) } }

    /// When a monitor is connected or disconnected, restore the remembered layout for the new setup.
    @Published var autoRestoreLayouts: Bool { didSet { defaults.set(autoRestoreLayouts, forKey: Keys.autoRestore) } }

    @Published private(set) var shortcuts: ShortcutMap {
        didSet {
            if let data = try? JSONEncoder().encode(shortcuts) { defaults.set(data, forKey: Keys.shortcuts) }
        }
    }

    private init() {
        defaults.register(defaults: [
            Keys.gap: 0.0,
            Keys.repeatBehavior: RepeatBehavior.cycleSizes.rawValue,
            Keys.autoSave: true,
            Keys.autoRestore: true,
        ])
        gap = defaults.double(forKey: Keys.gap)
        repeatBehavior = RepeatBehavior(rawValue: defaults.string(forKey: Keys.repeatBehavior) ?? "") ?? .cycleSizes
        autoSaveLayouts = defaults.bool(forKey: Keys.autoSave)
        autoRestoreLayouts = defaults.bool(forKey: Keys.autoRestore)
        if let data = defaults.data(forKey: Keys.shortcuts),
           let map = try? JSONDecoder().decode(ShortcutMap.self, from: data) {
            shortcuts = map
        } else {
            shortcuts = ShortcutMap()
        }
    }

    func shortcut(for action: WindowAction) -> Shortcut? { shortcuts.shortcut(for: action) }

    func setShortcut(_ shortcut: Shortcut?, for action: WindowAction) {
        var map = shortcuts
        map.set(shortcut, for: action)
        shortcuts = map
    }

    func resetShortcuts() {
        var map = shortcuts
        map.resetToDefaults()
        shortcuts = map
    }

    // MARK: Launch at login

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Kilter: launch at login was not changed: \(error.localizedDescription)")
            }
        }
    }

    var launchAtLoginNeedsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }
}

/// The state of the Accessibility permission, so that the interface can follow it live.
final class PermissionState: ObservableObject {
    static let shared = PermissionState()
    @Published var isTrusted = Accessibility.isTrusted
}
