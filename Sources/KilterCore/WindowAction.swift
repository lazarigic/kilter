import CoreGraphics

// Titles in this file are English. The app passes them through `L(...)`, so they double as
// the keys in Resources/<language>.lproj/Localizable.strings.

public enum ActionGroup: String, CaseIterable, Sendable {
    case halves, quarters, thirds, size, displays, arrange

    public var title: String {
        switch self {
        case .halves: return "Halves"
        case .quarters: return "Quarters"
        case .thirds: return "Thirds"
        case .size: return "Size"
        case .displays: return "Displays"
        case .arrange: return "Arrange"
        }
    }
}

/// Everything Kilter can do to a window. The raw value is the action's stable name:
/// it is stored in the user's shortcut settings and used in `kilter://<name>` URLs.
public enum WindowAction: String, CaseIterable, Codable, Sendable {
    case leftHalf, rightHalf, topHalf, bottomHalf
    case topLeft, topRight, bottomLeft, bottomRight
    case firstThird, centerThird, lastThird, firstTwoThirds, lastTwoThirds
    case maximize, almostMaximize, maximizeHeight, center, restore
    case previousDisplay, nextDisplay, display1, display2, display3
    case tileScreen, tileAllScreens

    public var title: String {
        switch self {
        case .leftHalf: return "Left Half"
        case .rightHalf: return "Right Half"
        case .topHalf: return "Top Half"
        case .bottomHalf: return "Bottom Half"
        case .topLeft: return "Top Left"
        case .topRight: return "Top Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomRight: return "Bottom Right"
        case .firstThird: return "First Third"
        case .centerThird: return "Center Third"
        case .lastThird: return "Last Third"
        case .firstTwoThirds: return "First Two Thirds"
        case .lastTwoThirds: return "Last Two Thirds"
        case .maximize: return "Maximize"
        case .almostMaximize: return "Almost Maximize"
        case .maximizeHeight: return "Maximize Height"
        case .center: return "Center"
        case .restore: return "Restore Previous Size"
        case .previousDisplay: return "Move to Previous Display"
        case .nextDisplay: return "Move to Next Display"
        case .display1: return "Move to Display 1"
        case .display2: return "Move to Display 2"
        case .display3: return "Move to Display 3"
        case .tileScreen: return "Arrange Windows on This Display"
        case .tileAllScreens: return "Arrange Windows on All Displays"
        }
    }

    public var group: ActionGroup {
        switch self {
        case .leftHalf, .rightHalf, .topHalf, .bottomHalf: return .halves
        case .topLeft, .topRight, .bottomLeft, .bottomRight: return .quarters
        case .firstThird, .centerThird, .lastThird, .firstTwoThirds, .lastTwoThirds: return .thirds
        case .maximize, .almostMaximize, .maximizeHeight, .center, .restore: return .size
        case .previousDisplay, .nextDisplay, .display1, .display2, .display3: return .displays
        case .tileScreen, .tileAllScreens: return .arrange
        }
    }

    /// Display index for the "Move to Display N" actions (starts at 0).
    public var displayIndex: Int? {
        switch self {
        case .display1: return 0
        case .display2: return 1
        case .display3: return 2
        default: return nil
        }
    }

    /// The slots an action steps through when its shortcut is pressed repeatedly (the first is the base one).
    /// Empty for actions that are not a fixed slot (center, displays, arrange...).
    ///
    /// To add a new fixed layout, add a case above and return its `UnitRect` here.
    public func units(portrait: Bool) -> [UnitRect] {
        let third: CGFloat = 1.0 / 3.0
        let twoThirds: CGFloat = 2.0 / 3.0
        func columns(_ rects: [UnitRect]) -> [UnitRect] { portrait ? rects.map(\.transposed) : rects }
        switch self {
        case .leftHalf:
            return [UnitRect(0, 0, 0.5, 1), UnitRect(0, 0, twoThirds, 1), UnitRect(0, 0, third, 1)]
        case .rightHalf:
            return [UnitRect(0.5, 0, 1, 1), UnitRect(third, 0, 1, 1), UnitRect(twoThirds, 0, 1, 1)]
        case .topHalf:
            return [UnitRect(0, 0, 1, 0.5), UnitRect(0, 0, 1, twoThirds), UnitRect(0, 0, 1, third)]
        case .bottomHalf:
            return [UnitRect(0, 0.5, 1, 1), UnitRect(0, third, 1, 1), UnitRect(0, twoThirds, 1, 1)]
        case .topLeft: return [UnitRect(0, 0, 0.5, 0.5)]
        case .topRight: return [UnitRect(0.5, 0, 1, 0.5)]
        case .bottomLeft: return [UnitRect(0, 0.5, 0.5, 1)]
        case .bottomRight: return [UnitRect(0.5, 0.5, 1, 1)]
        case .firstThird: return columns([UnitRect(0, 0, third, 1)])
        case .centerThird: return columns([UnitRect(third, 0, twoThirds, 1)])
        case .lastThird: return columns([UnitRect(twoThirds, 0, 1, 1)])
        case .firstTwoThirds: return columns([UnitRect(0, 0, twoThirds, 1)])
        case .lastTwoThirds: return columns([UnitRect(third, 0, 1, 1)])
        case .maximize: return [.full]
        case .almostMaximize: return [UnitRect(0.05, 0.05, 0.95, 0.95)]
        case .maximizeHeight, .center, .restore, .previousDisplay, .nextDisplay,
             .display1, .display2, .display3, .tileScreen, .tileAllScreens:
            return []
        }
    }

    /// Every known slot. Used so that a window keeps its slot when it moves to another display.
    public static func knownLayouts(portrait: Bool) -> [UnitRect] {
        var result: [UnitRect] = []
        for action in allCases {
            for unit in action.units(portrait: portrait) where !result.contains(unit) {
                result.append(unit)
            }
        }
        return result
    }

    /// For halves: the direction of the neighbouring display the window moves to when it is already on that edge.
    var crossDisplayDirection: Direction? {
        switch self {
        case .leftHalf: return .left
        case .rightHalf: return .right
        case .topHalf: return .up
        case .bottomHalf: return .down
        default: return nil
        }
    }

    /// A window that moves left to the neighbouring display lands on its RIGHT half (and so on).
    var oppositeHalf: WindowAction? {
        switch self {
        case .leftHalf: return .rightHalf
        case .rightHalf: return .leftHalf
        case .topHalf: return .bottomHalf
        case .bottomHalf: return .topHalf
        default: return nil
        }
    }
}

// MARK: - Repeated press

public enum RepeatBehavior: String, CaseIterable, Codable, Sendable {
    /// ½ → ⅔ → ⅓ → ½ ...
    case cycleSizes
    /// A window on the left half + "left" again = the right half of the display to the left.
    case moveAcrossDisplays
    /// Always the same slot.
    case nothing

    public var title: String {
        switch self {
        case .cycleSizes: return "Cycles the width (½ → ⅔ → ⅓)"
        case .moveAcrossDisplays: return "Moves to the neighbouring display"
        case .nothing: return "Changes nothing"
        }
    }
}

// MARK: - Planning

/// Works out where a window should go for an action. A pure function: it never touches a window.
public struct ActionPlanner: Sendable {
    public var displays: [Display]
    public var gap: CGFloat
    public var repeatBehavior: RepeatBehavior

    /// - Parameter displays: the connected displays, in any order (they are sorted spatially here).
    public init(displays: [Display], gap: CGFloat, repeatBehavior: RepeatBehavior) {
        self.displays = Layout.sortedSpatially(displays)
        self.gap = gap
        self.repeatBehavior = repeatBehavior
    }

    /// The new window frame (AX coordinates), or nil when the action makes no sense here
    /// ("next display" with a single display, or actions that are not about one window).
    public func target(for action: WindowAction, windowFrame frame: CGRect) -> CGRect? {
        guard let current = Layout.display(for: frame, in: displays) else { return nil }
        let area = current.visibleFrame

        switch action {
        case .restore, .tileScreen, .tileAllScreens:
            return nil

        case .center:
            return Layout.centered(frame.size, in: area.insetBy(dx: gap, dy: gap))

        case .maximizeHeight:
            let usable = area.insetBy(dx: gap, dy: gap)
            let column = CGRect(x: frame.minX, y: usable.minY, width: frame.width, height: usable.height)
            return Layout.clamp(column, to: usable)

        case .previousDisplay, .nextDisplay:
            guard displays.count > 1, let i = displays.firstIndex(of: current) else { return nil }
            let step = action == .nextDisplay ? 1 : -1
            let destination = displays[(i + step + displays.count) % displays.count]
            return transfer(frame, from: current, to: destination)

        case .display1, .display2, .display3:
            guard let index = action.displayIndex, index < displays.count else { return nil }
            let destination = displays[index]
            guard destination != current else { return nil }
            return transfer(frame, from: current, to: destination)

        default:
            return gridTarget(for: action, frame: frame, on: current)
        }
    }

    /// Moves a window to the display with the given index (for displays 4, 5... from the menu).
    public func target(movingToDisplayAt index: Int, windowFrame frame: CGRect) -> CGRect? {
        guard index >= 0, index < displays.count,
              let current = Layout.display(for: frame, in: displays) else { return nil }
        let destination = displays[index]
        guard destination != current else { return nil }
        return transfer(frame, from: current, to: destination)
    }

    private func transfer(_ frame: CGRect, from: Display, to: Display) -> CGRect {
        Layout.transfer(frame, from: from, to: to, gap: gap,
                        layouts: WindowAction.knownLayouts(portrait: from.isPortrait))
    }

    private func gridTarget(for action: WindowAction, frame: CGRect, on current: Display) -> CGRect? {
        let units = action.units(portrait: current.isPortrait)
        guard !units.isEmpty else { return nil }
        let area = current.visibleFrame
        let rects = units.map { Layout.frame(for: $0, in: area, gap: gap) }

        guard let index = Layout.bestMatch(frame, in: rects, tolerance: Layout.tolerance(for: area)) else {
            return rects[0]
        }

        switch repeatBehavior {
        case .nothing:
            return rects[0]
        case .cycleSizes:
            return rects[(index + 1) % rects.count]
        case .moveAcrossDisplays:
            if index == 0,
               let direction = action.crossDisplayDirection,
               let opposite = action.oppositeHalf,
               let neighbor = Layout.neighbor(of: current, in: displays, direction: direction),
               let unit = opposite.units(portrait: neighbor.isPortrait).first {
                return Layout.frame(for: unit, in: neighbor.visibleFrame, gap: gap)
            }
            // No neighbour in that direction: behave like cycling the width.
            return index == 0 ? rects[(index + 1) % rects.count] : rects[0]
        }
    }
}
