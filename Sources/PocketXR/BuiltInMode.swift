import CoreGraphics
import Foundation

/// The Mac's own built-in screen's mode while nothing mirrors it, kept so it can be put back after the glasses are
/// taken out of mirroring. 0.5.24 (Mike's MacBook Air, 11 Dec 2026): plugged in, macOS mirrors the glasses with the
/// Mac's screen at a mode of the glasses' size; taken out of the mirror set, the screen came back at 1280x800 points
/// rather than the 1440x900 it had before.
enum BuiltInMode {
    private static let key = "builtInMode"

    private static var builtIn: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var n: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &n)
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    /// Notes the built-in screen's mode when it is on its own: no glasses or other display mirroring it or mirrored.
    static func remember() {
        guard let id = builtIn, CGDisplayIsInMirrorSet(id) == 0, let m = CGDisplayCopyDisplayMode(id),
              m.width >= 16, m.height >= 16 else { return }
        let value = [m.width, m.height, m.pixelWidth, m.pixelHeight]
        if UserDefaults.standard.array(forKey: key) as? [Int] != value {
            UserDefaults.standard.set(value, forKey: key)
        }
    }

    /// The remembered mode to put back, with the screen it is for, when the built-in screen is in another mode now
    /// and the remembered one is offered. Nil otherwise.
    static func restoring() -> (id: CGDirectDisplayID, mode: CGDisplayMode)? {
        guard let id = builtIn, let want = UserDefaults.standard.array(forKey: key) as? [Int], want.count == 4,
              let now = CGDisplayCopyDisplayMode(id) else { return nil }
        if [now.width, now.height, now.pixelWidth, now.pixelHeight] == want { return nil }
        let modes = (CGDisplayCopyAllDisplayModes(id, nil) as? [CGDisplayMode]) ?? []
        let match = modes.filter { [$0.width, $0.height, $0.pixelWidth, $0.pixelHeight] == want && $0.isUsableForDesktopGUI() }
        guard let m = match.max(by: { $0.refreshRate < $1.refreshRate }) else { return nil }
        return (id, m)
    }
}
