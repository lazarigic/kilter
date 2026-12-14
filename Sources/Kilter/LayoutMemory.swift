import AppKit
import KilterCore

/// Remembers where the windows are for each display setup ("laptop only", "laptop + 2 monitors"...)
/// and puts them back when that setup is connected again. Stored in UserDefaults, on this Mac only.
final class LayoutMemory {
    static let shared = LayoutMemory()

    private let storageKey = "savedLayouts"
    private var layouts: [String: SavedLayout] = [:]
    private var lastConfigKey = ""
    private var autosaveTimer: Timer?
    private var screenChangeWork: DispatchWorkItem?
    private var pendingSave: DispatchWorkItem?
    /// After a display change macOS moves windows around by itself. Do not save then, or the mess gets remembered.
    private var quietUntil = Date.distantPast
    private var settings: AppSettings { .shared }

    func start() {
        load()
        lastConfigKey = Displays.configuration(of: Displays.current()).key
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(screensChanged),
                                                          name: NSWorkspace.didWakeNotification, object: nil)
        let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in self?.autosave() }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        autosaveTimer = timer
    }

    /// For the menu: what is remembered for the setup that is connected now.
    var currentConfiguration: (key: String, name: String, layout: SavedLayout?) {
        let config = Displays.configuration(of: Displays.current())
        return (config.key, config.name, layouts[config.key])
    }

    /// After a manual layout change: save soon (but not after every single key press).
    func scheduleSave() {
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.autosave() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    @discardableResult
    func saveNow() -> Int? {
        guard Accessibility.isTrusted, Displays.isInSync, let layout = snapshot() else { return nil }
        layouts[layout.configKey] = layout
        persist()
        return layout.windows.count
    }

    /// - Returns: the number of windows moved, or nil when nothing is remembered for this setup.
    @discardableResult
    func restoreNow() -> Int? {
        guard Accessibility.isTrusted else { return nil }
        let displays = Displays.current()
        guard let layout = layouts[Displays.configuration(of: displays).key] else { return nil }
        quietUntil = Date().addingTimeInterval(5)

        let byKey = Dictionary(uniqueKeysWithValues: displays.map { ($0.key, $0) })
        let live = WindowEnumerator.windows(onScreenOnly: false)
        let pairs = LayoutMatcher.match(saved: layout.windows,
                                        live: live.map { LiveWindowInfo(bundleID: $0.bundleID, title: $0.title) })
        var moved = 0
        for pair in pairs {
            let saved = layout.windows[pair.saved]
            guard let display = byKey[saved.displayKey] else { continue }
            let target = saved.relativeFrame.offsetBy(dx: display.frame.minX, dy: display.frame.minY)
            let current = live[pair.live]
            if Layout.matches(current.frame, target, tolerance: CGSize(width: 2, height: 2)) { continue }
            WindowManager.shared.apply(target, to: current.window, currentFrame: current.frame, notify: false)
            moved += 1
        }
        return moved
    }

    // MARK: Private

    private func autosave() {
        pendingSave?.cancel()
        guard settings.autoSaveLayouts, Date() > quietUntil else { return }
        let config = Displays.configuration(of: Displays.current())
        // If the setup changed and the notification has not been handled yet, do not save.
        guard config.key == lastConfigKey else { return }
        saveNow()
    }

    @objc private func screensChanged() {
        quietUntil = Date().addingTimeInterval(10)
        screenChangeWork?.cancel()
        // Wait for macOS to settle (displays connect one by one, windows get moved).
        let work = DispatchWorkItem { [weak self] in self?.handleSettledScreens() }
        screenChangeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    private func handleSettledScreens() {
        guard Displays.isInSync else {
            screensChanged()
            return
        }
        let config = Displays.configuration(of: Displays.current())
        guard config.key != lastConfigKey else { return }
        lastConfigKey = config.key

        guard settings.autoRestoreLayouts, let layout = layouts[config.key] else { return }
        if let moved = restoreNow(), moved > 0 {
            HUD.show(L("Restored the layout for %@ (%@)", layout.configName, windowCount(moved)),
                     symbol: "rectangle.3.group")
        }
    }

    private func snapshot() -> SavedLayout? {
        let displays = Displays.current()
        let config = Displays.configuration(of: displays)
        var windows: [SavedWindow] = []
        for w in WindowEnumerator.windows(onScreenOnly: false) {
            guard let display = Layout.display(for: w.frame, in: displays) else { continue }
            windows.append(SavedWindow(bundleID: w.bundleID, title: w.title, displayKey: display.key,
                                       relativeFrame: w.frame.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)))
        }
        guard !windows.isEmpty else { return nil }
        return SavedLayout(configKey: config.key, configName: config.name, savedAt: Date(), windows: windows)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: SavedLayout].self, from: data) else { return }
        layouts = decoded
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(layouts) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
}
