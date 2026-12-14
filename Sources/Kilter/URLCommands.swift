import AppKit
import KilterCore

/// Lets other tools (a launcher, Shortcuts, a Stream Deck button, a shell script) run Kilter actions:
///
///     open -g "kilter://leftHalf"
///     open -g "kilter://tileScreen"
///
/// The name after `kilter://` is a `WindowAction` raw value, matched without regard to case or dashes,
/// so `kilter://left-half` works too. A few extra commands that are not window actions are listed below.
/// Use `open -g` so that the app you are working in stays in front.
enum URLCommands {
    static let scheme = "kilter"

    static func handle(_ url: URL) {
        guard url.scheme?.lowercased() == scheme else { return }
        let name = normalize(url.host ?? url.path)

        switch name {
        case "savelayout":
            LayoutMemory.shared.saveNow()
        case "restorelayout":
            LayoutMemory.shared.restoreNow()
        case "showdisplaynumbers":
            HUD.identifyDisplays()
        case "settings":
            SettingsWindowController.shared.show()
        default:
            guard let action = WindowAction.allCases.first(where: { normalize($0.rawValue) == name }) else {
                NSLog("Kilter: unknown command in \(url.absoluteString)")
                NSSound.beep()
                return
            }
            whenAnotherAppIsInFront { WindowManager.shared.perform(action) }
        }
    }

    private static func normalize(_ name: String) -> String {
        name.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// `open` without `-g` brings Kilter to the front. Hand the focus back to the app the user was in
    /// before moving its window. If Kilter's Settings window is open it stays in front, and the action
    /// goes to the app right behind it (see `AXWindow.focused()`).
    private static func whenAnotherAppIsInFront(_ work: @escaping () -> Void) {
        let hasOwnWindow = NSApp.windows.contains { $0.isVisible && $0.canBecomeKey }
        if NSApp.isActive, !hasOwnWindow {
            NSApp.hide(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }
}
