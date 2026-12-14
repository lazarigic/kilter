import AppKit
import KilterCore

/// Runs actions on windows: reads the window through the Accessibility API, asks `ActionPlanner` where it
/// should go and sets the new frame. Also remembers each window's previous frame for "Restore Previous Size".
///
/// `perform(_:)` is the single entry point for shortcuts, the menu and kilter:// URLs. It is the place
/// to hook in anything that should happen whenever an action runs.
final class WindowManager {
    static let shared = WindowManager()

    /// Called after every layout change (for automatic saving).
    var onLayoutChanged: (() -> Void)?

    private var restoreFrames: [WindowKey: CGRect] = [:]
    /// The frames we set last (requested and actual, because some apps round their size).
    private var lastSetFrames: [WindowKey: [CGRect]] = [:]
    private var settings: AppSettings { .shared }

    private func planner(_ displays: [Display]) -> ActionPlanner {
        ActionPlanner(displays: displays, gap: CGFloat(settings.gap), repeatBehavior: settings.repeatBehavior)
    }

    func perform(_ action: WindowAction) {
        guard ensureTrusted() else { return }

        switch action {
        case .tileScreen:
            tileCurrentScreen()
            return
        case .tileAllScreens:
            tile(displays: Displays.current())
            return
        default:
            break
        }

        guard let window = AXWindow.focused(), let frame = window.frame else { return fail() }
        guard !window.isFullScreen else {
            HUD.show(L("The window is in full screen"), symbol: "arrow.down.right.and.arrow.up.left")
            return
        }

        if action == .restore {
            guard let previous = restoreFrames[window.key] else { return fail() }
            window.setFrame(previous)
            restoreFrames[window.key] = nil
            lastSetFrames[window.key] = nil
            onLayoutChanged?()
            return
        }

        let displays = Displays.current()
        guard let target = planner(displays).target(for: action, windowFrame: frame) else {
            if action.group == .displays, displays.count == 1 {
                HUD.show(L("Only one display is connected"), symbol: "display")
            } else {
                fail()
            }
            return
        }
        apply(target, to: window, currentFrame: frame)
    }

    /// Moves the focused window to the display with the given index (from the menu, also for display 4 and up).
    func moveFocusedWindow(toDisplayAt index: Int) {
        guard ensureTrusted() else { return }
        guard let window = AXWindow.focused(), let frame = window.frame, !window.isFullScreen,
              let target = planner(Displays.current()).target(movingToDisplayAt: index, windowFrame: frame) else {
            return fail()
        }
        apply(target, to: window, currentFrame: frame)
    }

    // MARK: Arranging all windows

    private func tileCurrentScreen() {
        let displays = Displays.current()
        let focusedFrame = AXWindow.focused()?.frame
        let display = focusedFrame.flatMap { Layout.display(for: $0, in: displays) } ?? Displays.underMouse(in: displays)
        guard let display else { return fail() }
        tile(displays: [display], allDisplays: displays)
    }

    private func tile(displays targets: [Display], allDisplays: [Display]? = nil) {
        let displays = allDisplays ?? targets
        let windows = WindowEnumerator.windows(onScreenOnly: true)
        var groups: [UInt32: [WindowSnapshot]] = [:]
        for w in windows {
            guard let d = Layout.display(for: w.frame, in: displays) else { continue }
            groups[d.id, default: []].append(w)
        }

        var moved = 0
        for display in targets {
            let group = groups[display.id] ?? []
            let units = Layout.tileUnits(count: group.count, portrait: display.isPortrait)
            for (snapshot, unit) in zip(group, units) {
                let target = Layout.frame(for: unit, in: display.visibleFrame, gap: CGFloat(settings.gap))
                apply(target, to: snapshot.window, currentFrame: snapshot.frame, notify: false)
                moved += 1
            }
        }
        if moved == 0 {
            HUD.show(L("No windows to arrange"), symbol: "macwindow")
        } else {
            onLayoutChanged?()
        }
    }

    // MARK: Applying

    func apply(_ target: CGRect, to window: AXWindow, currentFrame: CGRect, notify: Bool = true) {
        let key = window.key
        let tolerance = CGSize(width: 2, height: 2)
        // If the window was moved by hand in the meantime, the current frame becomes the new "previous" one.
        if let last = lastSetFrames[key], last.contains(where: { Layout.matches(currentFrame, $0, tolerance: tolerance) }) {
            // Still where we put it: keep the original frame for restoring.
        } else {
            restoreFrames[key] = currentFrame
        }

        window.setFrame(target)
        lastSetFrames[key] = [target] + (window.frame.map { [$0] } ?? [])

        if restoreFrames.count > 500 { pruneMemory() }
        if notify { onLayoutChanged?() }
    }

    private func pruneMemory() {
        let alive = restoreFrames.keys.filter { $0.element.value(kAXRoleAttribute) != nil }
        restoreFrames = restoreFrames.filter { alive.contains($0.key) }
        lastSetFrames = lastSetFrames.filter { alive.contains($0.key) }
    }

    private func ensureTrusted() -> Bool {
        if Accessibility.isTrusted { return true }
        Accessibility.requestAccess()
        HUD.show(L("Kilter needs the Accessibility permission"), symbol: "lock")
        return false
    }

    private func fail() {
        NSSound.beep()
    }
}
