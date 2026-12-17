import Foundation

/// Where a Cider instance can be reached.
/// The operating system the computer runs Cider on (shown as its icon).
public enum ComputerOS: String, Codable, CaseIterable, Sendable {
    case windows, mac, linux

    public var title: String {
        switch self {
        case .windows: return "Windows"
        case .mac: return "macOS"
        case .linux: return "Linux"
        }
    }
}

public struct CiderEndpoint: Codable, Hashable, Identifiable, Sendable {
    public static let defaultPort = 10767

    public var id: UUID
    public var name: String
    public var host: String
    public var port: Int
    public var useTLS: Bool
    /// Optional so computers saved before this existed still decode.
    public var os: ComputerOS?

    /// The OS to show, Windows until told otherwise.
    public var system: ComputerOS { os ?? .windows }

    public init(
        id: UUID = UUID(),
        name: String,
        host: String,
        port: Int = CiderEndpoint.defaultPort,
        useTLS: Bool = false,
        os: ComputerOS? = nil
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.useTLS = useTLS
        self.os = os
    }

    /// `host:port` for display.
    public var address: String {
        "\(host):\(port)"
    }

    private func components(scheme: String, path: String) -> URLComponents {
        var c = URLComponents()
        c.scheme = scheme
        c.host = host
        // Default ports are left implicit so tunnelled (https) addresses stay tidy.
        let isDefault = (useTLS && port == 443) || (!useTLS && port == 80)
        if !isDefault { c.port = port }
        c.path = path
        return c
    }

    /// An HTTP(S) URL for an API path such as `/api/v1/playback/now-playing`.
    public func url(path: String) -> URL? {
        let parts = path.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        var c = components(scheme: useTLS ? "https" : "http", path: String(parts[0]))
        if parts.count > 1 { c.percentEncodedQuery = String(parts[1]) }
        return c.url
    }

    /// The Socket.IO WebSocket URL (`EIO` is the Engine.IO protocol version).
    public func socketURL(eio: Int = 4) -> URL? {
        var c = components(scheme: useTLS ? "wss" : "ws", path: "/socket.io/")
        c.queryItems = [
            URLQueryItem(name: "EIO", value: String(eio)),
            URLQueryItem(name: "transport", value: "websocket"),
        ]
        return c.url
    }
}
