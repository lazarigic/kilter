import CoreGraphics

// MARK: - Coordinate systems
//
// macOS has two global coordinate systems:
//  • Cocoa (NSScreen, NSWindow): origin at the BOTTOM left of the primary display, y grows UP.
//  • Accessibility / CGWindowList ("AX"): origin at the TOP left of the primary display, y grows DOWN.
// Everything in this module works in AX coordinates, because that is how windows are read and set.

public enum Coordinates {
    /// Converts a rectangle between Cocoa and AX coordinates. The transform is its own inverse.
    /// - Parameter primaryHeight: height of the primary display (the one with the menu bar, `NSScreen.screens[0]`).
    public static func flip(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    public static func flip(_ point: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryHeight - point.y)
    }
}

// MARK: - Display

public struct Display: Equatable, Sendable {
    /// CGDirectDisplayID. Valid only while the display is connected.
    public let id: UInt32
    /// Stable key for the display (vendor/model/serial). The same after reconnecting.
    public let key: String
    public let name: String
    /// The whole display, AX coordinates.
    public let frame: CGRect
    /// The display without the menu bar and the Dock, AX coordinates.
    public let visibleFrame: CGRect

    public init(id: UInt32, key: String, name: String, frame: CGRect, visibleFrame: CGRect) {
        self.id = id
        self.key = key
        self.name = name
        self.frame = frame
        self.visibleFrame = visibleFrame
    }

    /// A monitor rotated to portrait: thirds become rows instead of columns.
    public var isPortrait: Bool { visibleFrame.height > visibleFrame.width }
}

// MARK: - Unit rectangle

/// A part of a display expressed in fractions (0...1). `y` is measured from the TOP of the display.
public struct UnitRect: Equatable, Codable, Sendable {
    public var x0: CGFloat
    public var y0: CGFloat
    public var x1: CGFloat
    public var y1: CGFloat

    public init(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) {
        self.x0 = x0
        self.y0 = y0
        self.x1 = x1
        self.y1 = y1
    }

    public static let full = UnitRect(0, 0, 1, 1)

    /// Swaps the axes, so columns become rows (for portrait monitors).
    public var transposed: UnitRect { UnitRect(y0, x0, y1, x1) }

    public var area: CGFloat { (x1 - x0) * (y1 - y0) }
}

public enum Direction: Sendable {
    case left, right, up, down
}

// MARK: - Layout

public enum Layout {
    /// Turns a unit rectangle into a real frame inside `area`, with `gap` points around the display
    /// edges and between neighbouring windows (inner edges get gap/2 each).
    public static func frame(for unit: UnitRect, in area: CGRect, gap: CGFloat) -> CGRect {
        let g = max(0, gap)
        let usable = area.insetBy(dx: g, dy: g)

        func edge(_ fraction: CGFloat, start: CGFloat, length: CGFloat, leading: Bool) -> CGFloat {
            let raw = start + fraction * length
            let isOuterEdge = fraction <= 0.0001 || fraction >= 0.9999
            if isOuterEdge { return raw.rounded() }
            return (leading ? raw + g / 2 : raw - g / 2).rounded()
        }

        let minX = edge(unit.x0, start: usable.minX, length: usable.width, leading: true)
        let maxX = edge(unit.x1, start: usable.minX, length: usable.width, leading: false)
        let minY = edge(unit.y0, start: usable.minY, length: usable.height, leading: true)
        let maxY = edge(unit.y1, start: usable.minY, length: usable.height, leading: false)
        return CGRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
    }

    /// How far a window may be from a target frame and still count as "in that slot".
    /// Some apps (Terminal, for example) round their size to whole text rows and columns.
    public static func tolerance(for area: CGRect) -> CGSize {
        CGSize(width: max(12, area.width * 0.025), height: max(12, area.height * 0.025))
    }

    public static func matches(_ a: CGRect, _ b: CGRect, tolerance: CGSize) -> Bool {
        abs(a.minX - b.minX) <= tolerance.width
            && abs(a.maxX - b.maxX) <= tolerance.width
            && abs(a.minY - b.minY) <= tolerance.height
            && abs(a.maxY - b.maxY) <= tolerance.height
    }

    /// Index of the candidate that best matches `frame` (within the tolerance), or nil.
    public static func bestMatch(_ frame: CGRect, in candidates: [CGRect], tolerance: CGSize) -> Int? {
        var best: (index: Int, error: CGFloat)?
        for (i, candidate) in candidates.enumerated() where matches(frame, candidate, tolerance: tolerance) {
            let error = abs(frame.minX - candidate.minX) + abs(frame.maxX - candidate.maxX)
                + abs(frame.minY - candidate.minY) + abs(frame.maxY - candidate.maxY)
            if best == nil || error < best!.error { best = (i, error) }
        }
        return best?.index
    }

    /// The display that holds most of the window. If the window touches no display, the nearest one.
    public static func display(for frame: CGRect, in displays: [Display]) -> Display? {
        var best: (display: Display, area: CGFloat)?
        for d in displays {
            let overlap = d.frame.intersection(frame)
            let area = overlap.isNull ? 0 : overlap.width * overlap.height
            if area > 0, best == nil || area > best!.area { best = (d, area) }
        }
        if let best { return best.display }
        let center = CGPoint(x: frame.midX, y: frame.midY)
        return displays.min { distance(center, $0.frame) < distance(center, $1.frame) }
    }

    /// The display under a point (the mouse pointer, for example). If the point is outside every display, the nearest one.
    public static func display(containing point: CGPoint, in displays: [Display]) -> Display? {
        if let hit = displays.first(where: { $0.frame.contains(point) }) { return hit }
        return displays.min { distance(point, $0.frame) < distance(point, $1.frame) }
    }

    /// Displays ordered left to right (then top to bottom). This is how they are numbered 1, 2, 3...
    public static func sortedSpatially(_ displays: [Display]) -> [Display] {
        displays.sorted {
            if $0.frame.minX != $1.frame.minX { return $0.frame.minX < $1.frame.minX }
            return $0.frame.minY < $1.frame.minY
        }
    }

    /// The neighbouring display in a direction. Displays that overlap on the other axis win
    /// (for "left", the ones at the same height), then the nearest.
    public static func neighbor(of current: Display, in displays: [Display], direction: Direction) -> Display? {
        let c = current.frame
        let candidates = displays.filter { d in
            guard d != current else { return false }
            switch direction {
            case .left: return d.frame.midX < c.midX && d.frame.maxX <= c.minX + 1
            case .right: return d.frame.midX > c.midX && d.frame.minX >= c.maxX - 1
            case .up: return d.frame.midY < c.midY && d.frame.maxY <= c.minY + 1
            case .down: return d.frame.midY > c.midY && d.frame.minY >= c.maxY - 1
            }
        }
        func overlaps(_ d: Display) -> Bool {
            switch direction {
            case .left, .right: return d.frame.minY < c.maxY && d.frame.maxY > c.minY
            case .up, .down: return d.frame.minX < c.maxX && d.frame.maxX > c.minX
            }
        }
        func gapDistance(_ d: Display) -> CGFloat {
            switch direction {
            case .left: return c.minX - d.frame.maxX
            case .right: return d.frame.minX - c.maxX
            case .up: return c.minY - d.frame.maxY
            case .down: return d.frame.minY - c.maxY
            }
        }
        func crossDistance(_ d: Display) -> CGFloat {
            switch direction {
            case .left, .right: return abs(d.frame.midY - c.midY)
            case .up, .down: return abs(d.frame.midX - c.midX)
            }
        }
        let preferred = candidates.filter(overlaps)
        let pool = preferred.isEmpty ? candidates : preferred
        return pool.min { a, b in
            let da = gapDistance(a), db = gapDistance(b)
            if abs(da - db) > 1 { return da < db }
            return crossDistance(a) < crossDistance(b)
        }
    }

    /// Shrinks a rectangle to fit `area` and moves it inside.
    public static func clamp(_ rect: CGRect, to area: CGRect) -> CGRect {
        let w = min(rect.width, area.width)
        let h = min(rect.height, area.height)
        let x = min(max(rect.minX, area.minX), area.maxX - w)
        let y = min(max(rect.minY, area.minY), area.maxY - h)
        return CGRect(x: x.rounded(), y: y.rounded(), width: w.rounded(), height: h.rounded())
    }

    public static func centered(_ size: CGSize, in area: CGRect) -> CGRect {
        let w = min(size.width, area.width)
        let h = min(size.height, area.height)
        return CGRect(x: (area.midX - w / 2).rounded(), y: (area.midY - h / 2).rounded(), width: w, height: h)
    }

    /// Moves a window to another display:
    ///  • a window in a known slot (a half, a quarter...) gets the same slot on the new display;
    ///  • any other window keeps its size (shrunk if it does not fit) and its relative position.
    public static func transfer(_ frame: CGRect, from source: Display, to destination: Display,
                                gap: CGFloat, layouts: [UnitRect]) -> CGRect {
        let src = source.visibleFrame
        let dst = destination.visibleFrame
        let candidates = layouts.map { self.frame(for: $0, in: src, gap: gap) }
        if let i = bestMatch(frame, in: candidates, tolerance: tolerance(for: src)) {
            return self.frame(for: layouts[i], in: dst, gap: gap)
        }
        let w = min(frame.width, dst.width)
        let h = min(frame.height, dst.height)
        let rx = src.width > 0 ? (frame.midX - src.minX) / src.width : 0.5
        let ry = src.height > 0 ? (frame.midY - src.minY) / src.height : 0.5
        let cx = dst.minX + rx * dst.width
        let cy = dst.minY + ry * dst.height
        return clamp(CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h), to: dst)
    }

    /// The grid for N windows: ⌈√N⌉ columns, with windows spread over the columns as evenly as possible.
    /// The first (frontmost) window gets the largest cell: 3 windows = the left half plus two stacked on the right.
    /// On portrait monitors the columns become rows.
    ///
    /// This is the one function to change if you want a different "arrange all windows" layout.
    public static func tileUnits(count n: Int, portrait: Bool) -> [UnitRect] {
        guard n > 0 else { return [] }
        let columns = Int(Double(n).squareRoot().rounded(.up))
        let base = n / columns
        let extra = n % columns
        var result: [UnitRect] = []
        for c in 0..<columns {
            let rows = base + (c >= columns - extra ? 1 : 0)
            guard rows > 0 else { continue }
            for r in 0..<rows {
                result.append(UnitRect(
                    CGFloat(c) / CGFloat(columns), CGFloat(r) / CGFloat(rows),
                    CGFloat(c + 1) / CGFloat(columns), CGFloat(r + 1) / CGFloat(rows)
                ))
            }
        }
        return portrait ? result.map(\.transposed) : result
    }

    private static func distance(_ p: CGPoint, _ rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - p.x, 0, p.x - rect.maxX)
        let dy = max(rect.minY - p.y, 0, p.y - rect.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }
}
