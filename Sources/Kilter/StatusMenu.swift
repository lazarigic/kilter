import AppKit
import KilterCore

/// The menu bar icon and its menu. The menu is rebuilt every time it opens,
/// so it always shows the displays that are connected now and the current permission state.
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()

    override init() {
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        updateIcon()
    }

    func updateIcon() {
        let trusted = PermissionState.shared.isTrusted
        let name = trusted ? "rectangle.split.2x2" : "exclamationmark.triangle"
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "Kilter")
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.toolTip = trusted ? "Kilter" : L("Kilter needs the Accessibility permission")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuild()
    }

    private func rebuild() {
        menu.removeAllItems()
        let settings = AppSettings.shared

        if !PermissionState.shared.isTrusted {
            let warning = item(L("Grant Accessibility Access…"), #selector(openAccessibility))
            warning.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)
            menu.addItem(warning)
            menu.addItem(.separator())
        }

        addActions([.leftHalf, .rightHalf, .topHalf, .bottomHalf], to: menu)
        menu.addItem(.separator())
        addActions([.topLeft, .topRight, .bottomLeft, .bottomRight], to: menu)
        menu.addItem(.separator())

        let thirds = NSMenu()
        addActions([.firstThird, .centerThird, .lastThird, .firstTwoThirds, .lastTwoThirds], to: thirds)
        menu.addItem(submenuItem(L("Thirds"), thirds, symbol: "rectangle.split.3x1"))
        menu.addItem(.separator())

        addActions([.maximize, .almostMaximize, .maximizeHeight, .center, .restore], to: menu)
        menu.addItem(.separator())

        // Displays
        let displays = Displays.current()
        menu.addItem(header(L("Displays (%d connected)", displays.count)))
        addActions([.nextDisplay, .previousDisplay], to: menu, enabled: displays.count > 1)
        for (index, display) in displays.enumerated() {
            let size = "\(Int(display.frame.width))×\(Int(display.frame.height))"
            let title = "\(index + 1) · \(display.name)  (\(size))"
            let action: WindowAction? = [.display1, .display2, .display3].first { $0.displayIndex == index }
            let menuItem: NSMenuItem
            if let action {
                menuItem = actionItem(action, title: title)
            } else {
                menuItem = item(title, #selector(moveToDisplay(_:)))
                menuItem.tag = index
            }
            menuItem.toolTip = L("Move the focused window to this display")
            menuItem.isEnabled = displays.count > 1
            menu.addItem(menuItem)
        }
        menu.addItem(item(L("Show Display Numbers"), #selector(identifyDisplays)))
        menu.addItem(.separator())

        addActions([.tileScreen, .tileAllScreens], to: menu)
        menu.addItem(.separator())

        menu.addItem(submenuItem(L("Layout for These Displays"), layoutMenu(settings), symbol: "rectangle.3.group"))
        menu.addItem(.separator())

        let prefs = item(L("Settings…"), #selector(openSettings))
        prefs.keyEquivalent = ","
        menu.addItem(prefs)
        menu.addItem(item(L("About Kilter"), #selector(openAbout)))
        let quit = item(L("Quit Kilter"), #selector(quit))
        quit.keyEquivalent = "q"
        menu.addItem(quit)
    }

    private func layoutMenu(_ settings: AppSettings) -> NSMenu {
        let sub = NSMenu()
        sub.autoenablesItems = false
        let config = LayoutMemory.shared.currentConfiguration
        sub.addItem(header(config.name))
        if let layout = config.layout {
            let formatter = RelativeDateTimeFormatter()
            formatter.locale = interfaceLocale
            let when = formatter.localizedString(for: layout.savedAt, relativeTo: Date())
            sub.addItem(disabled(L("Saved %@ · %@", when, windowCount(layout.windows.count))))
        } else {
            sub.addItem(disabled(L("Nothing saved yet")))
        }
        sub.addItem(.separator())
        sub.addItem(item(L("Save Current Layout"), #selector(saveLayout)))
        let restore = item(L("Restore Saved Layout"), #selector(restoreLayout))
        restore.isEnabled = config.layout != nil
        sub.addItem(restore)
        sub.addItem(.separator())
        let autoSave = item(L("Save Layouts Automatically"), #selector(toggleAutoSave))
        autoSave.state = settings.autoSaveLayouts ? .on : .off
        sub.addItem(autoSave)
        let autoRestore = item(L("Restore Layout When Displays Change"), #selector(toggleAutoRestore))
        autoRestore.state = settings.autoRestoreLayouts ? .on : .off
        sub.addItem(autoRestore)
        return sub
    }

    // MARK: Building blocks

    private func addActions(_ actions: [WindowAction], to menu: NSMenu, enabled: Bool = true) {
        for action in actions {
            let i = actionItem(action, title: L(action.title))
            i.isEnabled = enabled
            menu.addItem(i)
        }
    }

    private func actionItem(_ action: WindowAction, title: String) -> NSMenuItem {
        let i = item(title, #selector(performAction(_:)))
        i.representedObject = action.rawValue
        if let shortcut = AppSettings.shared.shortcut(for: action) {
            if let equivalent = KeyNames.menuKeyEquivalent(for: shortcut.keyCode) {
                i.keyEquivalent = equivalent
                i.keyEquivalentModifierMask = KeyNames.modifierFlags(fromCarbon: shortcut.modifiers)
            } else {
                i.title = "\(title)\t\(KeyNames.display(shortcut))"
            }
        }
        return i
    }

    private func item(_ title: String, _ selector: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        i.target = self
        return i
    }

    private func submenuItem(_ title: String, _ submenu: NSMenu, symbol: String) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        i.submenu = submenu
        return i
    }

    private func header(_ title: String) -> NSMenuItem {
        if #available(macOS 14.0, *) { return NSMenuItem.sectionHeader(title: title) }
        return disabled(title)
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.isEnabled = false
        return i
    }

    // MARK: Actions

    @objc private func performAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let action = WindowAction(rawValue: raw) else { return }
        // Wait for the menu to close, so that the focused window is "in front" again.
        DispatchQueue.main.async { WindowManager.shared.perform(action) }
    }

    @objc private func moveToDisplay(_ sender: NSMenuItem) {
        let index = sender.tag
        DispatchQueue.main.async { WindowManager.shared.moveFocusedWindow(toDisplayAt: index) }
    }

    @objc private func identifyDisplays() { HUD.identifyDisplays() }

    @objc private func saveLayout() {
        if let count = LayoutMemory.shared.saveNow() {
            HUD.show(L("Saved: %@", windowCount(count)), symbol: "checkmark.circle")
        } else {
            HUD.show(L("No windows to save"), symbol: "macwindow")
        }
    }

    @objc private func restoreLayout() {
        guard let moved = LayoutMemory.shared.restoreNow() else { return NSSound.beep() }
        HUD.show(moved == 0 ? L("Windows are already in place") : L("Restored: %@", windowCount(moved)),
                 symbol: "rectangle.3.group")
    }

    @objc private func toggleAutoSave() { AppSettings.shared.autoSaveLayouts.toggle() }
    @objc private func toggleAutoRestore() { AppSettings.shared.autoRestoreLayouts.toggle() }

    @objc private func openAccessibility() {
        Accessibility.requestAccess()
        Accessibility.openSystemSettings()
    }

    @objc private func openSettings() { SettingsWindowController.shared.show() }

    @objc private func openAbout() {
        App.activate()
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: NSAttributedString(
                string: L("Arrange windows on every connected display from the keyboard.\nShortcuts: ⌃⌥ + arrows, U/I/J/K, D/F/G/E/T, ↩, C, ⌫\nDisplays: ⌃⌥⌘ + ←/→ or 1/2/3"),
                attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]),
        ])
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
