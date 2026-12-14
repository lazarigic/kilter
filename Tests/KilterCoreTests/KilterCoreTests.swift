import CoreGraphics
import XCTest
@testable import KilterCore

// A typical desk setup (AX coordinates, primary display = laptop):
//   [left monitor 1920×1080] [laptop 1512×982] [right monitor 2560×1440, or a portrait 1440×2560 in one test]
private let laptop = Display(id: 1, key: "builtin", name: "Laptop",
                             frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                             visibleFrame: CGRect(x: 0, y: 33, width: 1512, height: 949))
private let leftMonitor = Display(id: 2, key: "v1-m1-s1", name: "Left",
                                  frame: CGRect(x: -1920, y: -98, width: 1920, height: 1080),
                                  visibleFrame: CGRect(x: -1920, y: -98, width: 1920, height: 1080))
private let rightMonitor = Display(id: 3, key: "v2-m2-s2", name: "Right",
                                   frame: CGRect(x: 1512, y: -458, width: 2560, height: 1440),
                                   visibleFrame: CGRect(x: 1512, y: -458, width: 2560, height: 1440))
private let portraitMonitor = Display(id: 4, key: "v3-m3-s3", name: "Portrait",
                                      frame: CGRect(x: 1512, y: -1000, width: 1440, height: 2560),
                                      visibleFrame: CGRect(x: 1512, y: -1000, width: 1440, height: 2560))
private let topMonitor = Display(id: 5, key: "v4-m4-s4", name: "Top",
                                 frame: CGRect(x: -200, y: -1440, width: 2560, height: 1440),
                                 visibleFrame: CGRect(x: -200, y: -1440, width: 2560, height: 1440))

final class GeometryTests: XCTestCase {
    func testFlipIsItsOwnInverse() {
        let cocoa = CGRect(x: 100, y: 200, width: 300, height: 400)
        let ax = Coordinates.flip(cocoa, primaryHeight: 982)
        XCTAssertEqual(ax, CGRect(x: 100, y: 382, width: 300, height: 400))
        XCTAssertEqual(Coordinates.flip(ax, primaryHeight: 982), cocoa)
    }

    func testHalvesWithGapLeaveEqualSpacing() {
        let area = CGRect(x: 0, y: 25, width: 1512, height: 957)
        let left = Layout.frame(for: UnitRect(0, 0, 0.5, 1), in: area, gap: 10)
        let right = Layout.frame(for: UnitRect(0.5, 0, 1, 1), in: area, gap: 10)
        XCTAssertEqual(left.minX, 10)
        XCTAssertEqual(left.minY, 35)
        XCTAssertEqual(right.maxX, 1502)
        XCTAssertEqual(left.maxY, 972)
        XCTAssertEqual(right.minX - left.maxX, 10, "the gap between windows equals the gap to the edge")
        XCTAssertEqual(left.width, right.width)
    }

    func testNoGapCoversWholeArea() {
        let area = laptop.visibleFrame
        XCTAssertEqual(Layout.frame(for: .full, in: area, gap: 0), area)
    }

    func testDisplayForFrameUsesLargestOverlap() {
        let displays = [laptop, rightMonitor]
        let mostlyRight = CGRect(x: 1400, y: 100, width: 800, height: 600)
        XCTAssertEqual(Layout.display(for: mostlyRight, in: displays), rightMonitor)
        let offscreen = CGRect(x: 5000, y: 0, width: 100, height: 100)
        XCTAssertEqual(Layout.display(for: offscreen, in: displays), rightMonitor)
    }

    func testSpatialOrderingAndNeighbors() {
        let displays = Layout.sortedSpatially([rightMonitor, laptop, leftMonitor])
        XCTAssertEqual(displays.map(\.id), [2, 1, 3])
        XCTAssertEqual(Layout.neighbor(of: laptop, in: displays, direction: .left), leftMonitor)
        XCTAssertEqual(Layout.neighbor(of: laptop, in: displays, direction: .right), rightMonitor)
        XCTAssertNil(Layout.neighbor(of: leftMonitor, in: displays, direction: .left))
        XCTAssertNil(Layout.neighbor(of: laptop, in: displays, direction: .up))
    }

    func testVerticalNeighbor() {
        let displays = [laptop, topMonitor]
        XCTAssertEqual(Layout.neighbor(of: laptop, in: displays, direction: .up), topMonitor)
        XCTAssertEqual(Layout.neighbor(of: topMonitor, in: displays, direction: .down), laptop)
        XCTAssertNil(Layout.neighbor(of: laptop, in: displays, direction: .left))
    }

    func testTileUnitsCoverScreenWithoutOverlap() {
        for portrait in [false, true] {
            for n in 1...12 {
                let units = Layout.tileUnits(count: n, portrait: portrait)
                XCTAssertEqual(units.count, n)
                let total = units.reduce(0) { $0 + $1.area }
                XCTAssertEqual(total, 1, accuracy: 0.0001, "n=\(n)")
                for i in units.indices {
                    for j in units.indices where j > i {
                        let a = units[i], b = units[j]
                        let overlapW = min(a.x1, b.x1) - max(a.x0, b.x0)
                        let overlapH = min(a.y1, b.y1) - max(a.y0, b.y0)
                        XCTAssertFalse(overlapW > 0.0001 && overlapH > 0.0001, "overlap for n=\(n)")
                    }
                }
            }
        }
    }

    func testThreeWindowsTileAsHalfPlusStack() {
        let units = Layout.tileUnits(count: 3, portrait: false)
        XCTAssertEqual(units[0], UnitRect(0, 0, 0.5, 1))
        XCTAssertEqual(units[1], UnitRect(0.5, 0, 1, 0.5))
        XCTAssertEqual(units[2], UnitRect(0.5, 0.5, 1, 1))
    }

    func testClampShrinksAndMovesInside() {
        let area = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let big = CGRect(x: 900, y: -50, width: 1200, height: 300)
        XCTAssertEqual(Layout.clamp(big, to: area), CGRect(x: 0, y: 0, width: 1000, height: 300))
    }
}

final class PlannerTests: XCTestCase {
    private func planner(_ displays: [Display], gap: CGFloat = 0,
                         repeat behavior: RepeatBehavior = .cycleSizes) -> ActionPlanner {
        ActionPlanner(displays: displays, gap: gap, repeatBehavior: behavior)
    }

    func testLeftHalfOnEachDisplay() {
        let p = planner([leftMonitor, laptop, rightMonitor])
        let onLaptop = CGRect(x: 300, y: 200, width: 600, height: 400)
        XCTAssertEqual(p.target(for: .leftHalf, windowFrame: onLaptop), CGRect(x: 0, y: 33, width: 756, height: 949))
        let onRight = CGRect(x: 2000, y: 0, width: 600, height: 400)
        XCTAssertEqual(p.target(for: .leftHalf, windowFrame: onRight),
                       CGRect(x: 1512, y: -458, width: 1280, height: 1440))
        let onLeft = CGRect(x: -1500, y: 0, width: 600, height: 400)
        XCTAssertEqual(p.target(for: .rightHalf, windowFrame: onLeft),
                       CGRect(x: -960, y: -98, width: 960, height: 1080))
    }

    func testRepeatedLeftHalfCyclesWidths() {
        let p = planner([laptop])
        let half = p.target(for: .leftHalf, windowFrame: CGRect(x: 100, y: 100, width: 500, height: 500))!
        let twoThirds = p.target(for: .leftHalf, windowFrame: half)!
        XCTAssertEqual(twoThirds.width, 1008)
        let third = p.target(for: .leftHalf, windowFrame: twoThirds)!
        XCTAssertEqual(third.width, 504)
        XCTAssertEqual(p.target(for: .leftHalf, windowFrame: third), half)
    }

    func testCyclingToleratesAppsThatRoundTheirSize() {
        // Terminal and similar apps round their size to whole text rows and columns.
        let p = planner([laptop])
        let terminalLikeHalf = CGRect(x: 0, y: 33, width: 749, height: 937)
        XCTAssertEqual(p.target(for: .leftHalf, windowFrame: terminalLikeHalf)?.width, 1008)
    }

    func testRepeatMovesToNeighborDisplay() {
        let p = planner([leftMonitor, laptop, rightMonitor], repeat: .moveAcrossDisplays)
        let leftHalfOnLaptop = CGRect(x: 0, y: 33, width: 756, height: 949)
        XCTAssertEqual(p.target(for: .leftHalf, windowFrame: leftHalfOnLaptop),
                       CGRect(x: -960, y: -98, width: 960, height: 1080), "right half of the left monitor")
        let rightHalfOnLaptop = CGRect(x: 756, y: 33, width: 756, height: 949)
        XCTAssertEqual(p.target(for: .rightHalf, windowFrame: rightHalfOnLaptop),
                       CGRect(x: 1512, y: -458, width: 1280, height: 1440), "left half of the right monitor")
    }

    func testRepeatWithoutNeighborFallsBackToCycling() {
        let p = planner([laptop], repeat: .moveAcrossDisplays)
        let leftHalf = CGRect(x: 0, y: 33, width: 756, height: 949)
        XCTAssertEqual(p.target(for: .leftHalf, windowFrame: leftHalf)?.width, 1008)
    }

    func testNextAndPreviousDisplayWrapAround() {
        let p = planner([rightMonitor, laptop, leftMonitor])
        let maximizedOnRight = rightMonitor.visibleFrame
        XCTAssertEqual(p.target(for: .nextDisplay, windowFrame: maximizedOnRight), leftMonitor.visibleFrame)
        XCTAssertEqual(p.target(for: .previousDisplay, windowFrame: maximizedOnRight), laptop.visibleFrame)
    }

    func testMovingKeepsLayout() {
        let p = planner([laptop, rightMonitor])
        let topRightQuarter = CGRect(x: 756, y: 33, width: 756, height: 475)
        XCTAssertEqual(p.target(for: .display2, windowFrame: topRightQuarter),
                       CGRect(x: 2792, y: -458, width: 1280, height: 720))
    }

    func testMovingFreeWindowKeepsSizeAndRelativePosition() {
        let p = planner([laptop, rightMonitor])
        let free = CGRect(x: 456, y: 200, width: 600, height: 400) // centered on the width of the laptop
        let moved = p.target(for: .nextDisplay, windowFrame: free)!
        XCTAssertEqual(moved.size, free.size)
        XCTAssertEqual(moved.midX, rightMonitor.visibleFrame.midX, accuracy: 1)
        XCTAssertTrue(rightMonitor.visibleFrame.contains(moved))
    }

    func testMovingLargeWindowToSmallerDisplayShrinksIt() {
        let p = planner([laptop, rightMonitor])
        let huge = CGRect(x: 1600, y: -400, width: 2000, height: 1300)
        let moved = p.target(for: .display1, windowFrame: huge)!
        XCTAssertTrue(laptop.visibleFrame.contains(moved))
    }

    func testDisplayShortcutsIgnoreMissingOrSameDisplay() {
        let p = planner([laptop])
        let w = CGRect(x: 100, y: 100, width: 400, height: 300)
        XCTAssertNil(p.target(for: .display2, windowFrame: w))
        XCTAssertNil(p.target(for: .display1, windowFrame: w))
        XCTAssertNil(p.target(for: .nextDisplay, windowFrame: w))
    }

    func testThirdsBecomeRowsOnPortraitMonitor() {
        let p = planner([laptop, portraitMonitor])
        let onPortrait = CGRect(x: 1600, y: 0, width: 500, height: 500)
        XCTAssertEqual(p.target(for: .firstThird, windowFrame: onPortrait),
                       CGRect(x: 1512, y: -1000, width: 1440, height: 853))
    }

    func testCenterAndMaximizeHeight() {
        let p = planner([laptop], gap: 8)
        let w = CGRect(x: 10, y: 300, width: 400, height: 300)
        let centered = p.target(for: .center, windowFrame: w)!
        XCTAssertEqual(centered.size, w.size)
        XCTAssertEqual(centered.midX, laptop.visibleFrame.midX, accuracy: 1)
        let tall = p.target(for: .maximizeHeight, windowFrame: w)!
        XCTAssertEqual(tall.minY, 41)
        XCTAssertEqual(tall.height, 933)
        XCTAssertEqual(tall.width, 400)
    }
}

final class ActionTests: XCTestCase {
    /// Titles are shown in the menu and used as localization keys, so each one must be unique.
    func testTitlesAreUniqueAndNotEmpty() {
        let titles = WindowAction.allCases.map(\.title)
        XCTAssertFalse(titles.contains(""))
        XCTAssertEqual(titles.count, Set(titles).count)
    }

    func testEveryActionBelongsToAGroupThatIsShown() {
        for group in ActionGroup.allCases {
            XCTAssertFalse(WindowAction.allCases.filter { $0.group == group }.isEmpty, "\(group) has no actions")
        }
    }
}

final class ShortcutTests: XCTestCase {
    func testDefaultShortcutsAreUnique() {
        let all = WindowAction.allCases.compactMap(\.defaultShortcut)
        XCTAssertEqual(all.count, Set(all).count)
    }

    func testAssigningTakenShortcutRemovesItFromOtherAction() {
        var map = ShortcutMap()
        let leftArrow = WindowAction.leftHalf.defaultShortcut!
        map.set(leftArrow, for: .center)
        XCTAssertEqual(map.shortcut(for: .center), leftArrow)
        XCTAssertNil(map.shortcut(for: .leftHalf))
        map.resetToDefaults()
        XCTAssertEqual(map.shortcut(for: .leftHalf), leftArrow)
    }

    func testMapSurvivesEncoding() throws {
        var map = ShortcutMap()
        map.set(nil, for: .restore)
        map.set(Shortcut(keyCode: KeyCode.a, modifiers: Shortcut.command | Shortcut.option), for: .maximize)
        let decoded = try JSONDecoder().decode(ShortcutMap.self, from: JSONEncoder().encode(map))
        XCTAssertEqual(decoded, map)
        XCTAssertNil(decoded.shortcut(for: .restore))
    }

    func testModifierSymbols() {
        let s = Shortcut(keyCode: 0, modifiers: Shortcut.command | Shortcut.control | Shortcut.shift | Shortcut.option)
        XCTAssertEqual(s.modifierSymbols, "⌃⌥⇧⌘")
    }
}

final class SavedLayoutTests: XCTestCase {
    func testMatcherPrefersTitlesThenOrder() {
        let saved = [
            SavedWindow(bundleID: "com.apple.Safari", title: "Inbox", displayKey: "a", relativeFrame: .zero),
            SavedWindow(bundleID: "com.apple.Safari", title: "Documentation", displayKey: "b", relativeFrame: .zero),
            SavedWindow(bundleID: "com.apple.Terminal", title: "zsh", displayKey: "a", relativeFrame: .zero),
        ]
        let live = [
            LiveWindowInfo(bundleID: "com.apple.Safari", title: "Documentation"),
            LiveWindowInfo(bundleID: "com.apple.Terminal", title: "zsh (80×24)"),
            LiveWindowInfo(bundleID: "com.apple.Safari", title: "New Tab"),
            LiveWindowInfo(bundleID: "com.apple.Notes", title: "Notes"),
        ]
        let pairs = LayoutMatcher.match(saved: saved, live: live)
        XCTAssertEqual(pairs.map(\.live), [0, 1, 2])
        XCTAssertEqual(pairs.map(\.saved), [1, 2, 0])
    }

    func testIdenticalMonitorsGetUniqueKeys() {
        XCTAssertEqual(DisplayConfiguration.uniqueKeys(["builtin", "v1-m1-s0", "v1-m1-s0"]),
                       ["builtin", "v1-m1-s0", "v1-m1-s0#2"])
        XCTAssertEqual(DisplayConfiguration.key(for: ["b", "a"]), DisplayConfiguration.key(for: ["a", "b"]))
    }

    func testLayoutRoundTrip() throws {
        let layout = SavedLayout(configKey: "a|b", configName: "Laptop + Dell", savedAt: Date(timeIntervalSince1970: 1000),
                                 windows: [SavedWindow(bundleID: "x", title: "y", displayKey: "a",
                                                       relativeFrame: CGRect(x: 1, y: 2, width: 3, height: 4))])
        let decoded = try JSONDecoder().decode(SavedLayout.self, from: JSONEncoder().encode(layout))
        XCTAssertEqual(decoded, layout)
    }
}
