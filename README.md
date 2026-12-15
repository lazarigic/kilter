<img src="docs/icon.png" width="128" height="128" alt="Kilter app icon">

# Kilter

A small menu bar app for macOS that puts your windows in order from the keyboard. Halves, quarters and
thirds, moving a window to another display, one shortcut that arranges every window into a grid, and a
memory for where your windows sit with each set of monitors.

"In kilter" means in good working order. That is the whole idea.

Kilter is one of a small set of free Mac productivity tools that [Lazar Igić](https://lazarigic.com)
built for himself and shares as they are. The other one is
[Lappet](https://github.com/lazarigic/lappet), a notch panel.

![A pile of four windows snaps into a grid, then into halves, then into two thirds and one third](docs/demo.gif)

Kilter is free and open source (MIT). It is a small Swift package with no dependencies, it never
connects to the network, and it is meant to be changed: the repository ships an [AGENTS.md](AGENTS.md)
so that you can point your own coding agent at it and reshape the shortcuts, the layouts or the grid
to fit how you work.

## What it does

- **Snaps the focused window** to a half, a quarter, a third or two thirds of the display, maximizes it,
  centers it, or puts it back where it was.
- **Press a half again** to step through the widths: half, two thirds, one third.
- **Moves windows between displays.** A window on the left half of the laptop lands on the left half of
  the monitor. A window that is not in a slot keeps its size, or shrinks to fit a smaller display.
- **Arranges every window at once** into a grid, on one display or on all of them. The window in front
  gets the largest cell.
- **Remembers layouts per display setup.** "Laptop only" and "laptop plus two monitors at the desk" are
  remembered separately, and windows go back to their places when those monitors are connected again.
- **Works on any mix of displays,** including monitors rotated to portrait, where thirds become rows.
- **Can be driven by other tools** through `kilter://` URLs.

| The menu | Settings | Shortcuts |
|---|---|---|
| <img src="docs/menu.png" alt="The Kilter menu with every action and its shortcut" width="250"> | <img src="docs/settings-general.png" alt="General settings: gap, repeat behaviour, layout memory, launch at login" width="290"> | <img src="docs/settings-shortcuts.png" alt="Shortcut settings: one recorder per action" width="290"> |

![Three windows arranged as a half and two quarters](docs/layout.png)

## Shortcuts

| Action | Shortcut |
|---|---|
| Left / right half | ⌃⌥← / ⌃⌥→ |
| Top / bottom half | ⌃⌥↑ / ⌃⌥↓ |
| Quarters: top left, top right, bottom left, bottom right | ⌃⌥U / ⌃⌥I / ⌃⌥J / ⌃⌥K |
| Thirds: first, center, last | ⌃⌥D / ⌃⌥F / ⌃⌥G |
| Two thirds: first, last | ⌃⌥E / ⌃⌥T |
| Maximize / almost maximize | ⌃⌥↩ / ⌃⌥⇧↩ |
| Maximize height | ⌃⌥⇧↑ |
| Center | ⌃⌥C |
| Restore previous size | ⌃⌥⌫ |
| Move to next / previous display | ⌃⌥⌘→ / ⌃⌥⌘← |
| Move to display 1 / 2 / 3 | ⌃⌥⌘1 / ⌃⌥⌘2 / ⌃⌥⌘3 |
| Arrange windows on this display | ⌃⌥R |
| Arrange windows on all displays | ⌃⌥⇧R |

⌃ is Control, ⌥ is Option, ⇧ is Shift, ⌘ is Command. Every shortcut can be changed or removed in
**Settings… → Shortcuts**. Displays are numbered left to right; **Show Display Numbers** in the menu
flashes the number on each one.

## Install

You need macOS 13 or later and Swift 5.10 or later, which comes with Xcode or with the Command Line
Tools (`xcode-select --install`). There is no download: you build the app on your own Mac with one command.

```bash
git clone https://github.com/lazarigic/kilter.git
cd kilter
./build.sh --install
```

This compiles Kilter, copies `Kilter.app` to `/Applications` and launches it (if your account cannot
write there, it goes to `~/Applications` instead, and the script prints where). A grid icon appears in
the menu bar. Other ways to run the script:

```bash
./build.sh         # build build/Kilter.app and stop
./build.sh --run   # build and launch from the build folder, without installing
swift test         # run the tests for the layout logic
```

### Grant the Accessibility permission

macOS only lets an app move the windows of other apps if you allow it. On first launch Kilter asks for
this, and until you grant it the menu bar icon is a warning triangle.

1. Open **System Settings → Privacy & Security → Accessibility**.
2. Turn on **Kilter**.

Kilter uses this permission to read and set the position and size of windows. To remember layouts it
also reads which app each window belongs to and the window's title, and keeps that on your Mac only
(see [Good to know](#good-to-know)). A message on screen confirms when it is ready.

### What ad-hoc signing means for you

Kilter is not signed with an Apple Developer certificate and is not notarized. `build.sh` signs it
"ad-hoc", which is enough to run it on the Mac that built it. Two things follow from that:

- **The permission does not survive a rebuild.** macOS ties the Accessibility permission to the exact
  build. Every time you rebuild, the Kilter switch in the list can still look on while the new build has
  no access. Remove the old entry with the minus button and add the app again, or reset it and let
  Kilter ask once more:

  ```bash
  tccutil reset Accessibility com.lazarigic.Kilter
  ```

- **Build it on the Mac where you use it.** A copy of `Kilter.app` sent to another Mac will be stopped
  by Gatekeeper, because it carries no certificate. Clone and build there instead.

If your keychain has an Apple Development certificate (free: sign in to Xcode with your Apple ID and
let it create one), `build.sh` finds it and signs with it, and the permission then stays in place
across rebuilds. To choose a certificate yourself, run `SIGN_IDENTITY="its name" ./build.sh`.

## Use it from other tools

Every action has a URL, so a launcher, a Shortcuts automation, a Stream Deck button or a shell script
can trigger it:

```bash
open -g "kilter://leftHalf"
open -g "kilter://tileScreen"
open -g "kilter://restoreLayout"
```

The `-g` keeps the app you are working in at the front. The names are the action names from
[WindowAction.swift](Sources/KilterCore/WindowAction.swift) (`left-half` works as well as `leftHalf`),
plus `saveLayout`, `restoreLayout`, `showDisplayNumbers` and `settings`.

## Good to know

- Windows in macOS full screen mode are left alone.
- "Arrange windows" works with the windows on the current Space that are visible, not minimized ones.
- Some apps refuse to go below a minimum size. Kilter places them as close to the slot as they allow.
- Shortcuts exist for displays 1 to 3. More displays are reachable from the menu.
- Settings and remembered layouts (app identifiers, window titles and positions) are stored on your
  Mac only, in the app's preferences. Turn off both layout switches in Settings if you do not want
  layouts remembered, and delete what is stored with the `defaults delete` line under Uninstall.
- The interface is in English, with a Serbian (Latin) translation that follows your system language.

## Uninstall

1. If you turned on **Launch Kilter at login**, turn it off in Settings.
2. Choose **Quit Kilter** from its menu and delete `Kilter.app` from `/Applications` (or from
   `~/Applications`, if the install script put it there).
3. Remove its settings and its entry in the Accessibility list:

   ```bash
   defaults delete com.lazarigic.Kilter
   tccutil reset Accessibility com.lazarigic.Kilter
   ```

## Make it yours

The code is split so that the interesting parts are easy to change:

- `Sources/KilterCore` is pure logic with no AppKit: coordinates, displays and their neighbours, the
  slots, the grid, shortcuts and layout memory. It is covered by the tests in `Tests/`.
- `Sources/Kilter` is the app around it: the Accessibility API, global shortcuts, the menu, the
  settings window and the URL commands.

[AGENTS.md](AGENTS.md) has a map of the code and step-by-step recipes for the usual changes: a
different shortcut, a new layout, a different grid, a new language, or a hook into another tool. It is
written for coding agents and reads fine for people.

## License

[MIT](LICENSE). Made by [Lazar Igić](https://lazarigic.com).
