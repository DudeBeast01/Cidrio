import Foundation

/// What we could read out of a pairing QR code, a pasted link or a typed
/// address.
public struct PairingPayload: Equatable, Sendable {
    public var host: String
    public var port: Int?
    public var token: String?
    public var name: String?
    public var useTLS: Bool

    public init(host: String, port: Int? = nil, token: String? = nil, name: String? = nil, useTLS: Bool = false) {
        self.host = host
        self.port = port
        self.token = token
        self.name = name
        self.useTLS = useTLS
    }
}

/// Cider's pairing QR format isn't publicly documented, so this reads the
/// shapes such codes plausibly take rather than one exact format:
///
/// * JSON: `{"host":"192.168.1.20","port":10767,"token":"…","name":"My PC"}`
///   (a few alternative key names are accepted)
/// * a URL: `http://192.168.1.20:10767/?token=…` or `scheme://connect?host=…&token=…`
/// * plain `host` or `host:port`
public enum PairingPayloadParser {
    private static let hostKeys = ["host", "address", "ip", "hostname", "server", "url", "origin"]
    private static let tokenKeys = ["token", "apptoken", "appToken", "apiToken", "api_token", "key", "secret"]
    private static let nameKeys = ["name", "deviceName", "device", "title"]

    public static func parse(_ raw: String) -> PairingPayload? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count < 4096 else { return nil }

        if text.hasPrefix("{"), let fromJSON = parseJSON(text) { return fromJSON }
        if text.contains("://"), let fromURL = parseURL(text) { return fromURL }
        return parseHostPort(text)
    }

    // MARK: - JSON

    private static func parseJSON(_ text: String) -> PairingPayload? {
        guard
            let data = text.data(using: .utf8),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }

        // Look at the top level first, then one level down.
        var layers: [[String: Any]] = [root]
        for key in ["data", "connection", "device", "server"] {
            if let nested = root[key] as? [String: Any] { layers.append(nested) }
        }

        func firstString(_ keys: [String]) -> String? {
            for layer in layers {
                for key in keys {
                    if let s = layer[key] as? String, !s.isEmpty { return s }
                    if let n = layer[key] as? Int { return String(n) }
                }
            }
            return nil
        }

        let token = firstString(tokenKeys)
        let name = firstString(nameKeys)
        var port: Int?
        if let p = firstString(["port"]) { port = Int(p) }

        guard let hostValue = firstString(hostKeys) else { return nil }

        // The "host" may itself be a URL or host:port.
        let base: PairingPayload?
        if hostValue.contains("://") {
            base = parseURL(hostValue)
        } else {
            base = parseHostPort(hostValue)
        }
        guard var payload = base else { return nil }
        if let port { payload.port = port }
        if let token { payload.token = token }
        if let name { payload.name = name }
        return payload
    }

    // MARK: - URL

    private static func parseURL(_ text: String) -> PairingPayload? {
        guard let components = URLComponents(string: text), let scheme = components.scheme?.lowercased() else {
            return nil
        }
        let query = Dictionary(
            (components.queryItems ?? []).compactMap { item in
                item.value.map { (item.name.lowercased(), $0) }
            },
            uniquingKeysWith: { first, _ in first }
        )

        var host = components.host
        var port = components.port
        if host == nil || host?.isEmpty == true {
            for key in ["host", "address", "ip"] {
                if let value = query[key], !value.isEmpty {
                    host = value
                    break
                }
            }
        }
        if port == nil, let p = query["port"] { port = Int(p) }
        guard let finalHost = host, isPlausibleHost(finalHost) else { return nil }

        var token: String?
        for key in ["token", "apptoken", "apitoken", "api_token", "key"] {
            if let value = query[key], !value.isEmpty {
                token = value
                break
            }
        }
        let name = query["name"] ?? query["devicename"]
        let tls = scheme == "https" || scheme == "wss" || query["tls"] == "1" || query["secure"] == "true"
        return PairingPayload(host: finalHost, port: port, token: token, name: name, useTLS: tls)
    }

    // MARK: - host[:port]

    private static func parseHostPort(_ text: String) -> PairingPayload? {
        guard !text.contains(" "), !text.contains("/"), !text.contains("{") else { return nil }

        var host = text
        var port: Int?
        if let colon = text.lastIndex(of: ":") {
            host = String(text[text.startIndex ..< colon])
            let portText = String(text[text.index(after: colon)...])
            guard let parsed = Int(portText), (1 ... 65535).contains(parsed) else { return nil }
            port = parsed
        }
        guard isPlausibleHost(host) else { return nil }
        return PairingPayload(host: host, port: port)
    }

    /// Guards against treating arbitrary QR text as an address: it must look
    /// like an IPv4 address, a dotted name, `localhost` or a `.local` name.
    static func isPlausibleHost(_ host: String) -> Bool {
        guard !host.isEmpty, host.count <= 253 else { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_")
        guard host.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return false }
        if host.lowercased() == "localhost" { return true }
        return host.contains(".")
    }
}
