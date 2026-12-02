import Foundation

/// First generation VITURE glasses: the Pro XR, Pro, Luma, Luma Pro and Luma XR. Ported from Pocket XR's
/// VitureGen1Protocol (Android 1.6.7), which a tester's Luma XR tracks with on Android. VitureImuProtocol is the later
/// protocol the Beast answers; these glasses do not answer it (a Reddit user's Pro XR on a MacBook Air M1: no head
/// tracking on the Mac, while the same glasses track on Android with this reader).
///
/// Android's reader was written from two public write-ups, both made by watching the glasses: bfvogel/viture-webxr-
/// extension's VITURE_PROTOCOL.md (a VITURE Pro, 35CA:101D) and mgschwan/viture_virtual_display's viture_connection.c
/// (MIT, a VITURE Pro XR). No code from either is used, and no VITURE SDK code or library. Untested on a Mac: the
/// project has no first generation VITURE glasses.
///
/// Two HID interfaces, both 64 byte reports: interface 1 (the MCU) takes commands, interface 0 sends the motion.
///
/// A packet:
///
///    0  header: FF FE a command, FF FD an answer, FF FC motion
///    2  CRC-16 (polynomial 0x1021) over the length field and the [length] bytes after it
///    4  length, u16 little endian: everything from offset 6 on (8 zero bytes, the command id, 2 bytes, the data)
///    6  timestamp, u32 (motion)
///   14  command id, u16 little endian
///   16  message counter, u16 little endian
///   18  data
///
/// The write-ups differ on a command's details: VITURE_PROTOCOL.md starts the CRC at 0xFFFF, stores it big endian and
/// ends the packet with 0x03 (counted in the length); viture_connection.c starts it at 0, stores it little endian and
/// has no end marker. [Variant] has both, and the reader tries one, then the other.
///
/// Command 0x15 with one data byte, 1, starts the motion stream (0 stops it). Nothing else is ever sent.
///
/// Motion (FF FC): three angles in degrees from offset 18, each a float stored big endian: roll, pitch and heading,
/// made into a head pose in x right, y up, z back, Pocket XR's head axes ([orientation]).
public enum VitureGen1Protocol {
    /// First generation VITURE glasses, as Android lists them: the Pro (0x1019, 0x101D), the Luma (0x1131) and the
    /// Luma Pro (0x1121, 0x1141). The Pro XR and Luma XR show one of these ids (the Luma XR on Android: 0x1131).
    public static let products: Set<Int> = [0x1019, 0x101D, 0x1131, 0x1121, 0x1141]

    public static func isGen1(_ product: Int?) -> Bool { product.map { products.contains($0) } ?? false }

    public static let packetBytes = 64
    public static let mcuInterface = 1
    public static let imuInterface = 0

    public static let headerCommand = 0xFFFE
    public static let headerAnswer = 0xFFFD
    public static let headerImu = 0xFFFC

    public static let cmdImu = 0x15
    public static let dataAt = 18
    public static let endMarker: UInt8 = 0x03

    /// The two ways the write-ups build a command.
    public enum Variant: Sendable, CaseIterable {
        case webxr
        case c

        public var label: String {
            switch self {
            case .webxr: return "CRC from 0xFFFF, big endian, end marker 0x03"
            case .c: return "CRC from 0, little endian, no end marker"
            }
        }

        var crcStart: Int { self == .webxr ? 0xFFFF : 0 }
        var crcBigEndian: Bool { self == .webxr }
        var hasEndMarker: Bool { self == .webxr }

        public var other: Variant { self == .webxr ? .c : .webxr }
    }

    private static let table: [Int] = (0..<256).map { i -> Int in
        var c = i << 8
        for _ in 0..<8 { c = (c & 0x8000) != 0 ? (c << 1) ^ 0x1021 : c << 1 }
        return c & 0xFFFF
    }

    /// CRC-16, polynomial 0x1021, not reflected, from [start], over [count] bytes of [p] from [from].
    public static func crc16(_ p: [UInt8], from: Int, count: Int, start: Int) -> Int {
        var crc = start
        for i in from..<(from + count) {
            crc = ((crc << 8) ^ table[((crc >> 8) ^ Int(p[i])) & 0xFF]) & 0xFFFF
        }
        return crc
    }

    /// A 64 byte command packet.
    public static func command(_ cmdId: Int, data: [UInt8], counter: Int, variant: Variant) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: packetBytes)
        p[0] = 0xFF
        p[1] = 0xFE
        let length = 12 + data.count + (variant.hasEndMarker ? 1 : 0)
        precondition(6 + length <= packetBytes, "data too long: \(data.count)")
        put16le(&p, 4, length)
        put16le(&p, 14, cmdId)
        put16le(&p, 16, counter & 0xFFFF)
        for (k, b) in data.enumerated() { p[dataAt + k] = b }
        if variant.hasEndMarker { p[dataAt + data.count] = endMarker }
        let crc = crc16(p, from: 4, count: length + 2, start: variant.crcStart)
        if variant.crcBigEndian {
            p[2] = UInt8((crc >> 8) & 0xFF)
            p[3] = UInt8(crc & 0xFF)
        } else {
            put16le(&p, 2, crc)
        }
        return p
    }

    public static func imuOn(counter: Int, variant: Variant) -> [UInt8] { command(cmdImu, data: [1], counter: counter, variant: variant) }

    public static func imuOff(counter: Int, variant: Variant) -> [UInt8] { command(cmdImu, data: [0], counter: counter, variant: variant) }

    /// The packet's first two bytes, big endian; -1 when it is shorter.
    public static func header(_ p: [UInt8]) -> Int { p.count < 2 ? -1 : Int(p[0]) << 8 | Int(p[1]) }

    /// The three angles (degrees, as sent) in a motion packet, or nil when it is not one or holds no number.
    public static func angles(_ p: [UInt8]) -> SIMD3<Double>? {
        guard p.count >= dataAt + 12, header(p) == headerImu else { return nil }
        let v = SIMD3<Double>(f32be(p, dataAt), f32be(p, dataAt + 4), f32be(p, dataAt + 8))
        return v.x.isFinite && v.y.isFinite && v.z.isFinite ? v : nil
    }

    /// The head pose for angles [a] (a0, a1, a2 in degrees), in Pocket XR's head axes.
    ///
    /// As Android 1.6.59 (pocket-xr/pocket-xr#240; a Reddit user's Pro XR on Android: "when I roll my head image tries
    /// to pivot to the same side with a higher rate"): the angles are roll (a0, about the glasses' front), pitch (a1,
    /// about their left) and heading (a2, about up), as mgschwan's viture_v4l2 names them and as VITURE's SDK orders
    /// its pose (North-West-Up). The pose is built heading first, then pitch, then roll about the head's own front:
    /// Ry(a2) * Rx(-a1) * Rz(-a0). Built roll first about a fixed axis (VITURE_PROTOCOL.md's formula, Android up to
    /// 1.6.58), it agreed only while the head faced the heading the glasses call zero; turned away, a roll leaked into a
    /// nod, and facing the other way it came out inverted at twice the rate. Each angle's sign is unchanged.
    public static func orientation(_ a: SIMD3<Double>) -> Quat {
        let rad = Double.pi / 180
        let heading = Quat.aboutY(a.z * rad)
        let pitch = Quat.aboutX(-a.y * rad)
        let roll = aboutZ(-a.x * rad)
        return (heading * pitch * roll).normalized
    }

    /// A turn of [angle] radians about the back axis (z).
    static func aboutZ(_ angle: Double) -> Quat { Quat(cos(angle / 2), 0, 0, sin(angle / 2)) }

    /// The angle, radians, between two poses.
    static func angleBetween(_ a: Quat, _ b: Quat) -> Double {
        let d = abs(a.w * b.w + a.x * b.x + a.y * b.y + a.z * b.z)
        return 2 * acos(min(1, d))
    }

    /// Builds a motion packet, for the checks and a fake source.
    public static func encodeImu(_ a0: Float, _ a1: Float, _ a2: Float) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: packetBytes)
        p[0] = 0xFF
        p[1] = 0xFC
        for (k, v) in [a0, a1, a2].enumerated() {
            let bits = v.bitPattern
            for i in 0..<4 { p[dataAt + 4 * k + i] = UInt8(truncatingIfNeeded: bits >> (8 * UInt32(3 - i))) }
        }
        return p
    }

    static func f32be(_ p: [UInt8], _ i: Int) -> Double { Double(Float(bitPattern: ImuFramer.u32be(p, i))) }

    private static func put16le(_ p: inout [UInt8], _ at: Int, _ v: Int) {
        p[at] = UInt8(v & 0xFF)
        p[at + 1] = UInt8((v >> 8) & 0xFF)
    }
}

/// First generation VITURE motion ([VitureGen1Protocol]) into ImuSamples, as Android's VitureGen1Framer. These glasses
/// send a finished head pose, not the gyro and the accelerometer HeadFusion takes, so each pose is turned back into
/// what a sensor in the head would have read: the turn since the last pose over the time between them (the gyro, rad/s,
/// head axes) and gravity's reaction in head axes (the accelerometer, m/s²). The samples are in head axes (x right,
/// y up, z back), which is `.aura` for HeadFusion, the axes Glasses.axes gives VITURE glasses other than the Beast.
public struct VitureGen1Framer: Sendable {
    private var clock: VitureClock
    private var counter: UInt32 = 0
    private var last: Quat?
    private var lastNs: UInt64 = 0
    /// Motion packets taken.
    public private(set) var imu = 0
    /// Answers and commands seen (not motion).
    public private(set) var other = 0
    /// Packets that were neither, or motion holding no number.
    public private(set) var bad = 0

    public init(nominalHz: Double = 60) {
        clock = VitureClock(nominalHz: nominalHz)
    }

    public var clockLine: String { clock.line }

    /// The sample in [packet], come at the Mac's [hostNs]; nil when it held no motion.
    public mutating func sample(_ packet: [UInt8], hostNs: UInt64) -> ImuSample? {
        let h = VitureGen1Protocol.header(packet)
        guard h == VitureGen1Protocol.headerImu else {
            if h == VitureGen1Protocol.headerAnswer || h == VitureGen1Protocol.headerCommand { other += 1 } else { bad += 1 }
            return nil
        }
        guard let a = VitureGen1Protocol.angles(packet) else {
            bad += 1
            return nil
        }
        let q = VitureGen1Protocol.orientation(a)
        let ns = clock.toNs(counter: counter, hostNs: hostNs)
        counter &+= 1
        let gyro: SIMD3<Double>
        if let prev = last, ns > lastNs {
            gyro = Self.turnRate(from: prev, to: q, dt: Double(ns - lastNs) / 1e9)
        } else {
            gyro = .zero
        }
        last = q
        lastNs = ns
        let accel = q.conjugate.rotate(SIMD3<Double>(0, AirImuProtocol.g, 0))
        imu += 1
        return ImuSample(timestampNs: ns, gyro: gyro, accel: accel)
    }

    /// The head-axes turn rate (rad/s) taking pose [from] to [to] in [dt] seconds.
    public static func turnRate(from: Quat, to: Quat, dt: Double) -> SIMD3<Double> {
        var d = from.conjugate * to
        if d.w < 0 { d = Quat(-d.w, -d.x, -d.y, -d.z) }
        let s = (d.x * d.x + d.y * d.y + d.z * d.z).squareRoot()
        if s < 1e-12 || dt <= 0 { return .zero }
        let k = 2 * atan2(s, d.w) / (s * dt)
        return SIMD3<Double>(d.x * k, d.y * k, d.z * k)
    }
}
