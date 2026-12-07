import Foundation

/// One window on the desktop as the system lists it: where it is, in the desktop's own points (x right, y down), the
/// window it belongs to ([group]: a dialog or a menu goes with the window that owns it; a window of its own is its
/// own group), and whether it is kept above the others (the menu bar, the Dock, a menu, a panel set to float).
public struct DeskWindow: Equatable {
    public var id: Int
    public var group: Int
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public var alwaysOnTop: Bool

    public init(id: Int, group: Int, x: Double, y: Double, width: Double, height: Double, alwaysOnTop: Bool) {
        self.id = id
        self.group = group
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.alwaysOnTop = alwaysOnTop
    }
}

/// One window's part of one screen: its edges on that screen (0 to 1, the top left 0, 0) and how many levels behind
/// the front it is drawn.
public struct WindowLayer: Equatable {
    public var id: Int
    public var x0: Double
    public var y0: Double
    public var x1: Double
    public var y1: Double
    public var level: Int

    public init(id: Int, x0: Double, y0: Double, x1: Double, y1: Double, level: Int) {
        self.id = id
        self.x0 = x0
        self.y0 = y0
        self.x1 = x1
        self.y1 = y1
        self.level = level
    }
}

/// Depth between windows. A floating screen is one flat picture of a desktop, so every window on it is at the screen's
/// own distance. With this on, in 3D, the picture is cut along the windows' edges: the front window stays at the
/// screen's distance, each window behind it is drawn one level further away, and the desktop behind them all. A level
/// further away is the same picture drawn larger and further from the head, so from the middle of the head nothing
/// moves; each eye is a little to one side of the middle, so the two eyes see the levels shifted against each other,
/// as they see real things at different distances.
///
/// Worked out from where the windows are and their order front to back; nothing is read from inside a window.
///
/// Made for Windows first (pocket-xr-windows, WindowDepth.cs); this is the same logic, name for name, and Stage
/// Manager's strip besides ([strip]), which only a Mac has.
public enum WindowDepth {
    /// The most windows one screen is cut into. Windows further back than these stay with the desktop.
    public static let maxLayers = 12

    /// The most levels behind the front. Windows further back share the last, and the desktop is one behind.
    public static let maxLevels = 6

    /// How much depth, the slider in Settings: a fraction of [fullStep] for each level.
    public static let amountRange = 0.1...1.0
    public static let defaultAmount = 0.5

    /// One level at the full amount, in dioptres (1 / metres): each level is that much less of 1 / distance. Equal
    /// steps of 1 / distance are equal shifts between the eyes whatever the screen's distance: 0.05 with eyes 63 mm
    /// apart is 0.18 degrees a level, about 5 pixels of a 1920 wide eye.
    public static let fullStep = 0.05

    /// No level is drawn further away than this, metres.
    public static let farthest = 50.0

    /// A window showing less than this of itself (square points) is taken as hidden.
    public static let hiddenBelow = 64.0

    /// How long a window takes to settle at a new level, seconds (the time to cover about two thirds of the way).
    public static let settleSeconds = 0.12

    /// The windows of one screen, front first: [windows] as the system lists them (front first, the desktop's own
    /// points), cut to the screen at [x], [y], [width] by [height]. A window wholly behind others is left out. The
    /// front window is level 0 and each window behind it one more; windows of one group share a level, and so do
    /// those kept above the others (level 0, as they are always in front).
    public static func layers(_ windows: [DeskWindow], x: Double, y: Double, width: Double, height: Double) -> [WindowLayer] {
        var layers = [WindowLayer]()
        guard width > 0, height > 0 else { return layers }
        var above = [Rect]()
        var levels = [Int: Int]()
        for w in windows {
            let x0 = max(w.x, x), y0 = max(w.y, y)
            let x1 = min(w.x + w.width, x + width), y1 = min(w.y + w.height, y + height)
            if x1 <= x0 || y1 <= y0 { continue }
            let rect = Rect(x0: x0, y0: y0, x1: x1, y1: y1)
            if showing(rect, above) < min(hiddenBelow, (x1 - x0) * (y1 - y0)) { continue }
            above.append(rect)
            var level = 0
            if !w.alwaysOnTop {
                if let known = levels[w.group] {
                    level = known
                } else {
                    level = min(levels.count, maxLevels - 1)
                    levels[w.group] = level
                }
            }
            if layers.count < maxLayers {
                layers.append(WindowLayer(id: w.id, x0: (x0 - x) / width, y0: (y0 - y) / height, x1: (x1 - x) / width, y1: (y1 - y) / height,
                                          level: level))
            }
        }
        return layers
    }

    /// The desktop's level: one behind the deepest window on the screen.
    public static func desktopLevel(_ layers: [WindowLayer]) -> Int {
        var deepest = 0
        for l in layers { deepest = max(deepest, l.level) }
        return min(deepest + 1, maxLevels)
    }

    /// How many times further from the head than the screen itself a level is drawn, for a screen [distance] metres
    /// away: 1 at level 0. [level] need not be whole (a window on its way between two levels).
    public static func scale(level: Double, amount: Double, distance: Double) -> Double {
        if level <= 0 || amount <= 0 || distance <= 0 { return 1 }
        let nearness = 1 / distance - level * amount * fullStep
        return max(1, 1 / (distance * max(nearness, 1 / farthest)))
    }

    /// How far a level is shifted between the two eyes' pictures against the screen itself, in radians, for eyes [ipd]
    /// metres apart looking straight at it: what the depth is seen by.
    public static func shiftRad(level: Double, amount: Double, distance: Double, ipd: Double) -> Double {
        if distance <= 0 { return 0 }
        let far = distance * scale(level: level, amount: amount, distance: distance)
        return 2 * (atan(ipd / 2 / distance) - atan(ipd / 2 / far))
    }

    /// [level] moved toward [target] over [seconds], settling as [settleSeconds] says.
    public static func settle(level: Double, target: Double, seconds: Double) -> Double {
        if seconds <= 0 { return level }
        let next = target + (level - target) * exp(-seconds / settleSeconds)
        return abs(next - target) < 0.005 ? target : next
    }

    /// The group of Stage Manager's strip (macOS): every app waiting at the side of the screen is of this one group,
    /// so the whole strip is at one level.
    public static let stripGroup = -1

    /// [windows] (front first) with Stage Manager's strip made whole. With Stage Manager on, macOS lists each app that
    /// waits at the side as three windows one over the other: its icon, a window of Stage Manager's that takes the
    /// clicks, and under that the app's own window drawn small (seen on macOS 15.8, 7 Dec 2026). Left as they are, the
    /// icon, the small window and the next app's would each be a level of their own. Here Stage Manager's own windows
    /// ([own], by id) that touch are made one, as large as all of them together; the window drawn small under one is
    /// left out, as it is that picture; and every one is of [stripGroup], so the strip is one level, behind the
    /// windows on the stage and in front of the desktop.
    ///
    /// macOS only: Windows has no such thing, and [windows] come back as they are when [own] is empty.
    public static func strip(_ windows: [DeskWindow], own: Set<Int>) -> [DeskWindow] {
        if own.isEmpty { return windows }
        var result = [DeskWindow]()
        // Where in [result] the strip's parts are.
        var parts = [Int]()
        for w in windows {
            if own.contains(w.id) {
                if let i = parts.first(where: { touches(result[$0], w) }) {
                    let p = result[i]
                    let x0 = min(p.x, w.x), y0 = min(p.y, w.y)
                    let x1 = max(p.x + p.width, w.x + w.width), y1 = max(p.y + p.height, w.y + w.height)
                    result[i].x = x0
                    result[i].y = y0
                    result[i].width = x1 - x0
                    result[i].height = y1 - y0
                } else {
                    var part = w
                    part.group = stripGroup
                    part.alwaysOnTop = false
                    parts.append(result.count)
                    result.append(part)
                }
                continue
            }
            // An app's window drawn small in the strip lies under Stage Manager's window for it, to a point.
            if !w.alwaysOnTop, parts.contains(where: { holds(result[$0], w) }) { continue }
            result.append(w)
        }
        return result
    }

    private static func touches(_ a: DeskWindow, _ b: DeskWindow) -> Bool {
        a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height
    }

    private static func holds(_ a: DeskWindow, _ b: DeskWindow) -> Bool {
        b.x >= a.x - 1 && b.y >= a.y - 1 && b.x + b.width <= a.x + a.width + 1 && b.y + b.height <= a.y + a.height + 1
    }

    private struct Rect {
        var x0: Double, y0: Double, x1: Double, y1: Double
    }

    /// How much of [rect] is not under any of [above], in square points.
    private static func showing(_ rect: Rect, _ above: [Rect]) -> Double {
        var parts = [rect]
        for a in above {
            var left = [Rect]()
            for p in parts {
                if a.x0 >= p.x1 || a.x1 <= p.x0 || a.y0 >= p.y1 || a.y1 <= p.y0 {
                    left.append(p)
                    continue
                }
                // What is left of p around a: the strips above and below it, then those beside it.
                if a.y0 > p.y0 { left.append(Rect(x0: p.x0, y0: p.y0, x1: p.x1, y1: a.y0)) }
                if a.y1 < p.y1 { left.append(Rect(x0: p.x0, y0: a.y1, x1: p.x1, y1: p.y1)) }
                let top = max(a.y0, p.y0), bottom = min(a.y1, p.y1)
                if a.x0 > p.x0 { left.append(Rect(x0: p.x0, y0: top, x1: a.x0, y1: bottom)) }
                if a.x1 < p.x1 { left.append(Rect(x0: a.x1, y0: top, x1: p.x1, y1: bottom)) }
            }
            parts = left
            if parts.isEmpty { return 0 }
        }
        var area = 0.0
        for p in parts { area += (p.x1 - p.x0) * (p.y1 - p.y0) }
        return area
    }
}

/// The level each window of one screen is drawn at now: a window that changes level (another was brought in front of
/// it) moves there over a moment rather than jumping. A window seen for the first time starts at its level.
public final class WindowDepthLevels {
    private var shown = [Int: Double]()
    private var desktop = -1.0

    public init() {}

    /// The levels to draw [layers] at, [seconds] after the last call, in the same order; and the desktop's.
    public func step(_ layers: [WindowLayer], seconds: Double) -> (windows: [Double], desktop: Double) {
        var now = [Double]()
        now.reserveCapacity(layers.count)
        var kept = [Int: Double]()
        for l in layers {
            let level = shown[l.id].map { WindowDepth.settle(level: $0, target: Double(l.level), seconds: seconds) } ?? Double(l.level)
            now.append(level)
            kept[l.id] = level
        }
        shown = kept
        let target = Double(WindowDepth.desktopLevel(layers))
        desktop = desktop < 0 ? target : WindowDepth.settle(level: desktop, target: target, seconds: seconds)
        return (now, desktop)
    }
}
