import Foundation

// Depth between windows: which window is at which level, how far back a level is, and the settings. The same checks
// as pocket-xr-windows' WindowDepthChecks.cs, in the same order; then Stage Manager's strip, which only a Mac has.

func windowDepthChecks() {
    // One 1920 x 1080 screen at the desktop's origin, and a second to its right.
    let w = 1920.0, h = 1080.0
    func win(_ id: Int, _ x: Double, _ y: Double, _ width: Double, _ height: Double, group: Int? = nil, top: Bool = false) -> DeskWindow {
        DeskWindow(id: id, group: group ?? id, x: x, y: y, width: width, height: height, alwaysOnTop: top)
    }
    func on(_ windows: DeskWindow...) -> [WindowLayer] { WindowDepth.layers(windows, x: 0, y: 0, width: w, height: h) }

    check(on().isEmpty, "no windows, no layers")
    check(WindowDepth.desktopLevel(on()) == 1, "the desktop alone is one level back")
    check(WindowDepth.layers([win(1, 0, 0, 100, 100)], x: 0, y: 0, width: 0, height: 0).isEmpty, "a screen with no size has no layers")

    // Two windows that overlap, front first.
    let two = on(win(1, 192, 108, 960, 540), win(2, 576, 270, 960, 540))
    check(two.count == 2 && two[0].id == 1 && two[1].id == 2, "windows kept in their order, front first")
    check(two[0].level == 0 && two[1].level == 1, "the front window at the screen, the next one level back")
    check(WindowDepth.desktopLevel(two) == 2, "the desktop one level behind the deepest window")
    check(near(two[0].x0, 0.1) && near(two[0].y0, 0.1) && near(two[0].x1, 0.6) && near(two[0].y1, 0.6), "a window's edges as parts of the screen")

    // Hidden windows are left out: behind one window, or behind two that cover it between them.
    let behind = on(win(1, 0, 0, 1000, 1000), win(2, 100, 100, 300, 300), win(3, 900, 0, 500, 500))
    check(behind.map(\.id) == [1, 3], "a window wholly behind another is left out")
    check(behind[1].level == 1, "a hidden window takes no level")
    let shared = on(win(1, 0, 0, 600, 1080), win(2, 600, 0, 600, 1080), win(3, 200, 200, 800, 400), win(4, 1000, 0, 500, 500))
    check(shared.map(\.id) == [1, 2, 4], "a window behind two that cover it between them is left out")
    let peeking = on(win(1, 0, 0, 600, 1080), win(2, 600, 0, 600, 1080), win(3, 200, 200, 1100, 400))
    check(peeking.count == 3 && peeking[2].level == 2, "a window showing a part of itself is kept")
    check(on(win(1, 0, 0, 600, 600), win(2, 0, 0, 606, 10)).count == 1, "a corner too small to see is left out")

    // A dialog goes with the window that owns it; a window kept on top is at the front and takes no level.
    let owned = on(win(1, 0, 0, 800, 600), win(2, 700, 300, 400, 300, group: 3), win(3, 500, 200, 1200, 800))
    check(owned.map(\.level) == [0, 1, 1], "a dialog shares its owner's level")
    let top = on(win(9, 0, 1032, 1920, 48, top: true), win(1, 0, 0, 800, 600), win(2, 400, 300, 800, 600))
    check(top.map(\.level) == [0, 0, 1], "a window kept on top is at the front and takes no level")
    check(WindowDepth.desktopLevel(on(win(9, 0, 1032, 1920, 48, top: true))) == 1, "the taskbar alone leaves the desktop one level back")

    // Cut to the screen: a window on another screen is not there, one across two gives each its part.
    let across = [win(1, 1500, 100, 1000, 500), win(2, 2500, 0, 800, 800), win(3, 100, 100, 500, 500)]
    let left = WindowDepth.layers(across, x: 0, y: 0, width: w, height: h), right = WindowDepth.layers(across, x: 1920, y: 0, width: w, height: h)
    check(left.map(\.id) == [1, 3] && right.map(\.id) == [1, 2], "each screen has the windows that are on it")
    check(near(left[0].x0, 1500 / w) && left[0].x1 == 1 && right[0].x0 == 0 && near(right[0].x1, 580 / w), "a window across two screens gives each its part")
    check(left[1].level == 1 && right[1].level == 1, "levels are counted on each screen by itself")

    // No more levels than maxLevels, no more layers than maxLayers.
    let cascade = (0..<9).map { win($0 + 1, 40.0 * Double($0), 40.0 * Double($0), 800, 600) }
    let deep = WindowDepth.layers(cascade, x: 0, y: 0, width: w, height: h)
    check(deep.count == 9 && deep.map(\.level) == [0, 1, 2, 3, 4, 5, 5, 5, 5], "windows past the last level share it")
    check(WindowDepth.desktopLevel(deep) == WindowDepth.maxLevels, "the desktop no deeper than the most levels")
    let tiles = (0..<16).map { win($0 + 1, 120.0 * Double($0), 0, 120, 1080) }
    check(WindowDepth.layers(tiles, x: 0, y: 0, width: w, height: h).count == WindowDepth.maxLayers, "no more layers than the renderer takes")

    // How far back a level is: equal steps of 1 / distance, so equal shifts between the eyes at any distance.
    check(WindowDepth.scale(level: 0, amount: 1, distance: 1.4) == 1 && WindowDepth.scale(level: 3, amount: 0, distance: 1.4) == 1,
          "level 0, or no depth, is the screen itself")
    let a = WindowDepth.scale(level: 1, amount: 0.5, distance: 1.4), b = WindowDepth.scale(level: 2, amount: 0.5, distance: 1.4)
    let c = WindowDepth.scale(level: 3, amount: 0.5, distance: 1.4)
    check(a > 1 && b > a && c > b, "each level further away than the one before")
    check(near(1 / 1.4 - 1 / (1.4 * a), 0.025) && near(1 / (1.4 * a) - 1 / (1.4 * b), 0.025) && near(1 / (1.4 * b) - 1 / (1.4 * c), 0.025),
          "each level the same step of 1 / distance")
    check(near(6 * WindowDepth.scale(level: 6, amount: 1, distance: 6), WindowDepth.farthest), "nothing drawn further away than the farthest")
    let between = WindowDepth.scale(level: 1.5, amount: 0.5, distance: 1.4)
    check(between > a && between < b, "a window between two levels is between their distances")
    let nearShift = WindowDepth.shiftRad(level: 1, amount: 1, distance: 1.4, ipd: 0.063)
    let farShift = WindowDepth.shiftRad(level: 1, amount: 1, distance: 3, ipd: 0.063)
    check(near(nearShift, 0.063 * 0.05, 1e-5) && near(farShift, nearShift, 1e-5), "one level shifts the eyes' pictures the same at any distance")
    check(near(nearShift * 180 / .pi, 0.18, 0.005), "a level at the full amount is 0.18 degrees between the eyes")
    check(WindowDepth.shiftRad(level: 0, amount: 1, distance: 1.4, ipd: 0.063) == 0, "the front window is not shifted")

    // A change of level is moved to, not jumped to.
    check(WindowDepth.settle(level: 2, target: 2, seconds: 0.1) == 2 && WindowDepth.settle(level: 0, target: 2, seconds: 0) == 0,
          "settled stays, and no time moves nothing")
    let moved = WindowDepth.settle(level: 0, target: 2, seconds: 0.011)
    check(moved > 0 && moved < 2 && WindowDepth.settle(level: moved, target: 2, seconds: 0.011) > moved, "a level moves toward its new place")
    check(WindowDepth.settle(level: 0, target: 2, seconds: 2) == 2, "and arrives")
    let levels = WindowDepthLevels()
    let first = levels.step(two, seconds: 0.011)
    check(first.windows == [0, 1] && first.desktop == 2, "windows seen first start at their levels")
    // The second window brought to the front.
    let swapped = on(win(2, 576, 270, 960, 540), win(1, 192, 108, 960, 540))
    let next = levels.step(swapped, seconds: 0.011).windows
    check(next[0] > 0 && next[0] < 1 && next[1] > 0 && next[1] < 1, "windows that swap places pass each other")
    check(near(next[0] + next[1], 1), "one comes forward as the other goes back")
    let last = levels.step(swapped, seconds: 3)
    check(last.windows == [0, 1] && last.desktop == 2, "and settle at their levels")
    let emptied = levels.step(on(), seconds: 0.011).desktop
    check(emptied < 2 && emptied > 1, "the desktop comes forward when the windows go")
    let again = levels.step(two, seconds: 0.011).windows
    check(again == [0, 1], "a window that went and came back starts at its level")

    // The settings: off at first, kept in a round trip, the amount held in its range, and an older file opens.
    let s = SpaceSettings()
    check(!s.windowDepth && s.windowDepthAmount == WindowDepth.defaultAmount, "depth between windows is off at first")
    var turnedOn = SpaceSettings()
    turnedOn.windowDepth = true
    turnedOn.windowDepthAmount = 0.8
    let back = try? JSONDecoder().decode(SpaceSettings.self, from: JSONEncoder().encode(turnedOn))
    check(back?.windowDepth == true && back?.windowDepthAmount == 0.8, "depth between windows kept in a round trip")
    var amountOnly = SpaceSettings()
    amountOnly.windowDepthAmount = 0.8
    check(turnedOn != SpaceSettings() && amountOnly != SpaceSettings(), "and counts in equality")
    var wild = SpaceSettings()
    wild.windowDepthAmount = 7
    let high = wild.clamped.windowDepthAmount
    wild.windowDepthAmount = -1
    check(high == 1 && wild.clamped.windowDepthAmount == 0.1, "the amount held in its range")
    let older = try? JSONDecoder().decode(SpaceSettings.self, from: Data(#"{"screens": 2}"#.utf8))
    check(older?.windowDepth == false && older?.windowDepthAmount == WindowDepth.defaultAmount, "an older file opens with it off")

    // Stage Manager's strip (macOS only). The windows as macOS 15.8 listed them on a 1024 x 768 screen with TextEdit on
    // the stage and three apps waiting at the side (7 Dec 2026): for each of those its icon, Stage Manager's window
    // over its picture, and the app's own window drawn small under that.
    let listed = [
        win(29, 79, 52, 601, 491),
        win(60, -6, 272, 64, 64), win(59, 16, 218, 79, 103), win(49, 16, 218, 79, 103),
        win(58, -6, 406, 64, 64), win(57, 15, 344, 86, 105), win(35, 15, 344, 86, 105),
        win(56, -6, 532, 64, 64), win(55, 16, 474, 31, 101), win(36, 16, 474, 31, 101),
    ]
    let made = WindowDepth.strip(listed, own: [60, 59, 58, 57, 56, 55])
    check(made.map(\.id) == [29, 60, 58, 56], "each app in the strip is one thing: its icon, its picture and what covers it")
    check(made[1].x == -6 && made[1].y == 218 && made[1].width == 101 && made[1].height == 118, "as large as all of them together")
    check(made[0].group == 29 && made.dropFirst().allSatisfy { $0.group == WindowDepth.stripGroup }, "the strip is one group, the stage's window its own")
    let staged = WindowDepth.layers(made, x: 0, y: 0, width: 1024, height: 768)
    check(staged.map(\.level) == [0, 1, 1, 1], "the whole strip one level behind the stage")
    check(WindowDepth.desktopLevel(staged) == 2, "and the desktop behind the strip")
    check(staged[1].x0 == 0 && near(staged[1].x1, 95.0 / 1024), "the part of the strip past the screen's edge is cut off")
    check(WindowDepth.layers(listed, x: 0, y: 0, width: 1024, height: 768).map(\.level) == [0, 1, 2, 3, 4, 5, 5],
          "left as listed, every icon and picture would be a level of its own")
    check(WindowDepth.strip(listed, own: []) == listed, "with Stage Manager off the windows are as listed")
    let reaching = WindowDepth.strip([win(1, 0, 100, 600, 500), win(60, -6, 272, 64, 64), win(59, 16, 218, 79, 103), win(49, 16, 218, 79, 103)], own: [60, 59])
    check(reaching.map(\.id) == [1, 60] && reaching[0].group == 1, "a window on the stage that reaches over the strip stays a window")
    let small = WindowDepth.strip([win(7, 20, 230, 40, 40), win(60, -6, 272, 64, 64), win(59, 16, 218, 79, 103)], own: [60, 59])
    check(small.map(\.id) == [7, 60], "a small window in front of the strip is not taken for a part of it")
    let twoOnStage = WindowDepth.strip([win(29, 79, 52, 601, 491), win(30, 200, 150, 601, 491), win(60, -6, 272, 64, 64), win(59, 16, 218, 79, 103)], own: [60, 59])
    check(WindowDepth.layers(twoOnStage, x: 0, y: 0, width: 1024, height: 768).map(\.level) == [0, 1, 2], "with two windows on the stage the strip is behind both")
}
