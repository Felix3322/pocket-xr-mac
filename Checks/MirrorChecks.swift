import Foundation

// Glasses set to mirror the Mac's screen (a tester's XREAL 1S on a MacBook, 6 Dec 2026): Pocket XR takes them out of
// mirroring while it runs (DisplayMirror).

func mirrorChecks() {
    let mac: UInt32 = 1, glasses: UInt32 = 2, monitor: UInt32 = 3, px1: UInt32 = 10, px2: UInt32 = 11

    // The glasses mirror the Mac's screen, which leads: macOS lists no glasses screen, so they are found by being the
    // one display that mirrors and is neither the Mac's nor Pocket XR's.
    let hidden = [DisplayMirror.Display(id: mac, builtIn: true), .init(id: glasses, mirrorsOf: mac),
                  .init(id: px1, ours: true), .init(id: px2, ours: true)]
    check(DisplayMirror.toUnmirror(hidden, glassesID: nil, glassesOnUsb: true) == [glasses],
          "glasses hidden in the Mac's mirror set are taken out")
    check(DisplayMirror.toUnmirror(hidden, glassesID: nil, glassesOnUsb: false).isEmpty,
          "with no glasses on USB a mirrored display is left alone")

    // Two displays mirror the Mac's screen (the glasses and a monitor): which is the glasses is not known, so none.
    let two = hidden + [.init(id: monitor, mirrorsOf: mac)]
    check(DisplayMirror.toUnmirror(two, glassesID: nil, glassesOnUsb: true).isEmpty,
          "two mirrored displays and no glasses screen: neither is guessed at")

    // The glasses lead the set and the Mac's screen mirrors them: the Mac's screen is taken out.
    let leading = [DisplayMirror.Display(id: mac, mirrorsOf: glasses, builtIn: true), .init(id: glasses),
                   .init(id: px1, ours: true)]
    check(DisplayMirror.toUnmirror(leading, glassesID: glasses, glassesOnUsb: true) == [mac],
          "the Mac's screen mirroring the glasses is taken out")

    // The glasses listed and mirroring the Mac's screen (macOS lists a mirror's leader only, but if it ever lists both).
    let listed = [DisplayMirror.Display(id: mac, builtIn: true), .init(id: glasses, mirrorsOf: mac)]
    check(DisplayMirror.toUnmirror(listed, glassesID: glasses, glassesOnUsb: true) == [glasses],
          "listed glasses that mirror are taken out")

    // A monitor mirroring the Mac's screen has nothing to do with the glasses: left alone.
    let other = [DisplayMirror.Display(id: mac, builtIn: true), .init(id: glasses), .init(id: monitor, mirrorsOf: mac)]
    check(DisplayMirror.toUnmirror(other, glassesID: glasses, glassesOnUsb: true).isEmpty,
          "a monitor mirroring the Mac's screen is not touched")

    // A floating screen in any mirror set is always taken out (0.5.13), and only once.
    let ours = [DisplayMirror.Display(id: glasses), .init(id: px1, mirrorsOf: glasses, ours: true)]
    check(DisplayMirror.toUnmirror(ours, glassesID: glasses, glassesOnUsb: true) == [px1],
          "a floating screen mirroring the glasses is taken out once")
    check(DisplayMirror.toUnmirror([.init(id: px1, mirrorsOf: mac, ours: true)], glassesID: nil, glassesOnUsb: false) == [px1],
          "a floating screen mirroring anything is taken out")

    // Nothing mirrored: nothing to do.
    check(DisplayMirror.toUnmirror([.init(id: mac, builtIn: true), .init(id: glasses)], glassesID: glasses, glassesOnUsb: true).isEmpty,
          "nothing mirrored, nothing to do")
}
