import AppKit
import KilterCore

enum Displays {
    /// Height of the primary display (the one with the menu bar): the basis for converting Cocoa ↔ AX coordinates.
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }

    /// Every connected display, ordered left to right (these are the numbers 1, 2, 3... in the menu and shortcuts).
    static func current() -> [Display] {
        let h = primaryHeight
        let screens = NSScreen.screens.sorted {
            $0.frame.minX != $1.frame.minX ? $0.frame.minX < $1.frame.minX : $0.frame.maxY > $1.frame.maxY
        }
        let rawKeys = screens.map { rawKey(for: displayID(of: $0)) }
        let keys = DisplayConfiguration.uniqueKeys(rawKeys)
        let displays = zip(screens, keys).map { screen, key in
            Display(id: displayID(of: screen), key: key, name: screen.localizedName,
                    frame: Coordinates.flip(screen.frame, primaryHeight: h),
                    visibleFrame: Coordinates.flip(screen.visibleFrame, primaryHeight: h))
        }
        return Layout.sortedSpatially(displays)
    }

    static func screen(for display: Display) -> NSScreen? {
        NSScreen.screens.first { displayID(of: $0) == display.id }
    }

    /// The display under the mouse pointer.
    static func underMouse(in displays: [Display]) -> Display? {
        let point = Coordinates.flip(NSEvent.mouseLocation, primaryHeight: primaryHeight)
        return Layout.display(containing: point, in: displays)
    }

    static func configuration(of displays: [Display]) -> (key: String, name: String) {
        (DisplayConfiguration.key(for: displays.map(\.key)), displays.map(\.name).joined(separator: " + "))
    }

    /// Whether NSScreen already reflects the real state (it lags briefly after a monitor is connected).
    static var isInSync: Bool {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success else { return false }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return false }
        return Set(ids) == Set(NSScreen.screens.map(displayID(of:)))
    }

    static func displayID(of screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    private static func rawKey(for id: CGDirectDisplayID) -> String {
        if CGDisplayIsBuiltin(id) != 0 { return "builtin" }
        return "v\(CGDisplayVendorNumber(id))-m\(CGDisplayModelNumber(id))-s\(CGDisplaySerialNumber(id))"
    }
}
