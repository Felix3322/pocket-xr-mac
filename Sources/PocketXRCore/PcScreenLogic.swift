import Foundation

// PC screens: a Windows PC's screens in the glasses, streamed from Apollo (or Sunshine) with Moonlight. The Mac app
// runs Moonlight itself, one copy per PC screen, full screen on a floating screen, so the capture that shows every
// floating screen shows it too. This file is the part that needs no Mac: addresses, which Apollo each PC screen uses,
// the PC helper's words and Moonlight's command lines. The rest is in the app's PcScreens.swift and Moonlight.swift.

/// One Apollo (or Sunshine) found on the network: a PC runs one per PC screen, each on its own port.
public struct PcHost: Equatable, Hashable, Sendable {
    /// The name it gives (mDNS gives every instance on a PC the PC's own name, numbered "Mike(2)" by order of start).
    public var name: String
    /// IPv4 address.
    public var address: String
    /// HTTP port: 47989 for the main Apollo, another for each extra one.
    public var port: Int

    public init(name: String, address: String, port: Int) {
        self.name = name
        self.address = address
        self.port = port
    }

    /// As Moonlight is given it: the port only when it is not the usual one.
    public var moonlightAddress: String { port == PcHostAddress.defaultPort ? address : "\(address):\(port)" }
}

public enum PcHostAddress {
    public static let defaultPort = 47989
    /// Each extra Apollo's HTTP port is this much above the one before (48989, 49989 ...).
    public static let portStep = 1000

    /// The HTTP ports of a PC's first [count] Apollos: 47989, 48989, 49989 ...
    public static func ports(_ count: Int) -> [Int] { (0..<max(count, 0)).map { defaultPort + portStep * $0 } }

    /// Host and port from `192.168.1.20`, `192.168.1.20:48989` or `pc.local:48989`; nil when empty or malformed.
    /// (IPv6 is not used: the Mac and the PC on one home network have IPv4.)
    public static func parse(_ text: String) -> (host: String, port: Int)? {
        let t = text.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return nil }
        let parts = t.split(separator: ":", omittingEmptySubsequences: false)
        if parts.count == 1 { return (t, defaultPort) }
        guard parts.count == 2, !parts[0].isEmpty, let p = Int(parts[1]), (1...65535).contains(p) else { return nil }
        return (String(parts[0]), p)
    }
}

public enum PcScreenPick {
    /// The PC's name from an instance's name: "Mike(2)" and "MIKE screen 2" are both "Mike"'s.
    public static func pcName(_ serviceName: String) -> String {
        var s = serviceName.trimmingCharacters(in: .whitespaces)
        if let r = s.range(of: #"\(\d+\)$"#, options: .regularExpression) { s.removeSubrange(r) }
        if let r = s.range(of: #"\s+screen\s+\d+$"#, options: [.regularExpression, .caseInsensitive]) { s.removeSubrange(r) }
        s = s.trimmingCharacters(in: .whitespaces)
        return s.isEmpty ? serviceName : s
    }

    /// The instances found, by PC (address), each PC named by its main instance, PCs in the order first found.
    public static func byPc(_ hosts: [PcHost]) -> [(name: String, address: String, instances: [PcHost])] {
        var order = [String]()
        var groups = [String: [PcHost]]()
        for h in hosts {
            if groups[h.address] == nil { order.append(h.address) }
            if groups[h.address]?.contains(where: { $0.port == h.port }) == true { continue }
            groups[h.address, default: []].append(h)
        }
        return order.map { address in
            let list = groups[address]!.sorted { $0.port < $1.port }
            let main = list.first { $0.port == PcHostAddress.defaultPort } ?? list[0]
            return (pcName(main.name), address, list)
        }
    }

    /// The instance a new PC screen uses: the main Apollo (the usual port) first, then the extra ones by port; only
    /// one no other PC screen uses ([used], as Moonlight addresses). Nil when every one is in use. Two PC screens on
    /// one Apollo show the same picture (Mike's phone, 19 Nov 2026), so that is never done.
    public static func next(of instances: [PcHost], used: Set<String>) -> PcHost? {
        let main = instances.filter { $0.port == PcHostAddress.defaultPort }
        let extra = instances.filter { $0.port != PcHostAddress.defaultPort }.sorted { $0.port < $1.port }
        return (main + extra).first { !used.contains($0.moonlightAddress) }
    }
}

/// This Mac as the PC end of the phone's PC screens: how many screens it offers a phone (Settings, Pocket XR,
/// "Screens for your phone") and which host instances that starts and stops. Hosts are numbered from 1; host k's
/// HTTP port is 50989 + 1000 (k - 1), clear of a Sunshine's 47989, 48989, 49989.
public enum HostOffer {
    /// Three, as every version up to 0.5.10 offered.
    public static let defaultCount = 3
    public static let range = 1...ScreenLimit.most
    public static let firstPort = 50989
    /// Every host's base (HTTP) port, up to ScreenLimit.most.
    public static let basePorts = (0..<ScreenLimit.most).map { firstPort + 1000 * $0 }

    /// What to do so [wanted] hosts run, from the hosts [running] now and those of them [streaming]: [start] the
    /// missing ones up to [wanted]; [stop] the ones above it at once; a streaming one above it is never cut, it is
    /// [waiting] and stops once its stream ends (the plan is made again then).
    public static func plan(running: [Int], streaming: Set<Int>, wanted: Int) -> (start: [Int], stop: [Int], waiting: [Int]) {
        let n = min(max(wanted, range.lowerBound), range.upperBound)
        let have = Set(running)
        let start = (1...n).filter { !have.contains($0) }
        let above = running.filter { $0 > n }.sorted()
        return (start, above.filter { !streaming.contains($0) }, above.filter { streaming.contains($0) })
    }

    /// Whether host [index] takes a new stream when [offered] screens are offered (one winding down does not).
    public static func takesStreams(_ index: Int, offered: Int) -> Bool { index >= 1 && index <= offered }
}

/// Screen 1 as this Mac's own main screen (Settings, "Screen 1 is this Mac's screen"), not a virtual one.
public enum HostOwnScreen {
    /// Whether host [index] (from 1) streams the Mac's own main screen.
    public static func uses(index: Int, on: Bool) -> Bool { on && index == 1 }

    /// 0.5.15 (pocket-xr/pocket-xr#214 and a Reddit user: the MacBook's own screen showed, its external monitors never
    /// did): whether host [index] streams one of this Mac's own screens, not a new one. The Mac's setting makes host 1
    /// do so ([uses]); the phone asks for it per PC screen (Pocket XR 1.6.51, Screen "Its own", virtualDisplay=0). A
    /// launch without the flag ([asked] nil: plain Moonlight) gets a new screen, as before.
    public static func wanted(index: Int, setting: Bool, asked: String?) -> Bool {
        uses(index: index, on: setting) || asked == "0"
    }

    /// One of this Mac's own screens: not the glasses, not one Pocket XR made, not a mirror copy.
    public struct Physical: Equatable {
        public let id: UInt32
        public let builtIn: Bool
        public let main: Bool
        public let x: Double
        public let y: Double
        public init(id: UInt32, builtIn: Bool, main: Bool, x: Double, y: Double) {
            self.id = id; self.builtIn = builtIn; self.main = main; self.x = x; self.y = y
        }
    }

    /// The Mac's own screens in the order hosts take them: the built-in screen first (a MacBook's), then the main one,
    /// then the rest left to right and top to bottom as System Settings arranges them, so host 2 shows the first
    /// external monitor, host 3 the next.
    public static func ordered(_ screens: [Physical]) -> [UInt32] {
        screens.sorted { a, b in
            if a.builtIn != b.builtIn { return a.builtIn }
            if a.main != b.main { return a.main }
            if a.x != b.x { return a.x < b.x }
            if a.y != b.y { return a.y < b.y }
            return a.id < b.id
        }.map { $0.id }
    }

    /// The screen host [index] shows among [ordered]: the index-th; nil when the Mac has fewer (no stand-in: the main
    /// screen again would quietly show screen 1 twice).
    public static func pick(index: Int, ordered: [UInt32]) -> UInt32? {
        index >= 1 && index <= ordered.count ? ordered[index - 1] : nil
    }

    /// What the phone is told when host [index] is asked for one of the Mac's own screens and it has only [count].
    public static func tooFewText(index: Int, count: Int) -> String {
        "This Mac has \(count) screen\(count == 1 ? "" : "s") of its own, and this PC screen would show screen \(index). "
            + "Set its Screen to A new one."
    }

    /// Where a display of [displayW]x[displayH] lands in a stream of [streamW]x[streamH] when it is scaled to fit with
    /// its shape kept and centred (ScreenCaptureKit's way, preservesAspectRatio), as fractions of the stream (x, y,
    /// width, height, each 0...1). The Mac's own screen is 16:10 on a MacBook and the phone's window is often 16:9.
    public static func content(displayW: Double, displayH: Double, streamW: Double, streamH: Double) -> (x: Double, y: Double, w: Double, h: Double) {
        guard displayW > 0, displayH > 0, streamW > 0, streamH > 0 else { return (0, 0, 1, 1) }
        let scale = min(streamW / displayW, streamH / displayH)
        let w = displayW * scale / streamW, h = displayH * scale / streamH
        return ((1 - w) / 2, (1 - h) / 2, w, h)
    }

    /// A pointer at fraction ([fx], [fy]) of the stream as a fraction of the display, clamped to it: the bars map to
    /// the nearest edge.
    public static func toDisplay(fx: Double, fy: Double, content c: (x: Double, y: Double, w: Double, h: Double)) -> (x: Double, y: Double) {
        let x = c.w > 0 ? (fx - c.x) / c.w : fx, y = c.h > 0 ? (fy - c.y) / c.h : fy
        return (min(max(x, 0), 1), min(max(y, 0), 1))
    }
}

/// Apps opened from a phone's PC screen open on that screen: macOS puts a new app's windows on its main screen (or
/// where they were last), which a phone streaming a virtual screen cannot see (a Reddit user, 29 Nov 2026). An app
/// that starts soon after the phone's last click or key has the windows it opens in the next few seconds moved there.
public enum LaunchFollow {
    /// How long after the phone's last click or key an app's start counts as the phone's.
    public static let inputWindow = 8.0
    /// How long after the start new windows are still moved.
    public static let windowsFor = 6.0

    /// Whether an app started [sinceInput] seconds after the phone's last click or key is the phone's.
    public static func follows(sinceInput: Double?) -> Bool {
        guard let s = sinceInput else { return false }
        return s >= 0 && s <= inputWindow
    }

    /// Where a window at [window] (global points, top-left origin) goes on [screen]: kept where it is if it is already
    /// mostly there (nil), else centred on it, shrunk to fit inside it with a small margin.
    public static func place(window: (x: Double, y: Double, w: Double, h: Double), screen: (x: Double, y: Double, w: Double, h: Double)) -> (x: Double, y: Double, w: Double, h: Double)? {
        guard window.w > 0, window.h > 0, screen.w > 0, screen.h > 0 else { return nil }
        let ix = max(0, min(window.x + window.w, screen.x + screen.w) - max(window.x, screen.x))
        let iy = max(0, min(window.y + window.h, screen.y + screen.h) - max(window.y, screen.y))
        if ix * iy >= 0.5 * window.w * window.h { return nil }
        let w = min(window.w, screen.w * 0.94), h = min(window.h, screen.h * 0.94)
        return (screen.x + (screen.w - w) / 2, screen.y + (screen.h - h) / 2, w, h)
    }
}

/// The Pocket XR PC helper's protocol (port 47610; its source is pc-helper/PocketXrPcHelper.cs in the Android repo).
public enum PcHelperWire {
    public static let port: UInt16 = 47610
    public static let find = "POCKETXR-FIND 1"

    /// The helper's answer "POCKETXR-HERE 1 <tcp port> <PC name>": its TCP port and the PC's name; nil for anything else.
    public static func parseHere(_ text: String) -> (port: Int, name: String)? {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ", maxSplits: 3).map(String.init)
        guard parts.count >= 4, parts[0] == "POCKETXR-HERE", let p = Int(parts[2]), (1...65535).contains(p) else { return nil }
        return (p, parts[3])
    }

    /// One request line: a JSON object with keys in a fixed order (the helper does not mind; checks can compare).
    public static func request(_ fields: [(String, Any)]) -> String {
        var parts = [String]()
        for (k, v) in fields {
            let value: String
            // Bool before Int: a Bool can read as a number through Foundation.
            if let b = v as? Bool { value = b ? "true" : "false" } else if let n = v as? Int { value = String(n) } else { value = quoted("\(v)") }
            parts.append("\(quoted(k)):\(value)")
        }
        return "{" + parts.joined(separator: ",") + "}"
    }

    private static func quoted(_ s: String) -> String {
        var out = "\""
        for u in s.unicodeScalars {
            switch u {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if u.value < 0x20 { out += String(format: "\\u%04x", u.value) } else { out.unicodeScalars.append(u) }
            }
        }
        return out + "\""
    }
}

/// Moonlight's command line (moonlight-qt 6.x: `Moonlight pair|list|stream <host> ...`).
public enum MoonlightCommand {
    /// A pairing PIN as Moonlight wants it: four digits.
    public static func pin<G: RandomNumberGenerator>(using g: inout G) -> String {
        String(format: "%04d", Int.random(in: 0...9999, using: &g))
    }

    public static func pair(_ host: PcHost, pin: String) -> [String] { ["pair", host.moonlightAddress, "--pin", pin] }

    public static func list(_ host: PcHost) -> [String] { ["list", host.moonlightAddress, "--csv"] }

    /// A PC screen's stream: the PC's desktop at the floating screen's size, full screen without a title bar, the
    /// pointer as on a remote desktop (it moves on and off the PC screen freely, not caught in it), and the Mac's
    /// own keys (Command-Tab) left to the Mac.
    public static func stream(_ host: PcHost, app: String, width: Int, height: Int, fps: Int) -> [String] {
        ["stream", host.moonlightAddress, app,
         "--resolution", "\(width)x\(height)", "--fps", "\(fps)",
         "--display-mode", "borderless",
         "--absolute-mouse",
         "--capture-system-keys", "never",
         "--no-game-optimization"]
    }

    /// The app a PC screen streams from what `list --csv` printed: Apollo's "Virtual Display" first (Apollo adds it
    /// when its virtual display driver is ready, and a session of it gets a screen of its own on the PC, of the
    /// size asked for; "Desktop" streams the PC's own monitor, the same picture on every PC screen), then "Desktop",
    /// then the first app listed. Nil when nothing is listed.
    public static func app(fromList output: String) -> String? { app(from: appNames(fromList: output)) }

    /// The same choice from app names already read.
    public static func app(from names: [String]) -> String? {
        for wanted in ["Virtual Display", "Desktop"] {
            if let n = names.first(where: { $0.caseInsensitiveCompare(wanted) == .orderedSame }) { return n }
        }
        return names.first
    }

    /// App names from `list --csv`: the first field of each row, quotes taken off, without a header row.
    public static func appNames(fromList output: String) -> [String] {
        var names = [String]()
        for raw in output.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            // A CSV row has a comma; a message ("... has not been paired ...") might not.
            if line.isEmpty || !line.contains(",") { continue }
            var first: String
            if line.hasPrefix("\"") {
                let rest = line.dropFirst()
                guard let end = rest.firstIndex(of: "\"") else { continue }
                first = String(rest[..<end])
            } else {
                first = String(line.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
            }
            first = first.trimmingCharacters(in: .whitespaces)
            if first.isEmpty || first.caseInsensitiveCompare("Name") == .orderedSame { continue }
            names.append(first)
        }
        return names
    }
}
