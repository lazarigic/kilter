<div align="center">

<img src="docs/icon.png" width="128" height="128" alt="Kilter app icon">

# Kilter

A small menu bar app that puts your Mac's windows in order from the keyboard.

<a href="https://github.com/lazarigic/kilter/releases/latest/download/Kilter.zip"><img src="docs/download.svg" width="240" height="64" alt="Download for macOS"></a>

<sub>Free, for Apple Silicon and Intel. macOS blocks the first open: <a href="#download-it-yourself">how to allow it</a>.</sub>

<a href="#install"><img src="https://img.shields.io/badge/macOS-13%2B-1d1d1f" alt="macOS 13 or later"></a>
<a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-3b5bdb" alt="MIT license"></a>

<img src="docs/demo.gif" alt="A pile of four windows snaps into a grid, then into halves, then into two thirds and one third">

</div>

Halves, quarters and thirds, moving a window to another display, one shortcut that arranges every window
into a grid, and a memory for where your windows sit with each set of monitors. "In kilter" means in good
working order. That is the whole idea.

## Install

Kilter needs macOS 13 or later. Pick one of the three ways, then [grant the permission](#grant-the-accessibility-permission).

### One line in Terminal

```bash
curl -fsSL https://raw.githubusercontent.com/lazarigic/kilter/main/install.sh | bash
```

This downloads the latest release, verifies its checksum, puts `Kilter.app` in `/Applications` (or in
`~/Applications` if your account cannot write there) and opens it. It needs no Xcode and no `sudo`. You
can [read the script](install.sh) first.

### Download it yourself

Kilter is not notarized by Apple, because that takes a paid developer account. macOS therefore blocks a
copy downloaded with a browser until you allow it, once:

1. Download [Kilter.zip](https://github.com/lazarigic/kilter/releases/latest/download/Kilter.zip), unzip
   it and move `Kilter.app` to your **Applications** folder.
2. Open Kilter. macOS says that it cannot check the app. Click **Done**, not Move to Trash.
3. Open **System Settings → Privacy & Security**, scroll down to **Security** and click **Open Anyway**.
   The button is there for about an hour after step 2.
4. Enter your login password. If the warning appears once more, click **Open**.

These are [Apple's own steps](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac) for such apps, and Apple
advises using them only for software you trust. If you would rather not, build Kilter from source.
The one-line install skips this block, because macOS checks only files that a browser or a similar app
has marked as downloaded.

### Build from source

With Xcode or the Command Line Tools (`xcode-select --install`), Swift 5.10 or later:

```bash
git clone https://github.com/lazarigic/kilter.git
cd kilter
./build.sh --install
```

More about building, signing and releases is in [docs/building.md](docs/building.md).

### Grant the Accessibility permission

macOS only lets an app move the windows of other apps if you allow it. Until you do, the Kilter icon in
the menu bar is a warning triangle.

1. Open Kilter. macOS asks about Accessibility: click **Open System Settings**. (Or go there yourself:
   **System Settings → Privacy & Security → Accessibility**.)
2. Turn on **Kilter** in the list. If it is not there, click **+** and choose `Kilter.app`.
3. A message on screen says that Kilter is ready. Try ⌃⌥←.

Kilter uses this permission to read and set the position and size of windows. To remember layouts it
also reads which app each window belongs to and the window's title, and keeps that on your Mac only
(see [Good to know](#good-to-know)).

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

## Update

Run the one-line install again, or download the new version and replace the old app (macOS then blocks
the first open again, as [above](#download-it-yourself)). Kilter does not check for updates itself.

After an update you have to grant the permission again. macOS ties it to the app's signature, and without
a paid certificate every version has a different one. The switch can still look on while the new version
has no access. To fix that:

1. Choose **Quit Kilter** from its menu.
2. Run this in Terminal. It removes only Kilter's own entry from the list:

   ```bash
   tccutil reset Accessibility com.lazarigic.Kilter
   ```

3. Open Kilter and turn it on in **Accessibility** as above.

Your shortcuts, settings and remembered layouts stay as they were.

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
   `~/Applications`, if it was installed there).
3. Remove its settings and its entry in the Accessibility list:

   ```bash
   defaults delete com.lazarigic.Kilter
   tccutil reset Accessibility com.lazarigic.Kilter
   ```

## Make it yours

Kilter is a small Swift package with no dependencies, it never connects to the network, and it is meant
to be changed. Point your own coding agent at the repository and reshape the shortcuts, the layouts or
the grid to fit how you work. The code is split so that the interesting parts are easy to change:

- `Sources/KilterCore` is pure logic with no AppKit: coordinates, displays and their neighbours, the
  slots, the grid, shortcuts and layout memory. It is covered by the tests in `Tests/`.
- `Sources/Kilter` is the app around it: the Accessibility API, global shortcuts, the menu, the
  settings window and the URL commands.

[AGENTS.md](AGENTS.md) has a map of the code and step-by-step recipes for the usual changes: a
different shortcut, a new layout, a different grid, a new language, or a hook into another tool. It is
written for coding agents and reads fine for people.

## License

[MIT](LICENSE). Kilter is one of a small set of free Mac productivity tools that
[Lazar Igić](https://lazarigic.com) built for himself and shares as they are. The other one is
[Lappet](https://github.com/lazarigic/lappet), a notch panel.
