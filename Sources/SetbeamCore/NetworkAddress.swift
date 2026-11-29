import Foundation
import Darwin
import SystemConfiguration
import CoreWLAN

public struct NetworkAddress: Hashable, Identifiable, Sendable {
    public enum Trust: Equatable { case same, unresolved, changed }

    public let interface: String
    public let address: String
    public let subnet: String
    public let router: String?
    public let wirelessNetwork: String?
    public var isLoopback: Bool { interface == "lo0" || address.hasPrefix("127.") }
    public var id: String { "\(interface):\(address)" }
    public var label: String { interface == "lo0" ? "This Mac only · \(address)" : "\(Self.details(interface).0) · \(address)" }
    public var name: String { interface == "lo0" ? "This Mac only" : Self.details(interface).0 }
    public var wireless: Bool { Self.details(interface).1 }
    public init(interface: String, address: String, subnet: String? = nil, router: String? = nil, wirelessNetwork: String? = nil) {
        self.interface = interface
        self.address = address
        self.subnet = subnet ?? address + "/32"
        self.router = router
        self.wirelessNetwork = wirelessNetwork
    }

    public func trust(in other: NetworkAddress) -> Trust {
        guard interface == other.interface, subnet == other.subnet else { return .changed }
        let identities = [(router, other.router), (wirelessNetwork, other.wirelessNetwork)]
        if identities.contains(where: { expected, observed in observed != nil && expected != observed }) { return .changed }
        if identities.contains(where: { expected, observed in expected != nil && observed == nil }) { return .unresolved }
        return .same
    }

    /// Prefer the exact address when an interface has multiple IPv4 addresses.
    public func observation(in networks: [NetworkAddress]) -> NetworkAddress? {
        networks.first { $0.interface == interface && $0.address == address }
            ?? networks.first { trust(in: $0) == .same }
            ?? networks.first { $0.interface == interface }
    }
    public static func preferred(in networks: [NetworkAddress], interface: String? = nil) -> NetworkAddress? {
        if let interface, let saved = networks.first(where: { $0.interface == interface }) { return saved }
        if let store = SCDynamicStoreCreate(nil, "Setbeam" as CFString, nil, nil),
           let global = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any],
           let primary = global["PrimaryInterface"] as? String,
           let network = networks.first(where: { $0.interface == primary }) { return network }
        return networks.first
    }

    public static func available() -> [NetworkAddress] {
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0 else { return [] }
        defer { freeifaddrs(interfaces) }
        let configuration = interfaceConfiguration()
        let wifi = Dictionary(uniqueKeysWithValues: (CWWiFiClient.shared().interfaces() ?? []).compactMap { interface -> (String, String)? in
            guard let name = interface.interfaceName,
                  let network = interface.ssid().map({ "SSID:" + $0 }) ?? interface.bssid().map({ "BSSID:" + $0 }) else { return nil }
            return (name, network)
        })
        var result: [NetworkAddress] = []
        var cursor = interfaces
        while let current = cursor {
            defer { cursor = current.pointee.ifa_next }
            guard let address = current.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(current.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0, flags & IFF_LOOPBACK == 0 else { continue }
            let name = String(cString: current.pointee.ifa_name)
            guard !configuration.inactive.contains(name),
                  !["utun", "awdl", "llw", "bridge", "vmenet"].contains(where: { name.hasPrefix($0) }) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                let ip = String(cString: host)
                if !ip.hasPrefix("169.254.") {
                    let subnet = current.pointee.ifa_netmask.map { Self.subnet(address, mask: $0) }
                    result.append(NetworkAddress(interface: name, address: ip, subnet: subnet,
                                                 router: configuration.routers[name]?[ip], wirelessNetwork: wifi[name]))
                }
            }
        }
        guard result.count > 1 else { return result }
        // Classify from one SystemConfiguration snapshot for the whole sort.
        let wireless = Set((SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? []).compactMap { item -> String? in
            guard (SCNetworkInterfaceGetInterfaceType(item) as String?) == (kSCNetworkInterfaceTypeIEEE80211 as String) else { return nil }
            return SCNetworkInterfaceGetBSDName(item) as String?
        })
        return result.sorted { a, b in
            let aWireless = wireless.contains(a.interface), bWireless = wireless.contains(b.interface)
            if aWireless != bWireless { return !aWireless }
            return a.interface < b.interface
        }
    }

    /// Check whether the peer is one of this Mac's eligible viewing addresses.
    /// Remote peers can skip the Wi-Fi, router, and interface metadata lookup.
    static func ownsViewingAddress(_ address: String) -> Bool {
        var candidate = in_addr()
        guard inet_pton(AF_INET, address, &candidate) == 1 else { return false }

        var interfaces: UnsafeMutablePointer<ifaddrs>?
        // Keep the full inventory as a fallback if the fast check cannot enumerate.
        guard getifaddrs(&interfaces) == 0 else { return available().contains { $0.address == address } }
        defer { freeifaddrs(interfaces) }
        var cursor = interfaces
        while let current = cursor {
            defer { cursor = current.pointee.ifa_next }
            guard let raw = current.pointee.ifa_addr, raw.pointee.sa_family == UInt8(AF_INET) else { continue }
            let localAddress = raw.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
            if localAddress == candidate.s_addr { return available().contains { $0.address == address } }
        }
        return false
    }

    private static func interfaceConfiguration() -> (routers: [String: [String: String]], inactive: Set<String>) {
        let patterns = ["^State:/Network/Service/[^/]+/IPv4$", "^State:/Network/Interface/[^/]+/Link$"]
        guard let store = SCDynamicStoreCreate(nil, "Setbeam viewing network" as CFString, nil, nil),
              let values = SCDynamicStoreCopyMultiple(store, nil, patterns as CFArray) as? [String: [String: Any]] else { return ([:], []) }
        var routers: [String: [String: String]] = [:]
        var inactive: Set<String> = []
        for key in values.keys.sorted() {
            guard let value = values[key] else { continue }
            if key.hasSuffix("/Link") {
                if value[kSCPropNetLinkActive as String] as? Bool == false {
                    inactive.insert(String(key.split(separator: "/")[3]))
                }
                continue
            }
            guard let interface = value[kSCPropInterfaceName as String] as? String,
                  let addresses = value[kSCPropNetIPv4Addresses as String] as? [String],
                  let router = value[kSCPropNetIPv4Router as String] as? String else { continue }
            for address in addresses { routers[interface, default: [:]][address] = router }
        }
        return (routers, inactive)
    }

    private static func details(_ bsd: String) -> (String, Bool) {
        let interfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? []
        for value in interfaces where (SCNetworkInterfaceGetBSDName(value) as String?) == bsd {
            return (SCNetworkInterfaceGetLocalizedDisplayName(value) as String? ?? bsd,
                    (SCNetworkInterfaceGetInterfaceType(value) as String?) == (kSCNetworkInterfaceTypeIEEE80211 as String))
        }
        return (bsd, false)
    }

    static func subnet(for address: String) -> String {
        // Restrict to the selected interface's actual subnet, rather than guessing a /24.
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0 else { return address + "/32" }
        defer { freeifaddrs(interfaces) }
        var current = interfaces
        while let item = current {
            defer { current = item.pointee.ifa_next }
            guard let raw = item.pointee.ifa_addr, raw.pointee.sa_family == UInt8(AF_INET), let mask = item.pointee.ifa_netmask else { continue }
            let value = raw.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
            guard value == inet_addr(address) else { continue }
            return subnet(raw, mask: mask)
        }
        return address + "/32"
    }

    private static func subnet(_ address: UnsafePointer<sockaddr>, mask: UnsafePointer<sockaddr>) -> String {
        let value = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
        let bits = mask.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
        let network = value & bits
        let ip = [24, 16, 8, 0].map { String((network >> $0) & 255) }.joined(separator: ".")
        return "\(ip)/\(bits.nonzeroBitCount)"
    }

    public static func freeTCPPort() throws -> UInt16 {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw SetbeamError.unavailable("Could not reserve a local media port.") }
        defer { close(fd) }
        var address = sockaddr_in(); address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1"); address.sin_port = 0
        let bound = withUnsafePointer(to: &address) { pointer in pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        guard bound == 0 else { throw SetbeamError.unavailable("Could not reserve a local media port.") }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let read = withUnsafeMutablePointer(to: &address) { pointer in pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) } }
        guard read == 0 else { throw SetbeamError.unavailable("Could not read a local media port.") }
        return UInt16(bigEndian: address.sin_port)
    }
    public static func freeRTPPorts() throws -> UInt16 {
        for _ in 0..<30 {
            let first = socket(AF_INET, SOCK_DGRAM, 0), second = socket(AF_INET, SOCK_DGRAM, 0)
            guard first >= 0, second >= 0 else { if first >= 0 { close(first) }; if second >= 0 { close(second) }; break }
            defer { close(first); close(second) }
            func bindPort(_ fd: Int32, _ port: UInt16) -> Bool {
                var address = sockaddr_in(); address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); address.sin_family = sa_family_t(AF_INET); address.sin_addr.s_addr = inet_addr("127.0.0.1"); address.sin_port = port.bigEndian
                return withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0 } }
            }
            guard bindPort(first, 0) else { continue }
            var address = sockaddr_in(), length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let result = withUnsafeMutablePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(first, $0, &length) } }
            let port = UInt16(bigEndian: address.sin_port)
            if result == 0 && port < UInt16.max && bindPort(second, port + 1) { return port }
        }
        throw SetbeamError.unavailable("Could not reserve local video ports.")
    }
}
