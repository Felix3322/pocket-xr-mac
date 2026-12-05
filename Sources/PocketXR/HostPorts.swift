import Foundation
import PocketXRCore

/// The host's UDP ports for video, control and sound. Sunshine's layout puts them at the base port + 9 to + 11, inside
/// macOS's range for temporary ports (49152 and up) for the default base 50989, where any program's outgoing traffic
/// can hold one for a moment. Found on Windows on 5 Dec 2026: the control port could not be opened and the PC screen
/// never started. The phone takes each stream's port from the SETUP answer (moonlight-common-c
/// parseServerPortFromTransport), so a taken port is swapped for a free one.
enum HostPorts {
    /// [wanted] when it is free, else a port macOS picks; logged when it differs.
    static func choose(_ stream: String, _ wanted: Int) -> Int {
        if bound(wanted) != nil { return wanted }
        guard let got = bound(0) else { return wanted }
        plog("host: UDP port \(wanted) for \(stream) is taken; using \(got)")
        return got
    }

    /// Binds a UDP socket on [port] (0: any) on all IPv4 addresses and closes it again: the port it got, or nil.
    private static func bound(_ port: Int) -> Int? {
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }
        var a = sockaddr_in()
        a.sin_family = sa_family_t(AF_INET)
        a.sin_port = UInt16(port).bigEndian
        a.sin_addr.s_addr = in_addr_t(0)
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let r = withUnsafePointer(to: &a) { p in p.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, size) } }
        guard r == 0 else { return nil }
        var out = sockaddr_in()
        let g = withUnsafeMutablePointer(to: &out) { p in p.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &size) } }
        guard g == 0 else { return nil }
        return Int(UInt16(bigEndian: out.sin_port))
    }
}
