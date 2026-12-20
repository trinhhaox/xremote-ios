import Darwin
import Foundation

/// Tells from this device's network interfaces whether Tailscale is on. iOS has no direct way to ask.
public enum TailnetInterface {
    public static var isUp: Bool {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return false }
        defer { freeifaddrs(first) }
        return sequence(first: first) { $0?.pointee.ifa_next }.contains { item in
            guard let entry = item?.pointee, let address = entry.ifa_addr, entry.ifa_flags & UInt32(IFF_UP) != 0 else { return false }
            var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard [AF_INET, AF_INET6].contains(Int32(address.pointee.sa_family)),
                  getnameinfo(address, socklen_t(address.pointee.sa_len), &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST) == 0 else { return false }
            return isTailnet(interface: String(cString: entry.ifa_name), address: String(decoding: text.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self))
        }
    }

    /// Mobile networks also hand out 100.64.0.0/10, so only a tunnel interface counts.
    static func isTailnet(interface: String, address: String) -> Bool {
        guard interface.hasPrefix("utun") else { return false }
        if address.lowercased().hasPrefix("fd7a:115c:a1e0:") { return true }
        let parts = address.split(separator: ".").compactMap { UInt8($0) }
        return parts.count == 4 && parts[0] == 100 && (64...127).contains(parts[1])
    }
}
