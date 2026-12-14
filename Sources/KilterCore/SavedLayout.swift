import CoreGraphics
import Foundation

/// One remembered window. The position is stored relative to its display (by the display's stable key),
/// so a layout stays valid when macOS changes the global coordinates of the displays.
public struct SavedWindow: Codable, Equatable, Sendable {
    public var bundleID: String
    public var title: String
    public var displayKey: String
    /// Window frame relative to the top left corner of its display (AX coordinates).
    public var relativeFrame: CGRect

    public init(bundleID: String, title: String, displayKey: String, relativeFrame: CGRect) {
        self.bundleID = bundleID
        self.title = title
        self.displayKey = displayKey
        self.relativeFrame = relativeFrame
    }
}

/// The layout of every window for one display setup (for example "laptop + 2 monitors at the office").
public struct SavedLayout: Codable, Equatable, Sendable {
    public var configKey: String
    public var configName: String
    public var savedAt: Date
    public var windows: [SavedWindow]

    public init(configKey: String, configName: String, savedAt: Date, windows: [SavedWindow]) {
        self.configKey = configKey
        self.configName = configName
        self.savedAt = savedAt
        self.windows = windows
    }
}

public enum DisplayConfiguration {
    /// Key for a display setup. It does not depend on the order or the arrangement of the displays.
    public static func key(for displayKeys: [String]) -> String {
        displayKeys.sorted().joined(separator: "|")
    }

    /// Keeps display keys unique when two identical monitors are connected (no serial number):
    /// duplicates get a #2, #3... suffix in spatial order.
    public static func uniqueKeys(_ rawKeys: [String]) -> [String] {
        var seen: [String: Int] = [:]
        return rawKeys.map { key in
            let n = (seen[key] ?? 0) + 1
            seen[key] = n
            return n == 1 ? key : "\(key)#\(n)"
        }
    }
}

public struct LiveWindowInfo: Equatable, Sendable {
    public var bundleID: String
    public var title: String

    public init(bundleID: String, title: String) {
        self.bundleID = bundleID
        self.title = title
    }
}

public enum LayoutMatcher {
    /// Pairs the windows that are open now with the remembered ones:
    /// 1) same app and same title, 2) the remaining windows of the same app, in order.
    /// - Returns: pairs of (index in `live`, index in `saved`).
    public static func match(saved: [SavedWindow], live: [LiveWindowInfo]) -> [(live: Int, saved: Int)] {
        var pairs: [(live: Int, saved: Int)] = []
        var usedLive = Set<Int>()
        var usedSaved = Set<Int>()

        // 1) Exact title.
        for (si, s) in saved.enumerated() where !s.title.isEmpty {
            if let li = live.indices.first(where: { !usedLive.contains($0)
                && live[$0].bundleID == s.bundleID && live[$0].title == s.title }) {
                pairs.append((li, si))
                usedLive.insert(li)
                usedSaved.insert(si)
            }
        }

        // 2) The remaining windows of the same app, in order.
        for (si, s) in saved.enumerated() where !usedSaved.contains(si) {
            if let li = live.indices.first(where: { !usedLive.contains($0) && live[$0].bundleID == s.bundleID }) {
                pairs.append((li, si))
                usedLive.insert(li)
                usedSaved.insert(si)
            }
        }

        return pairs.sorted { $0.live < $1.live }
    }
}
