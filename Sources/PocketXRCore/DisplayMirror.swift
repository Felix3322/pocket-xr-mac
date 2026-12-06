import Foundation

/// Which displays to take out of mirroring so Pocket XR can draw on the glasses (0.5.22).
///
/// A tester's XREAL 1S on a MacBook (6 Dec 2026) is set to mirror the Mac's screen when plugged in, so it can be used
/// without Pocket XR. Pocket XR covers the glasses' display with its own picture, so a mirrored one breaks both ways:
/// with the Mac's screen leading the mirror set macOS does not list the glasses as a screen at all, and with the
/// glasses leading it the Mac's own screen shows Pocket XR's picture too (the Settings window can no longer be
/// found). The floating screens must never mirror anything either (0.5.13, a screen that showed itself).
///
/// The app takes these out only for as long as it runs (CGCompleteDisplayConfiguration .forAppOnly), so macOS puts
/// the mirroring back by itself when Pocket XR quits, even if it crashes.
public enum DisplayMirror {
    public struct Display: Equatable, Sendable {
        public var id: UInt32
        /// The display this one mirrors, 0 when it mirrors nothing (it may still lead a mirror set).
        public var mirrorsOf: UInt32
        public var builtIn: Bool
        /// One of Pocket XR's own floating screens.
        public var ours: Bool

        public init(id: UInt32, mirrorsOf: UInt32 = 0, builtIn: Bool = false, ours: Bool = false) {
            self.id = id
            self.mirrorsOf = mirrorsOf
            self.builtIn = builtIn
            self.ours = ours
        }
    }

    /// The displays to take out of mirroring, in [displays]' order. [glassesID] is the glasses' display when macOS
    /// lists it as a screen. [glassesOnUsb] is glasses found on USB: with no glasses screen listed, a display that
    /// mirrors another and is neither the Mac's own nor one of Pocket XR's is taken for the glasses, if it is the
    /// only one.
    public static func toUnmirror(_ displays: [Display], glassesID: UInt32?, glassesOnUsb: Bool) -> [UInt32] {
        var out = [UInt32]()
        func add(_ id: UInt32) { if !out.contains(id) { out.append(id) } }
        for d in displays where d.ours && d.mirrorsOf != 0 { add(d.id) }
        if let g = glassesID {
            for d in displays {
                if d.id == g && d.mirrorsOf != 0 { add(d.id) }
                if d.id != g && d.mirrorsOf == g { add(d.id) }
            }
        } else if glassesOnUsb {
            let hidden = displays.filter { $0.mirrorsOf != 0 && !$0.builtIn && !$0.ours }
            if hidden.count == 1 { add(hidden[0].id) }
        }
        return out
    }
}
