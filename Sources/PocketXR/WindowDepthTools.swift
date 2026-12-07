import CoreGraphics
import Foundation
import ImageIO
import Metal
import PocketXRCore
import simd

/// Depth between windows (WindowDepth) checked from a terminal, with no glasses: PocketXR --window-depth [OUT.png].
///
/// First this Mac's windows as each display's would be cut, front first: each one's app, level among macOS's window
/// levels, edges and the level it would be drawn at. No title is read or printed, and nothing that is on a screen.
///
/// Then three screens of made-up windows (a menu bar, a window and one behind it, each with a bar of a colour of its
/// own) are drawn off screen as the glasses would get them in 3D, with the depth at the most, and each bar is looked
/// for in each eye's half of the picture: it should be where its level says, worked out here apart from the graphics
/// card. With OUT.png the picture is saved there. The same checks as PocketXR --render-space --window-depth on Windows.
///
/// With --screen SHOT.png (a picture of this Mac's main display, as `screencapture -x SHOT.png` makes one, taken just
/// before), that picture is drawn as one screen in 3D with the main display's windows at the levels they have now, and
/// saved beside OUT.png as OUT-screen.png: how this Mac's own desktop would be cut, Stage Manager's strip with it.
enum WindowDepthTools {
    /// A bar of one colour on a window (or the desktop), found again in the drawn picture: where its middle is on the
    /// screen (0 to 1) and its level.
    struct Mark {
        var what: String
        var u: Double
        var v: Double
        var level: Double
        var r: UInt8
        var g: UInt8
        var b: UInt8
    }

    /// The made-up desktop of a 1920 x 1080 screen, front first: a menu bar kept on top, a window, and one behind it.
    private static let madeUp = [
        DeskWindow(id: 1, group: 1, x: 0, y: 0, width: 1920, height: 30, alwaysOnTop: true),
        DeskWindow(id: 2, group: 2, x: 240, y: 150, width: 900, height: 540, alwaysOnTop: false),
        DeskWindow(id: 3, group: 3, x: 780, y: 400, width: 900, height: 540, alwaysOnTop: false),
    ]

    /// A bar on each made-up window and on the desktop, 8 wide: which window (0 the desktop), its left, top and height,
    /// and its colour.
    private static let bars: [(what: String, window: Int, x: Int, y: Int, height: Int, r: UInt8, g: UInt8, b: UInt8)] = [
        ("the menu bar", 1, 960, 4, 22, 0xFF, 0x80, 0x00),
        ("the front window", 2, 500, 250, 380, 0xFF, 0x00, 0xFF),
        ("the window behind", 3, 1500, 500, 380, 0x00, 0xFF, 0xFF),
        ("the desktop", 0, 1800, 300, 500, 0xFF, 0xFF, 0x00),
    ]

    private static func madeUpLayers() -> ScreenLayers {
        let layers = WindowDepth.layers(madeUp, x: 0, y: 0, width: 1920, height: 1080)
        return ScreenLayers(windows: layers, levels: layers.map { Double($0.level) }, desktop: Double(WindowDepth.desktopLevel(layers)))
    }

    private static func madeUpMarks() -> [Mark] {
        let layers = madeUpLayers()
        return bars.map { b in
            let level = b.window == 0 ? layers.desktop : Double(layers.windows.first { $0.id == b.window }?.level ?? 0)
            return Mark(what: b.what, u: (Double(b.x) + 4) / 1920, v: (Double(b.y) + Double(b.height) / 2) / 1080, level: level, r: b.r, g: b.g, b: b.b)
        }
    }

    /// Screen [number]'s made-up picture, 1920 x 1080, blue, green, red, alpha: a ground of the screen's own colour
    /// with a light border, then the made-up windows, each with its bar.
    private static func pattern(_ number: Int) -> [UInt8] {
        let width = 1920, height = 1080
        var p = [UInt8](repeating: 255, count: width * height * 4)
        func fill(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ r: UInt8, _ g: UInt8, _ b: UInt8) {
            for yy in max(y, 0)..<max(min(y + h, height), max(y, 0)) {
                for xx in max(x, 0)..<max(min(x + w, width), max(x, 0)) {
                    let o = (yy * width + xx) * 4
                    p[o] = b
                    p[o + 1] = g
                    p[o + 2] = r
                }
            }
        }
        let grounds: [(UInt8, UInt8, UInt8)] = [(0x20, 0x40, 0x78), (0x1C, 0x60, 0x40), (0x78, 0x34, 0x2C)]
        let ground = grounds[(number - 1) % grounds.count]
        fill(0, 0, width, height, 0xD8, 0xD8, 0xD8)
        fill(8, 8, width - 16, height - 16, ground.0, ground.1, ground.2)
        // Back to front, as a desktop is drawn.
        for w in madeUp.reversed() {
            let x = Int(w.x), y = Int(w.y), wide = Int(w.width), high = Int(w.height)
            if w.alwaysOnTop {
                fill(x, y, wide, high, 0x20, 0x24, 0x2C)
            } else {
                let front = w.id == 2
                fill(x, y, wide, high, front ? 0x50 : 0x80, front ? 0x60 : 0x70, front ? 0x80 : 0x50)
                fill(x + 2, y + 2, wide - 4, 32, front ? 0xC0 : 0xD8, front ? 0xCC : 0xC4, front ? 0xE4 : 0xA0)
                fill(x + 2, y + 34, wide - 4, high - 36, front ? 0xE4 : 0xF2, front ? 0xEA : 0xE6, front ? 0xF6 : 0xD0)
            }
            for b in bars where b.window == w.id { fill(b.x, b.y, 8, b.height, b.r, b.g, b.b) }
        }
        for b in bars where b.window == 0 { fill(b.x, b.y, 8, b.height, b.r, b.g, b.b) }
        return p
    }

    /// For each of [marks] on the screen at [p]: where its bar should be in each eye's half of [picture] (two eyes
    /// side by side, blue, green, red, alpha), worked out here from the level alone, and where the bar was drawn (the
    /// middle of the pixels of its colour on that row, each counted by how near it is to that colour, so a pixel the
    /// bar half covers counts half). Prints a line for each. How many were found in both eyes, and how many of those
    /// were more than a pixel from their place.
    private static func found(_ name: String, picture: [UInt8], width: Int, height: Int, head: Quat, placement p: PanelPlacement,
                              options: RenderOptions, marks: [Mark]) -> (seen: Int, wrong: Int) {
        let eyeWidth = width / 2
        var seen = 0, wrong = 0
        for m in marks {
            let further = WindowDepth.scale(level: m.level, amount: options.windowDepth, distance: p.distance)
            let c = PanelCurve.point(p, x: m.u - 0.5, y: 0.5 - m.v)
            var should = [0.0, 0.0], flat = [0.0, 0.0]
            var drawn: [Double?] = [nil, nil]
            var inside = true
            for eye in 0..<2 {
                let vp = SpaceMath.perspective(fovYDeg: options.fovYDeg, aspect: Double(eyeWidth) / Double(height))
                    * SpaceMath.view(head: head, eyeX: eye == 0 ? -options.ipd / 2 : options.ipd / 2)
                func at(_ times: Double) -> (x: Double, y: Double)? {
                    let clip = vp * SIMD4<Float>(Float(c.x * times), Float(c.y * times), Float(c.z * times), 1)
                    if clip.w <= 0 { return nil }
                    return ((Double(clip.x / clip.w) + 1) / 2 * Double(eyeWidth), (1 - Double(clip.y / clip.w)) / 2 * Double(height))
                }
                guard let far = at(further), let near = at(1), far.x >= 0, far.x < Double(eyeWidth), far.y >= 0, far.y < Double(height) else {
                    inside = false
                    break
                }
                should[eye] = far.x
                flat[eye] = near.x
                // The bar's pixels on that row, within 12 pixels of where it should be: any further and a pixel of another
                // window's edge that happens to be near the bar's colour is counted too.
                let row = Int(far.y.rounded(.down))
                var sum = 0.0, weight = 0.0
                var full = false
                for ix in max(Int(far.x) - 12, 0)..<min(Int(far.x) + 12, eyeWidth) {
                    let o = (row * width + eye * eyeWidth + ix) * 4
                    let off = max(abs(Int(picture[o + 2]) - Int(m.r)), abs(Int(picture[o + 1]) - Int(m.g)), abs(Int(picture[o]) - Int(m.b)))
                    if off >= 128 { continue }
                    if off < 40 { full = true }
                    sum += (Double(ix) + 0.5) * (1 - Double(off) / 128)
                    weight += 1 - Double(off) / 128
                }
                if full { drawn[eye] = sum / weight }
            }
            let line = String(format: "    %@, %@, level %.2f (%.3f times further): ", name, m.what, m.level, further)
            if !inside {
                print(line + "outside the picture")
                continue
            }
            guard let left = drawn[0], let right = drawn[1] else {
                print(line + "its bar was not found in both eyes' pictures")
                continue
            }
            seen += 1
            let apart = (right - left) - (flat[1] - flat[0]), apartShould = (should[1] - should[0]) - (flat[1] - flat[0])
            let ok = abs(left - should[0]) <= 1 && abs(right - should[1]) <= 1 && abs(apart - apartShould) <= 0.75
            if !ok { wrong += 1 }
            print(line + String(format: "left eye should be at %.1f, drawn at %.1f; right eye should be at %.1f, drawn at %.1f; ",
                                should[0], left, should[1], right)
                + String(format: "%.1f px further apart between the eyes than at the screen's own distance (should be %.1f)", apart, apartShould)
                + (ok ? "" : "  WRONG"))
        }
        return (seen, wrong)
    }

    static func run(outPath: String?, screen: String?) -> Int32 {
        // This Mac's own windows.
        let listed = DeskWindows.listed()
        let began = ProcessInfo.processInfo.systemUptime
        for _ in 0..<20 { _ = DeskWindows.list() }
        let ms = (ProcessInfo.processInfo.systemUptime - began) * 1000 / 20
        let stage = UserDefaults(suiteName: "com.apple.WindowManager")?.bool(forKey: "GloballyEnabled") ?? false
        print(String(format: "%ld windows that can be seen on the desktop, read in %.2f ms. Stage Manager is %@.", listed.count, ms, stage ? "on" : "off"))
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetActiveDisplayList(16, &ids, &count)
        for id in ids.prefix(Int(count)) {
            let b = CGDisplayBounds(id)
            let cut = WindowDepth.layers(listed.map(\.window), x: b.minX, y: b.minY, width: b.width, height: b.height)
            print("  display \(id) \(Int(b.width))x\(Int(b.height)) at \(Int(b.minX)),\(Int(b.minY)): \(cut.count) window(s) showing, the desktop at level \(WindowDepth.desktopLevel(cut))")
            for l in cut {
                guard let w = listed.first(where: { $0.window.id == l.id }) else { continue }
                print("    level \(l.level): \(w.owner), macOS level \(w.layer), \(Int(w.window.width))x\(Int(w.window.height)) at \(Int(w.window.x)),\(Int(w.window.y))\(w.window.alwaysOnTop ? ", kept on top" : "")")
            }
        }

        // Made-up windows, drawn off screen.
        guard let device = MTLCreateSystemDefaultDevice() else {
            print("No graphics card that Metal can use: nothing was drawn.")
            return 1
        }
        guard let renderer = Renderer(device: device, pixelFormat: .bgra8Unorm) else {
            print("The renderer could not be made (its shaders did not compile; see the line above).")
            return 1
        }
        let width = 3840, height = 1080
        let placements = SpaceLayout.arrange(layout: .row, aspects: [16.0 / 9, 16.0 / 9, 16.0 / 9], widthDeg: SpaceLayout.defaultWidthDeg,
                                             distance: SpaceLayout.defaultDistance, curve: 0)
        var panels = [(PanelPlacement, MTLTexture?)]()
        for (i, p) in placements.enumerated() {
            guard let t = texture(pattern(i + 1), width: 1920, height: 1080, device: device) else {
                print("No texture could be made.")
                return 1
            }
            panels.append((p, t))
        }
        var options = RenderOptions()
        options.edgeFade = .off
        options.windowDepth = 1
        renderer.layers = placements.map { _ in madeUpLayers() }
        guard let picture = drawn(renderer, device: device, width: width, height: height, panels: panels, options: options) else { return 1 }
        print("Made-up windows drawn off screen, \(width)x\(height), two eyes side by side, depth between windows at 1, on \(device.name):")
        var seen = 0, wrong = 0
        for (i, p) in placements.enumerated() {
            let r = found("screen \(i + 1)", picture: picture, width: width, height: height, head: .identity, placement: p, options: options, marks: madeUpMarks())
            seen += r.seen
            wrong += r.wrong
        }
        if let outPath { save(picture, width: width, height: height, to: outPath) }
        // Right when every bar found is in its place, and at least one was found.
        var right = wrong == 0 && seen > 0

        // A picture of this Mac's main display, drawn with its windows at the levels they have now.
        if let screen {
            guard let shot = loaded(screen), let t = texture(shot.pixels, width: shot.width, height: shot.height, device: device) else {
                print("\(screen) could not be read as a picture.")
                return 1
            }
            let b = CGDisplayBounds(CGMainDisplayID())
            let cut = WindowDepth.layers(DeskWindows.list(), x: b.minX, y: b.minY, width: b.width, height: b.height)
            let one = SpaceLayout.arrange(layout: .row, aspects: [Double(shot.width) / Double(max(shot.height, 1))], widthDeg: SpaceLayout.defaultWidthDeg,
                                          distance: SpaceLayout.defaultDistance, curve: 0)
            renderer.layers = [ScreenLayers(windows: cut, levels: cut.map { Double($0.level) }, desktop: Double(WindowDepth.desktopLevel(cut)))]
            guard let p = one.first, let own = drawn(renderer, device: device, width: width, height: height, panels: [(p, t)], options: options) else { return 1 }
            print("\(screen), \(shot.width)x\(shot.height), drawn as one screen in 3D with the main display's \(cut.count) window(s) at their levels.")
            if let outPath {
                save(own, width: width, height: height, to: (outPath as NSString).deletingPathExtension + "-screen.png")
            } else {
                right = right && !own.isEmpty
            }
        }
        return right ? 0 : 1
    }

    private static func texture(_ pixels: [UInt8], width: Int, height: Int, device: MTLDevice) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        d.usage = .shaderRead
        guard pixels.count >= width * height * 4, let t = device.makeTexture(descriptor: d) else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: pixels, bytesPerRow: width * 4)
        return t
    }

    /// One frame drawn into a picture off screen and read back: blue, green, red, alpha, top row first.
    private static func drawn(_ renderer: Renderer, device: MTLDevice, width: Int, height: Int, panels: [(PanelPlacement, MTLTexture?)],
                              options: RenderOptions) -> [UInt8]? {
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        td.usage = [.renderTarget, .shaderRead]
        td.storageMode = .managed
        guard let target = device.makeTexture(descriptor: td) else {
            print("No picture to draw into could be made.")
            return nil
        }
        var commands: MTLCommandBuffer?
        renderer.draw(into: target, head: .identity, panels: panels, options: options) { cb in
            // The picture brought back to where it can be read.
            if let blit = cb.makeBlitCommandEncoder() {
                blit.synchronize(resource: target)
                blit.endEncoding()
            }
            commands = cb
        }
        commands?.waitUntilCompleted()
        if let error = commands?.error {
            print("Drawing failed: \(error.localizedDescription)")
            return nil
        }
        var picture = [UInt8](repeating: 0, count: width * height * 4)
        target.getBytes(&picture, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        return picture
    }

    /// A picture file's pixels: blue, green, red, alpha, top row first.
    private static func loaded(_ path: String) -> (pixels: [UInt8], width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil), image.width > 0, image.height > 0 else { return nil }
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let done: Bool = pixels.withUnsafeMutableBytes { raw in
            guard let c = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: info) else { return false }
            c.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return done ? (pixels, width, height) : nil
    }

    /// Saves blue, green, red, alpha pixels (top row first) as a PNG.
    private static func save(_ picture: [UInt8], width: Int, height: Int, to path: String) {
        var bytes = picture
        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let image: CGImage? = bytes.withUnsafeMutableBytes { raw in
            CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: info)?.makeImage()
        }
        let url = URL(fileURLWithPath: path)
        guard let image, let to = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            print("\(path) could not be written.")
            return
        }
        CGImageDestinationAddImage(to, image, nil)
        print(CGImageDestinationFinalize(to) ? "\(path): the picture." : "\(path) could not be written.")
    }
}
