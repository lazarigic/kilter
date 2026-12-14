import AppKit
import Combine
import KilterCore

@main
final class App: NSObject, NSApplicationDelegate {
    private var statusMenu: StatusMenuController?
    private var permissionTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    static func main() {
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        app.setActivationPolicy(.accessory) // a menu bar icon only, nothing in the Dock
        withExtendedLifetime(delegate) { app.run() }
    }

    static func activate() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Accessibility.configureTimeout()
        statusMenu = StatusMenuController()

        // Every trigger (shortcut, menu, kilter:// URL) ends in WindowManager.perform(_:).
        let hotKeys = HotKeyManager.shared
        hotKeys.onAction = { action in WindowManager.shared.perform(action) }
        AppSettings.shared.$shortcuts
            .sink { map in hotKeys.register(map.all) }
            .store(in: &cancellables)

        WindowManager.shared.onLayoutChanged = { LayoutMemory.shared.scheduleSave() }
        LayoutMemory.shared.start()

        if !Accessibility.isTrusted {
            Accessibility.requestAccess()
            watchPermission()
        }
    }

    /// The permission is granted in System Settings while the app is running, so poll until it arrives.
    private func watchPermission() {
        permissionTimer?.invalidate()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] timer in
            guard Accessibility.isTrusted else { return }
            timer.invalidate()
            PermissionState.shared.isTrusted = true
            self?.statusMenu?.updateIcon()
            HUD.show(L("Kilter is ready. Try ⌃⌥←"), symbol: "checkmark.circle")
            LayoutMemory.shared.scheduleSave()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Opening the app again from Finder or Spotlight shows Settings (the only icon is in the menu bar).
        SettingsWindowController.shared.show()
        return false
    }

    /// `kilter://<action>` URLs, so that other tools can trigger actions. See URLCommands.swift.
    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach(URLCommands.handle)
    }
}
