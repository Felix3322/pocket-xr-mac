import AppKit
import CoreGraphics
import Foundation
import PocketXRCore

/// The windows on the desktop as macOS has them now, front first, for Depth between windows (WindowDepth): where each
/// one is and which is in front of which. Only that is read: no titles (macOS gives those only with Screen Recording,
/// and they are not asked for), and nothing from inside a window.
enum DeskWindows {
    /// One window as the window server lists it, for the report a person reads (PocketXR --window-depth).
    struct Listed {
        var window: DeskWindow
        var layer: Int
        var owner: String
    }

    /// The window levels taken as windows: ordinary ones (0), and above them floating panels, modal panels, the Dock,
    /// the menu bar, status items and menus that are open. Every other level is something laid over the screen (the
    /// pointer, a screen saver, an overlay an app draws), which is no window to be behind.
    static let levels: Set<Int> = [
        Int(CGWindowLevelForKey(.normalWindow)), Int(CGWindowLevelForKey(.floatingWindow)), Int(CGWindowLevelForKey(.modalPanelWindow)),
        Int(CGWindowLevelForKey(.dockWindow)), Int(CGWindowLevelForKey(.mainMenuWindow)), Int(CGWindowLevelForKey(.statusWindow)),
        Int(CGWindowLevelForKey(.popUpMenuWindow)),
    ]

    /// The windows that can be seen, front first, in the desktop's own points (as CGDisplayBounds has the displays),
    /// with each one's level and its app's name.
    ///
    /// Left out: windows that are not on screen, the desktop's own (its picture and icons: the desktop is the level
    /// behind every window), wholly see-through ones, levels that are not windows (see [levels]), and [leavingOut]
    /// (the glasses' window). A window above the ordinary level that covers nine tenths of a display or more is left
    /// out too: such a window is drawn across the screen with most of it see-through (the Dock's is one: seen on macOS
    /// 15.8, 7 Dec 2026, as large as the display), so it is in front of nothing that can be seen. The menu bar's items
    /// at its right end are windows of their own inside it; they are left out as well, being of the menu bar's picture
    /// and level.
    ///
    /// With Stage Manager on, the apps waiting at the side are made one thing each and one level together
    /// (WindowDepth.strip). Stage Manager's windows are told by the process they are of, not by a name.
    static func listed(leavingOut: Int = 0) -> [Listed] {
        guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetActiveDisplayList(16, &displays, &count)
        let screens = displays.prefix(Int(count)).map { CGDisplayBounds($0) }
        let ordinary = Int(CGWindowLevelForKey(.normalWindow)), menu = Int(CGWindowLevelForKey(.mainMenuWindow))
        let status = Int(CGWindowLevelForKey(.statusWindow))
        func place(_ w: [String: Any]) -> CGRect? {
            guard let bounds = w[kCGWindowBounds as String] as? [String: Any], let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  rect.width > 0, rect.height > 0 else { return nil }
            return rect
        }
        let menuBars = info.filter { $0[kCGWindowLayer as String] as? Int == menu }.compactMap(place)
        let stage = stageManager()
        var found = [Listed]()
        var ofStage = Set<Int>()
        for w in info {
            guard let number = w[kCGWindowNumber as String] as? Int, number != leavingOut,
                  let layer = w[kCGWindowLayer as String] as? Int, levels.contains(layer), let rect = place(w)
            else { continue }
            if let alpha = w[kCGWindowAlpha as String] as? Double, alpha <= 0 { continue }
            let onTop = layer > ordinary
            if onTop, screens.contains(where: { covers(rect, $0) }) { continue }
            if layer == status, menuBars.contains(where: { $0.insetBy(dx: -1, dy: -1).contains(rect) }) { continue }
            if layer == ordinary, let stage, w[kCGWindowOwnerPID as String] as? Int == stage { ofStage.insert(number) }
            found.append(Listed(
                window: DeskWindow(id: number, group: number, x: rect.minX, y: rect.minY, width: rect.width, height: rect.height, alwaysOnTop: onTop),
                layer: layer, owner: w[kCGWindowOwnerName as String] as? String ?? ""))
        }
        if ofStage.isEmpty { return found }
        return WindowDepth.strip(found.map(\.window), own: ofStage).compactMap { made -> Listed? in
            guard var one = found.first(where: { $0.window.id == made.id }) else { return nil }
            one.window = made
            if ofStage.contains(made.id) { one.owner = "Stage Manager's strip" }
            return one
        }
    }

    private static let stageLock = NSLock()
    private static var stageFound: (pid: Int?, at: Double) = (nil, -10)

    /// Stage Manager's process (WindowManager), by its bundle identifier; nil when it is not running. Looked for again
    /// no more often than every two seconds, as the windows are listed many times a second.
    private static func stageManager() -> Int? {
        stageLock.lock()
        defer { stageLock.unlock() }
        let now = ProcessInfo.processInfo.systemUptime
        if now - stageFound.at > 2 {
            let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.WindowManager").first
            stageFound = (app.map { Int($0.processIdentifier) }, now)
        }
        return stageFound.pid
    }

    static func list(leavingOut: Int = 0) -> [DeskWindow] { listed(leavingOut: leavingOut).map(\.window) }

    /// Whether [rect] is over nine tenths of [screen] or more.
    private static func covers(_ rect: CGRect, _ screen: CGRect) -> Bool {
        let both = rect.intersection(screen)
        guard !both.isNull, screen.width > 0, screen.height > 0 else { return false }
        return both.width * both.height >= 0.9 * screen.width * screen.height
    }
}

/// Keeps the list of the desktop's windows fresh on a thread of its own, about thirty times a second, while Depth
/// between windows is drawn. [now] gives the list and a number that goes up each time a window moved, opened, closed
/// or changed place in the order, so whoever reads it can tell a change by the number.
final class DeskWindowWatch: @unchecked Sendable {
    private let lock = NSLock()
    private var windows: [DeskWindow]
    private var version = 0
    private var stopped = false
    private let leavingOut: Int

    init(leavingOut: Int) {
        self.leavingOut = leavingOut
        windows = DeskWindows.list(leavingOut: leavingOut)
        let thread = Thread { [weak self] in
            while true {
                Thread.sleep(forTimeInterval: 1.0 / 30)
                guard let self else { return }
                let list = DeskWindows.list(leavingOut: self.leavingOut)
                self.lock.lock()
                let done = self.stopped
                if !done, list != self.windows {
                    self.windows = list
                    self.version += 1
                }
                self.lock.unlock()
                if done { return }
            }
        }
        thread.name = "Pocket XR desk windows"
        thread.qualityOfService = .utility
        thread.start()
    }

    var now: (windows: [DeskWindow], version: Int) {
        lock.lock()
        defer { lock.unlock() }
        return (windows, version)
    }

    /// The thread ends by itself after its next look.
    func stop() {
        lock.lock()
        stopped = true
        lock.unlock()
    }
}

/// Depth between windows while the Space is drawn: asked once a frame for each screen's windows and the level each is
/// drawn at now. The desktop's windows are watched only while it is wanted (the setting on, and two eyes' pictures to
/// show it in); each screen's are cut out again only when a window moved, opened, closed or changed place in the
/// order; and a window that changed level moves there over a moment.
final class WindowDepthLive {
    private var watch: DeskWindowWatch?
    private var cut: Int?
    private var layers = [[WindowLayer]]()
    private var levels = [WindowDepthLevels]()
    private var screens = [CGRect]()
    private var stepped = 0.0

    /// How many times the windows were found changed and cut out again since it was last turned on.
    private(set) var changes = 0

    /// The windows of each of [screens] (the displays the panels show, in the panels' order, in the desktop's own
    /// points), for [panels] panels. Nothing, and nothing looked at, while not [wanted]. [leavingOut] is the glasses'
    /// window, which is no window of the desktop's.
    func frame(wanted: Bool, screens now: [CGRect], panels: Int, leavingOut: Int = 0) -> [ScreenLayers?] {
        guard wanted else {
            if let w = watch {
                w.stop()
                watch = nil
                cut = nil
                plog("depth between windows: off, the desktop's windows are no longer looked at")
            }
            return []
        }
        if watch == nil {
            let w = DeskWindowWatch(leavingOut: leavingOut)
            watch = w
            changes = 0
            plog("depth between windows: on, \(w.now.windows.count) windows to be seen on the desktop")
        }
        guard let watch else { return [] }
        let time = ProcessInfo.processInfo.systemUptime
        // No more than a quarter of a second at once: after a pause the windows do not jump.
        let seconds = cut == nil ? 0 : min(time - stepped, 0.25)
        stepped = time
        let (windows, version) = watch.now
        if version != cut || now != screens {
            // The levels each screen's windows are drawn at are kept, so a window that changed level moves there.
            if now.count != levels.count { levels = now.map { _ in WindowDepthLevels() } }
            layers = now.map { WindowDepth.layers(windows, x: $0.minX, y: $0.minY, width: $0.width, height: $0.height) }
            if cut != nil, version != cut { changes += 1 }
            cut = version
            screens = now
        }
        var result = [ScreenLayers?](repeating: nil, count: panels)
        for i in 0..<min(panels, layers.count) {
            let at = levels[i].step(layers[i], seconds: seconds)
            result[i] = ScreenLayers(windows: layers[i], levels: at.windows, desktop: at.desktop)
        }
        return result
    }

    func stop() {
        watch?.stop()
        watch = nil
        cut = nil
    }
}
