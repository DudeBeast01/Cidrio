import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(Darwin)
import Darwin
#endif

public struct LocalInterface: Hashable, Sendable {
    public var name: String
    public var address: String
    public var netmask: String

    public init(name: String, address: String, netmask: String) {
        self.name = name
        self.address = address
        self.netmask = netmask
    }
}

public struct DiscoveredCider: Hashable, Identifiable, Sendable {
    public var host: String
    public var port: Int
    public var needsToken: Bool

    public var id: String { "\(host):\(port)" }

    public init(host: String, port: Int, needsToken: Bool) {
        self.host = host
        self.port = port
        self.needsToken = needsToken
    }
}

/// Finds Cider on the local network by asking every address on the phone's own
/// subnet whether Cider's API answers on its usual ports. (Cider doesn't
/// advertise itself over Bonjour, so there's nothing to browse for.)
public enum LANScanner {
    /// 10767 is Cider's API. 10768 is where bridge helpers re-publish it when
    /// Cider only listens on the computer's loopback address.
    public static let defaultPorts = [10767, 10768]

    // MARK: - Pure helpers

    public static func ipv4(_ text: String) -> UInt32? {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var value: UInt32 = 0
        for part in parts {
            guard let octet = UInt32(part), octet <= 255 else { return nil }
            value = (value << 8) | octet
        }
        return value
    }

    public static func ipv4String(_ value: UInt32) -> String {
        "\(value >> 24).\((value >> 16) & 255).\((value >> 8) & 255).\(value & 255)"
    }

    /// Every host address on the interface's subnet except its own. Subnets
    /// larger than a /24 are narrowed to the /24 the address sits in.
    public static func candidateHosts(address: String, netmask: String) -> [String] {
        guard let ip = ipv4(address), let mask = ipv4(netmask) else { return [] }
        var network = ip & mask
        var broadcast = network | ~mask
        if broadcast - network > 255 {
            network = ip & 0xFFFF_FF00
            broadcast = network | 0xFF
        }
        guard broadcast > network + 1 else { return [] }

        var hosts: [String] = []
        var candidate = network + 1
        while candidate < broadcast {
            if candidate != ip { hosts.append(ipv4String(candidate)) }
            candidate += 1
        }
        return hosts
    }

    // MARK: - Interfaces

    /// Wi-Fi / Ethernet / hotspot-bridge interfaces that are up and have an
    /// IPv4 address.
    public static func localInterfaces() -> [LocalInterface] {
        #if canImport(Darwin)
        var list: [LocalInterface] = []
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            let entry = current.pointee
            cursor = entry.ifa_next

            guard let addr = entry.ifa_addr, let mask = entry.ifa_netmask else { continue }
            guard addr.pointee.sa_family == sa_family_t(AF_INET) else { continue }

            let flags = Int32(entry.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }

            let name = String(cString: entry.ifa_name)
            guard name.hasPrefix("en") || name.hasPrefix("bridge") else { continue }
            guard let address = numericHost(addr), let netmask = numericHost(mask) else { continue }
            if address.hasPrefix("169.254.") { continue }

            list.append(LocalInterface(name: name, address: address, netmask: netmask))
        }
        return list
        #else
        return []
        #endif
    }

    #if canImport(Darwin)
    private static func numericHost(_ socketAddress: UnsafeMutablePointer<sockaddr>) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let status = getnameinfo(
            socketAddress,
            socklen_t(MemoryLayout<sockaddr_in>.size),
            &buffer,
            socklen_t(buffer.count),
            nil,
            0,
            NI_NUMERICHOST
        )
        return status == 0 ? String(cString: buffer) : nil
    }
    #endif

    // MARK: - Scanning

    /// Probes every candidate address. Reports progress from 0 to 1 and
    /// returns what answered like Cider.
    public static func scan(
        ports: [Int] = LANScanner.defaultPorts,
        interfaces: [LocalInterface]? = nil,
        timeout: TimeInterval = 0.9,
        maxConcurrent: Int = 64,
        onProgress: (@Sendable (Double) -> Void)? = nil,
        onFound: (@Sendable (DiscoveredCider) -> Void)? = nil
    ) async -> [DiscoveredCider] {
        let found = interfaces ?? localInterfaces()
        var targets: [(host: String, port: Int)] = []
        var seen = Set<String>()
        for interface in found {
            for host in candidateHosts(address: interface.address, netmask: interface.netmask) {
                for port in ports where seen.insert("\(host):\(port)").inserted {
                    targets.append((host, port))
                }
            }
        }
        guard !targets.isEmpty else { return [] }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout + 0.5
        configuration.waitsForConnectivity = false
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        var results: [DiscoveredCider] = []
        let batchSize = max(1, maxConcurrent)
        var index = 0
        while index < targets.count {
            let batch = Array(targets[index ..< min(index + batchSize, targets.count)])
            await withTaskGroup(of: DiscoveredCider?.self) { group in
                for target in batch {
                    group.addTask {
                        await probe(host: target.host, port: target.port, session: session)
                    }
                }
                for await result in group {
                    if let result {
                        results.append(result)
                        onFound?(result)
                    }
                }
            }
            index += batch.count
            onProgress?(Double(index) / Double(targets.count))
        }
        return results.sorted { ($0.host, $0.port) < ($1.host, $1.port) }
    }

    static func probe(host: String, port: Int, session: URLSession) async -> DiscoveredCider? {
        guard let url = URL(string: "http://\(host):\(port)/api/v1/playback/active") else { return nil }
        do {
            let (_, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse else { return nil }
            switch http.statusCode {
            case 200, 204:
                return DiscoveredCider(host: host, port: port, needsToken: false)
            case 401, 403:
                return DiscoveredCider(host: host, port: port, needsToken: true)
            default:
                return nil
            }
        } catch {
            return nil
        }
    }
}
