# AGENTS.md

Guidance for coding agents (and people) changing Kilter. Kilter is a macOS menu bar app that arranges
windows from the keyboard. It is a Swift package with no third-party dependencies, built into an app
bundle by a shell script. There is no Xcode project.

## Commands

```bash
swift build            # compile (debug)
swift test             # run the unit tests for the logic in KilterCore
./build.sh             # release build, assembled and signed as build/Kilter.app
./build.sh --run       # the same, then launch it from build/
./build.sh --install   # the same, then copy to /Applications and launch
./tools/release.sh     # universal build, zipped with checksums in build/release/ (uploads nothing)
```

Run `swift build && swift test` after every change. Both finish in seconds. Requirements: macOS 13+,
Swift 5.10+ (Xcode or the Command Line Tools).

## Map of the code

```
Package.swift                  two targets: KilterCore (library) and Kilter (executable), plus tests
build.sh                       builds the .app: compile, draw icon, copy Info.plist and *.lproj, codesign
install.sh                     one-line installer for users: downloads the latest release, checks it, installs
tools/release.sh               makes Kilter.zip, Kilter-<version>.zip and SHA256SUMS; signs and notarizes if
                               the credentials are in the environment. Steps are in docs/building.md
Resources/Info.plist           version, bundle id com.lazarigic.Kilter, LSUIElement (no Dock icon), kilter:// scheme
Resources/<lang>.lproj/        translations (English is the key, see "Text and translations")
tools/make-icon.swift          draws the app icon with AppKit, run by build.sh. docs/icon.png is a
                               512 px copy for the README: export it again when the icon changes

Sources/KilterCore/            pure logic. No AppKit, no side effects, fully unit tested.
  Geometry.swift               Coordinates (Cocoa ↔ AX flip), Display, UnitRect, Layout:
                               frame(for:in:gap:), display lookup, neighbor(of:), transfer(...), tileUnits(count:)
  WindowAction.swift           ActionGroup, WindowAction (every action, its title, group and slots),
                               RepeatBehavior, ActionPlanner (action + window frame → target frame)
  Shortcut.swift               Shortcut, KeyCode constants, defaultShortcut per action, ShortcutMap
  SavedLayout.swift            SavedWindow, SavedLayout, DisplayConfiguration keys, LayoutMatcher

Sources/Kilter/                the app. Everything that touches macOS.
  App.swift                    entry point, wires shortcuts → WindowManager, asks for the permission
  WindowManager.swift          perform(_:) runs an action on the focused window; tiling; restore memory
  Accessibility.swift          permission check, AXUIElement helpers, AXWindow, WindowEnumerator
  Displays.swift               NSScreen → [Display] in AX coordinates, stable display keys
  HotKeys.swift                global shortcuts (Carbon RegisterEventHotKey), key names for display
  StatusMenu.swift             the menu bar icon and menu (rebuilt on every open)
  SettingsView.swift           SwiftUI settings window: General and Shortcuts tabs, shortcut recorder
  AppSettings.swift            user settings in UserDefaults; launch at login (SMAppService)
  LayoutMemory.swift           saves and restores window positions per display setup
  HUD.swift                    short on-screen messages and the big display numbers
  URLCommands.swift            kilter://<action> URLs for other tools
  Localization.swift           L("English text"), windowCount(_:)

Tests/KilterCoreTests/         XCTest: geometry, planner, actions, shortcuts, saved layouts
```

### How an action flows

1. A trigger fires: a global shortcut (`HotKeyManager`), a menu item (`StatusMenuController`) or a
   `kilter://` URL (`URLCommands`). All three call `WindowManager.shared.perform(action)`.
2. `WindowManager` reads the focused window's frame through the Accessibility API (`AXWindow.focused()`).
3. `ActionPlanner.target(for:windowFrame:)` in KilterCore returns the new frame. It is a pure function
   of the action, the current frame, the connected displays, the gap and the repeat behaviour.
4. `WindowManager.apply` sets the frame (`AXWindow.setFrame`) and remembers the old one for "restore".
5. `onLayoutChanged` tells `LayoutMemory` to save the layout for the current display setup soon.

`tileScreen` and `tileAllScreens` skip step 3 and use `Layout.tileUnits(count:portrait:)` for all
visible windows instead.

### Things that will trip you up

- **Two coordinate systems.** NSScreen is bottom-left origin, y up. The Accessibility API is top-left
  origin of the primary display, y down. KilterCore works only in the second ("AX") system.
  `Displays.current()` does the conversion once, with `Coordinates.flip`.
- **`UnitRect(x0, y0, x1, y1)`** is in fractions of the display's visible area, with y measured from
  the top. `UnitRect(0, 0, 0.5, 1)` is the left half.
- **The `switch` statements that define an action are exhaustive on purpose:** `title`, `group`,
  `units(portrait:)` and `defaultShortcut`. When you add a case the compiler stops at each of them. Do not
  add `default:` branches there to silence it. The helpers that only pick out a few cases
  (`displayIndex`, `crossDisplayDirection`, `oppositeHalf`, `ActionPlanner.target`) do have a `default`.
- **An action's raw value is persistent.** It is the key in the user's saved shortcuts and the name in
  `kilter://` URLs. Renaming a case silently drops the user's custom shortcut for it.
- **The Accessibility permission is tied to the build.** With ad-hoc signing, every rebuild of
  `Kilter.app` needs the permission granted again (`tccutil reset Accessibility com.lazarigic.Kilter`,
  then relaunch). To avoid that while developing, start the binary from a terminal that already has the
  Accessibility permission: `build/Kilter.app/Contents/MacOS/Kilter`. macOS then checks the terminal's
  permission, not Kilter's.
- **You cannot unit test the app target.** Put logic you want tested in KilterCore and keep
  `Sources/Kilter` a thin layer over macOS APIs.
- **Only one instance should run.** `./build.sh --run` and `--install` stop a running Kilter first.

## Text and translations

Interface text is written in English in the code and wrapped in `L("...")`. The English text is also
the lookup key for `Resources/<language>.lproj/Localizable.strings`. Titles defined in KilterCore
(`WindowAction.title`, `ActionGroup.title`, `RepeatBehavior.title`) are plain English strings that the
app passes through `L(...)` when it shows them.

- New text: write `L("Your text")`. Without a translation it shows as written, so English needs nothing more.
- Text with values: `L("Saved: %@", value)`. In a translation, use `%1$@`, `%2$@` to reorder.
- Window counts go through `windowCount(n)`, with plural rules in `Localizable.stringsdict`.
- To translate, add a line `"Your text" = "...";` to each `Localizable.strings`.
- To add a language, copy `Resources/sr-Latn.lproj` to `Resources/<code>.lproj`, translate the right
  hand sides in `Localizable.strings`, and rewrite the plural forms in `Localizable.stringsdict` for that
  language (the categories differ: English has `one` and `other`, Serbian also `few`). `build.sh` copies
  every `*.lproj` folder into the app.

## Recipes

Each recipe ends with `swift build && swift test`, then `./build.sh --run` to try it.

### Change a default shortcut

Defaults live in `WindowAction.defaultShortcut` in `Sources/KilterCore/Shortcut.swift`. A shortcut is a
virtual key code plus Carbon modifier flags.

```swift
// Maximize on ⌃⌥M instead of ⌃⌥↩
case .maximize: return Shortcut(keyCode: KeyCode.m, modifiers: co)
```

1. If the key is not in `enum KeyCode` yet, add it: `public static let m: UInt32 = 0x2E`. The values are
   the `kVK_ANSI_*` constants from Carbon's `HIToolbox/Events.h` (they name the physical key).
2. Modifiers are `Shortcut.control`, `.option`, `.shift`, `.command`, combined with `|`. The local
   constants `co`, `cos`, `coc` in that function are ⌃⌥, ⌃⌥⇧ and ⌃⌥⌘.
3. Return `nil` to ship an action with no shortcut.
4. `ShortcutTests.testDefaultShortcutsAreUnique` fails if two actions share a default. Keep it passing.
5. Update the shortcut table in `README.md`.

A user who already changed that shortcut in Settings keeps their choice; defaults only apply where there
is no override. To change shortcuts for yourself only, use **Settings… → Shortcuts** and touch no code.

### Add a new layout

Example: "Center Half", the middle 50% of the display at full height, on ⌃⌥H. All edits but the menu
line and the README are in `Sources/KilterCore`.

1. `WindowAction.swift`: add the case to the enum, next to its relatives.

   ```swift
   case firstThird, centerThird, lastThird, firstTwoThirds, lastTwoThirds, centerHalf
   ```

2. Build. The compiler now reports each `switch` that needs the new case. Fill them in:

   ```swift
   // var title
   case .centerHalf: return "Center Half"
   // var group  (add it to the list of an existing group)
   case .firstThird, .centerThird, .lastThird, .firstTwoThirds, .lastTwoThirds, .centerHalf: return .thirds
   // func units(portrait:)  (x0, y0, x1, y1 in fractions, y from the top)
   case .centerHalf: return columns([UnitRect(0.25, 0, 0.75, 1)])
   ```

   `columns(...)` turns the slot into a row on portrait monitors. Leave it out for a slot that should
   not rotate. Return several rects to make repeated presses step through them, as the halves do.

3. `Shortcut.swift`: add `public static let h: UInt32 = 0x04` to `KeyCode` and a default shortcut
   (or `return nil`):

   ```swift
   case .centerHalf: return Shortcut(keyCode: KeyCode.h, modifiers: co)
   ```

4. `Sources/Kilter/StatusMenu.swift`: add `.centerHalf` to the `addActions([...])` call for the menu
   section it belongs in (here the `thirds` submenu). Settings → Shortcuts lists it automatically,
   because that screen iterates `WindowAction.allCases` by group.

5. Optional: add `"Center Half" = "...";` to `Resources/sr-Latn.lproj/Localizable.strings`, and a test
   in `PlannerTests` in the style of the existing ones:

   ```swift
   func testCenterHalf() {
       let p = planner([laptop])
       XCTAssertEqual(p.target(for: .centerHalf, windowFrame: CGRect(x: 100, y: 100, width: 500, height: 500)),
                      CGRect(x: 378, y: 33, width: 756, height: 949))
   }
   ```

Nothing else is needed. The new slot works from the shortcut, the menu and `kilter://centerHalf`, and
because `knownLayouts` collects every action's slots, a window in it keeps the slot when it moves to
another display.

For an action that is not a fixed slot (it depends on the current frame, like `center` or
`maximizeHeight`), return `[]` from `units` and add a `case` to `ActionPlanner.target(for:windowFrame:)`.

### Change the grid ("arrange windows")

The grid is one pure function: `Layout.tileUnits(count:portrait:)` in `Sources/KilterCore/Geometry.swift`.
It returns one `UnitRect` per window; the first rect goes to the frontmost window. `WindowManager.tile`
maps windows to rects and applies the gap.

Example: a main window on the left taking 60% of the width, everything else stacked on the right.

```swift
public static func tileUnits(count n: Int, portrait: Bool) -> [UnitRect] {
    guard n > 0 else { return [] }
    guard n > 1 else { return [.full] }
    let split: CGFloat = 0.6
    var result = [UnitRect(0, 0, split, 1)]
    let rest = n - 1
    for r in 0..<rest {
        result.append(UnitRect(split, CGFloat(r) / CGFloat(rest), 1, CGFloat(r + 1) / CGFloat(rest)))
    }
    return portrait ? result.map(\.transposed) : result
}
```

Then update the tests in `GeometryTests`: `testThreeWindowsTileAsHalfPlusStack` encodes the default
grid and needs the new expected rects; `testTileUnitsCoverScreenWithoutOverlap` checks that any grid
covers the display exactly once and should keep passing.

To change which windows take part (for example to skip an app), edit `WindowEnumerator.windows` in
`Sources/Kilter/Accessibility.swift` or filter `group` in `WindowManager.tile`. The order of the windows
is front to back.

### Hook Kilter to another tool

**Another tool triggers Kilter.** Nothing to build: every action already has a URL.

```bash
open -g "kilter://leftHalf"          # any WindowAction raw value; "left-half" also works
open -g "kilter://tileAllScreens"
open -g "kilter://saveLayout"        # also: restoreLayout, showDisplayNumbers, settings
```

Use that line in a Raycast or Alfred script, a Shortcuts "Open URL" step, a Stream Deck "Open" button,
`hs.urlevent.openURL("kilter://leftHalf")` in Hammerspoon, or a shell alias. To add a command that is not
a window action, add a `case` to the `switch` in `URLCommands.handle` (names are compared in lower case
with dashes removed, so write the case label in lower case).

**Kilter triggers another tool.** Every `WindowAction` passes through `WindowManager.perform(_:)`,
whether it came from a shortcut, the menu or a URL, so that is the place for a hook. This example runs a
script of yours after each action, with the action name as its argument:

```swift
// Sources/Kilter/WindowManager.swift
func perform(_ action: WindowAction) {
    guard ensureTrusted() else { return }
    defer { runHook(action) }
    ...
}

private func runHook(_ action: WindowAction) {
    let script = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/kilter/on-action.sh")
    guard FileManager.default.isExecutableFile(atPath: script.path) else { return }
    let process = Process()
    process.executableURL = script
    process.arguments = [action.rawValue]
    try? process.run()
}
```

Three things do not go through `perform`: moving to display 4 and up from the menu
(`WindowManager.moveFocusedWindow(toDisplayAt:)`), and saving or restoring a layout
(`LayoutMemory.saveNow()` and `restoreNow()`). To react to any change of window positions, whatever
caused it, hook `onLayoutChanged` instead (it is set in `App.swift`).
To post to a web service, use `URLSession` in the same place. Kilter has no sandbox, so there is
nothing to configure, but say so in the README if you publish a fork that talks to the network.

### Add a setting

1. `AppSettings.swift`: add a key to `Keys`, a default in `defaults.register`, a `@Published` property
   with a `didSet` that writes it, and a line in `init` that reads it. Copy how `gap` does it.
2. `SettingsView.swift`: add a control to `GeneralSettingsView`, bound to `$settings.yourProperty`.
3. Read it where it matters through `AppSettings.shared`. If the logic lives in KilterCore, pass the
   value in as a parameter (as `gap` and `repeatBehavior` are passed to `ActionPlanner`), so that the
   core stays free of app state and easy to test.

### Rename the app

The name appears in: `Package.swift` (package, targets), the folders `Sources/Kilter`,
`Sources/KilterCore`, `Tests/KilterCoreTests`, the `import KilterCore` lines, `APP_NAME` in `build.sh`
and `tools/release.sh`, the names, bundle id, repository URL and `KILTER_*` variables in `install.sh`,
`Resources/Info.plist` (name, executable, bundle identifier, URL scheme), `URLCommands.scheme`, the
hot key signature in `HotKeys.swift`, interface text containing "Kilter" (and its translations), and the
docs. A new bundle identifier means a fresh set of settings and a new Accessibility entry.

## House rules

- Keep KilterCore free of AppKit and of global state. If it can be a pure function, it goes there with a test.
- No third-party dependencies. The app builds with a bare toolchain and should keep doing so.
- No network access. Kilter does not phone home, check for updates or collect anything. (`install.sh`
  downloads the release. The app itself never connects.)
- The names `Kilter.zip` and `SHA256SUMS` are fixed: the README button and `install.sh` depend on them.
- Never commit build output (`.build/`, `build/`), exported settings, or screenshots of a real desktop.
- Interface text is in English in the code. Translations are optional and live only in `Resources/`.
- When behaviour changes, update `README.md` (the shortcut table most of all) in the same change.
