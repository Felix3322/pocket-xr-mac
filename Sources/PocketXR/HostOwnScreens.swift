import AppKit
import PocketXRCore

/// 0.5.15: this Mac's own screens, for a phone's PC screen set to Screen "Its own" (HostOwnScreen.wanted): the built-in
/// screen and every external monitor, in HostOwnScreen.ordered's order. Not the glasses, not Pocket XR's own screens
/// (vendor 0x5058, made by the host and the floating screens), not a mirror copy.
enum HostOwnScreens {
    struct Screen { let id: CGDirectDisplayID; let name: String }

    /// The Mac's own screens now. NSScreen's names tell the glasses apart, so this runs on the main thread.
    static func list() -> [Screen] {
        if !Thread.isMainThread { return DispatchQueue.main.sync { list() } }
        var found: [HostOwnScreen.Physical] = []
        var names: [UInt32: String] = [:]
        for s in NSScreen.screens {
            guard let id = s.displayID else { continue }
            if s.isGlassesScreen || s.isPocketXRScreen || CGDisplayVendorNumber(id) == HostScreens.vendor { continue }
            if CGDisplayMirrorsDisplay(id) != kCGNullDirectDisplay { continue }
            let b = CGDisplayBounds(id)
            found.append(HostOwnScreen.Physical(id: id, builtIn: CGDisplayIsBuiltin(id) != 0, main: CGDisplayIsMain(id) != 0,
                                                x: Double(b.minX), y: Double(b.minY)))
            names[id] = s.localizedName
        }
        return HostOwnScreen.ordered(found).map { Screen(id: $0, name: names[$0] ?? "display \($0)") }
    }
}
