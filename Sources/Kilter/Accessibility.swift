import AppKit
import ApplicationServices
import KilterCore

// MARK: - Permission

enum Accessibility {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system dialog and adds the app to the list in Privacy & Security → Accessibility.
    @discardableResult
    static func requestAccess() -> Bool {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openSystemSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    /// If an app does not respond, do not wait for it for more than a second.
    static func configureTimeout() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1.0)
    }
}

// MARK: - AX helpers

extension AXUIElement {
    func value(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    func string(_ attribute: String) -> String? {
        value(attribute) as? String
    }

    func bool(_ attribute: String) -> Bool? {
        guard let v = value(attribute), CFGetTypeID(v) == CFBooleanGetTypeID() else { return nil }
        return CFBooleanGetValue((v as! CFBoolean))
    }

    func element(_ attribute: String) -> AXUIElement? {
        guard let v = value(attribute), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    func elements(_ attribute: String) -> [AXUIElement] {
        guard let v = value(attribute), CFGetTypeID(v) == CFArrayGetTypeID() else { return [] }
        return (v as! [AnyObject]).compactMap { item in
            CFGetTypeID(item) == AXUIElementGetTypeID() ? (item as! AXUIElement) : nil
        }
    }

    func point(_ attribute: String) -> CGPoint? {
        guard let v = value(attribute), CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(v as! AXValue, .cgPoint, &point) ? point : nil
    }

    func size(_ attribute: String) -> CGSize? {
        guard let v = value(attribute), CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(v as! AXValue, .cgSize, &size) ? size : nil
    }

    @discardableResult
    func set(_ attribute: String, _ value: CFTypeRef) -> Bool {
        AXUIElementSetAttributeValue(self, attribute as CFString, value) == .success
    }
}

// MARK: - Window

final class AXWindow {
    let element: AXUIElement
    let pid: pid_t

    init(_ element: AXUIElement) {
        self.element = element
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        self.pid = pid
    }

    var key: WindowKey { WindowKey(element: element) }

    /// Frame in AX coordinates (origin at the top left of the primary display).
    var frame: CGRect? {
        guard let origin = element.point(kAXPositionAttribute), let size = element.size(kAXSizeAttribute) else {
            return nil
        }
        return CGRect(origin: origin, size: size)
    }

    var title: String { element.string(kAXTitleAttribute) ?? "" }
    var isStandard: Bool { element.string(kAXSubroleAttribute) == (kAXStandardWindowSubrole as String) }
    var isMinimized: Bool { element.bool(kAXMinimizedAttribute) ?? false }
    var isFullScreen: Bool { element.bool("AXFullScreen") ?? false }

    /// Size → position → size: the first resize can be limited by the current display,
    /// so the size is set again after the move to another display.
    func setFrame(_ rect: CGRect) {
        let app = AXUIElementCreateApplication(pid)
        // "Enhanced UI" (screen readers turn it on, for example) slows down and breaks resizing in some apps.
        let enhanced = app.bool("AXEnhancedUserInterface") ?? false
        if enhanced { app.set("AXEnhancedUserInterface", kCFBooleanFalse) }
        defer { if enhanced { app.set("AXEnhancedUserInterface", kCFBooleanTrue) } }

        var size = rect.size
        var origin = rect.origin
        guard let sizeValue = AXValueCreate(.cgSize, &size), let originValue = AXValueCreate(.cgPoint, &origin) else {
            return
        }
        element.set(kAXSizeAttribute, sizeValue)
        element.set(kAXPositionAttribute, originValue)
        element.set(kAXSizeAttribute, sizeValue)
    }

    /// The focused window of the app that is in front. When Kilter itself is in front (its Settings
    /// window is open), this is the focused window of the app right behind it.
    static func focused() -> AXWindow? {
        guard let pid = targetApplication() else { return nil }
        let appElement = AXUIElementCreateApplication(pid)
        if let window = appElement.element(kAXFocusedWindowAttribute) { return AXWindow(window) }
        if let window = appElement.element(kAXMainWindowAttribute) { return AXWindow(window) }
        if let window = appElement.elements(kAXWindowsAttribute).first { return AXWindow(window) }
        return nil
    }

    private static func targetApplication() -> pid_t? {
        let own = ProcessInfo.processInfo.processIdentifier
        if let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != own {
            return app.processIdentifier
        }
        // CGWindowList is ordered front to back: take the owner of the first normal window that is not ours.
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let info = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        for entry in info {
            guard (entry[kCGWindowLayer as String] as? Int) == 0,
                  let pid = entry[kCGWindowOwnerPID as String] as? pid_t, pid != own,
                  NSRunningApplication(processIdentifier: pid)?.activationPolicy == .regular else { continue }
            return pid
        }
        return nil
    }

    static func windows(of pid: pid_t) -> [AXWindow] {
        AXUIElementCreateApplication(pid).elements(kAXWindowsAttribute).map(AXWindow.init)
    }
}

/// AXUIElement as a dictionary key (CFEqual/CFHash recognise the same window when the element is read again).
struct WindowKey: Hashable {
    let element: AXUIElement

    static func == (lhs: WindowKey, rhs: WindowKey) -> Bool { CFEqual(lhs.element, rhs.element) }
    func hash(into hasher: inout Hasher) { hasher.combine(CFHash(element)) }
}

// MARK: - Window list

struct WindowSnapshot {
    let window: AXWindow
    let frame: CGRect
    let bundleID: String
    let title: String
}

enum WindowEnumerator {
    private static var ownPID: pid_t { ProcessInfo.processInfo.processIdentifier }

    /// Standard app windows (no panels, not minimized, not in full screen).
    /// - Parameter onScreenOnly: only windows visible on the current Space, frontmost first.
    ///   When false, windows of hidden apps are included too, so that hiding an app does not drop
    ///   its windows from a remembered layout.
    static func windows(onScreenOnly: Bool) -> [WindowSnapshot] {
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != ownPID && !(onScreenOnly && $0.isHidden)
        }
        var byPID: [pid_t: [WindowSnapshot]] = [:]
        for app in apps {
            let bundleID = app.bundleIdentifier ?? app.localizedName ?? "pid-\(app.processIdentifier)"
            byPID[app.processIdentifier] = AXWindow.windows(of: app.processIdentifier).compactMap { w in
                guard w.isStandard, !w.isMinimized, !w.isFullScreen, let frame = w.frame else { return nil }
                return WindowSnapshot(window: w, frame: frame, bundleID: bundleID, title: w.title)
            }
        }

        guard onScreenOnly else {
            return apps.flatMap { byPID[$0.processIdentifier] ?? [] }
        }

        // CGWindowList returns the windows of the current Space front to back. Pair them with the AX windows by frame.
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let info = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        var result: [WindowSnapshot] = []
        var used = Set<WindowKey>()
        for entry in info {
            guard (entry[kCGWindowLayer as String] as? Int) == 0,
                  let pid = entry[kCGWindowOwnerPID as String] as? pid_t,
                  let boundsDict = entry[kCGWindowBounds as String],
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as! CFDictionary),
                  let candidates = byPID[pid] else { continue }
            if let match = candidates.first(where: { !used.contains($0.window.key) && approximatelyEqual($0.frame, bounds) }) {
                used.insert(match.window.key)
                result.append(match)
            }
        }
        return result
    }

    private static func approximatelyEqual(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 2 && abs(a.minY - b.minY) < 2 && abs(a.width - b.width) < 2 && abs(a.height - b.height) < 2
    }
}
