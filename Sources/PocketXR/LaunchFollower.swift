import AppKit
import ApplicationServices
import PocketXRCore

/// Apps opened from a phone's PC screen open on that screen (LaunchFollow). macOS puts a new app's windows on its main
/// screen, or where the app last had them, and a phone streaming one of Pocket XR's extra screens cannot see them
/// there (a Reddit user with an Aura puck, 29 Nov 2026: "launching apps on a virtual monitor sent them to the Mac's main
/// display"). An app that starts within a few seconds of the phone's last click or key has the windows it opens in its
/// first seconds moved to the screen that phone streams. Windows are moved once each, so the user can move them back.
/// Uses Accessibility, which the phone's mouse and keys already need (HostPermissions.inputAllowed).
final class LaunchFollower: @unchecked Sendable {
    static let shared = LaunchFollower()

    private let lock = NSLock()
    private var lastDisplay: CGDirectDisplayID = 0
    private var lastAt: Date?
    private var observer: NSObjectProtocol?

    /// The phone clicked or typed on the screen it streams ([display]); any thread.
    func phoneActed(on display: CGDirectDisplayID) {
        guard display != 0 else { return }
        lock.lock(); lastDisplay = display; lastAt = Date(); lock.unlock()
    }

    /// Starts watching for apps starting. Main thread.
    func start() {
        guard observer == nil else { return }
        observer = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            self?.started(app)
        }
        plog("host: watching for apps starting, to put them on the phone's screen")
    }

    private func started(_ app: NSRunningApplication) {
        lock.lock(); let display = lastDisplay; let at = lastAt; lock.unlock()
        let since = at.map { Date().timeIntervalSince($0) }
        let name = app.localizedName ?? app.bundleIdentifier ?? "an app"
        guard display != 0 else {
            plog("host: \(name) started; no click or key from a phone yet: left where macOS puts it")
            return
        }
        guard LaunchFollow.follows(sinceInput: since) else {
            plog(String(format: "host: %@ started %.0f s after the phone's last click or key: left where macOS puts it", name, since ?? -1))
            return
        }
        // Only to the main screen when that is what the phone streams (screen 1 as this Mac's own): nothing to move.
        guard display != CGMainDisplayID() else {
            plog("host: \(name) started while the phone shows this Mac's own screen: left where it is")
            return
        }
        guard HostPermissions.inputAllowed else {
            plog("host: \(name) started, but Pocket XR is not allowed Accessibility: its windows cannot be moved")
            return
        }
        plog(String(format: "host: %@ started %.1f s after the phone's last click or key: its new windows go to the phone's screen (display %u)", name, since ?? 0, display))
        var any = false
        let element = AXUIElementCreateApplication(app.processIdentifier)
        var moved = Set<UInt>()
        let until = Date().addingTimeInterval(LaunchFollow.windowsFor)
        func look() {
            guard !app.isTerminated else { return }
            let screen = CGDisplayBounds(display)
            if screen.width > 0 {
                for w in Self.windows(of: element) {
                    let key: UInt = CFHash(w)
                    guard !moved.contains(key), let frame = Self.frame(of: w) else { continue }
                    moved.insert(key)
                    any = true
                    guard let to = LaunchFollow.place(window: (Double(frame.minX), Double(frame.minY), Double(frame.width), Double(frame.height)),
                                                      screen: (Double(screen.minX), Double(screen.minY), Double(screen.width), Double(screen.height))) else { continue }
                    Self.set(w, CGRect(x: to.x, y: to.y, width: to.w, height: to.h))
                    plog(String(format: "host: moved a window of %@ from %.0f,%.0f to %.0f,%.0f (%.0fx%.0f)", name, frame.minX, frame.minY, to.x, to.y, to.w, to.h))
                }
            }
            if Date() < until { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { look() } }
            else if !any { plog("host: \(name): no window seen through Accessibility in \(Int(LaunchFollow.windowsFor)) s") }
        }
        look()
    }

    private static func windows(of app: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }

    private static func frame(of w: AXUIElement) -> CGRect? {
        var pos: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(w, kAXPositionAttribute as CFString, &pos) == .success,
              AXUIElementCopyAttributeValue(w, kAXSizeAttribute as CFString, &size) == .success,
              let pos, let size, CFGetTypeID(pos) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        // swiftlint:disable:next force_cast
        guard AXValueGetValue(pos as! AXValue, .cgPoint, &p), AXValueGetValue(size as! AXValue, .cgSize, &s) else { return nil }
        return CGRect(origin: p, size: s)
    }

    /// Size first (it may not fit where it is going), then place, then size again (macOS may refuse a size that would
    /// cross a screen edge before the move).
    private static func set(_ w: AXUIElement, _ r: CGRect) {
        var size = r.size, origin = r.origin
        if let v = AXValueCreate(.cgSize, &size) { AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, v) }
        if let v = AXValueCreate(.cgPoint, &origin) { AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, v) }
        if let v = AXValueCreate(.cgSize, &size) { AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, v) }
    }
}
