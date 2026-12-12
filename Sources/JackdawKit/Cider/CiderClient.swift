import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum CiderError: Error, LocalizedError, Equatable, Sendable {
    case invalidURL
    case unreachable(String)
    case unauthorized
    case badStatus(Int)
    case decoding(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "That address isn't valid."
        case .unreachable(let detail):
            return "Couldn't reach Cider. \(detail)"
        case .unauthorized:
            return "Cider rejected the access token."
        case .badStatus(let code):
            return "Cider answered with HTTP \(code)."
        case .decoding(let detail):
            return detail
        }
    }
}

/// What a quick check of an address found.
public enum CiderProbe: Equatable, Sendable {
    case ready
    case needsToken
    case unreachable
}

/// Talks to Cider's local REST API (`/api/v1/...`).
///
/// Authentication, when Cider has it switched on, is an `apptoken` header. The
/// token is generated in Cider under Settings > Connectivity > Manage External
/// Application Access.
public final class CiderClient: @unchecked Sendable {
    public let endpoint: CiderEndpoint
    public var token: String?

    private let session: URLSession
    private static let playback = "/api/v1/playback"

    /// The queue endpoints are documented as 1-indexed.
    static let queueIndexBase = 1

    public init(endpoint: CiderEndpoint, token: String?, session: URLSession? = nil) {
        self.endpoint = endpoint
        self.token = token
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 8
            configuration.timeoutIntervalForResource = 20
            configuration.waitsForConnectivity = false
            self.session = URLSession(configuration: configuration)
        }
    }

    // MARK: - Transport

    func makeRequest(method: String, path: String, body: Any?, timeout: TimeInterval?) throws -> URLRequest {
        guard let url = endpoint.url(path: path) else { throw CiderError.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = method
        if let timeout { request.timeoutInterval = timeout }
        if let token, !token.isEmpty {
            request.setValue(token, forHTTPHeaderField: "apptoken")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return request
    }

    @discardableResult
    func send(
        _ method: String,
        _ path: String,
        body: Any? = nil,
        timeout: TimeInterval? = nil
    ) async throws -> (data: Data, status: Int) {
        let request = try makeRequest(method: method, path: path, body: body, timeout: timeout)
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw CiderError.badStatus(-1) }
            if http.statusCode == 401 || http.statusCode == 403 { throw CiderError.unauthorized }
            guard (200..<300).contains(http.statusCode) else { throw CiderError.badStatus(http.statusCode) }
            return (data, http.statusCode)
        } catch let error as CiderError {
            throw error
        } catch {
            throw CiderError.unreachable(error.localizedDescription)
        }
    }

    private func command(_ name: String, body: Any? = nil) async throws {
        try await send("POST", "\(Self.playback)/\(name)", body: body)
    }

    // MARK: - Status

    /// A quick reachability check, cheap enough to run against many hosts.
    public func probe() async -> CiderProbe {
        do {
            try await send("GET", "\(Self.playback)/active", timeout: 3)
            return .ready
        } catch CiderError.unauthorized {
            return .needsToken
        } catch {
            return .unreachable
        }
    }

    public func nowPlaying() async throws -> MediaAttributes? {
        let (data, status) = try await send("GET", "\(Self.playback)/now-playing")
        if status == 204 || data.isEmpty { return nil }
        return NowPlayingParser.parse(data)
    }

    public func isPlaying() async throws -> Bool {
        let (data, _) = try await send("GET", "\(Self.playback)/is-playing")
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        if let b = object["is_playing"] as? Bool { return b }
        if let b = object["isPlaying"] as? Bool { return b }
        return false
    }

    // MARK: - Transport controls

    public func play() async throws { try await command("play") }
    public func pause() async throws { try await command("pause") }
    public func playPause() async throws { try await command("playpause") }
    public func stop() async throws { try await command("stop") }
    public func next() async throws { try await command("next") }
    public func previous() async throws { try await command("previous") }

    public func seek(to seconds: Double) async throws {
        try await command("seek", body: ["position": max(0, seconds)])
    }

    public func volume() async throws -> Double? {
        let (data, _) = try await send("GET", "\(Self.playback)/volume")
        return JSONValue.firstNumber(in: data, preferredKeys: ["volume", "value"])
    }

    public func setVolume(_ value: Double) async throws {
        try await command("volume", body: ["volume": min(1, max(0, value))])
    }

    public func shuffleMode() async throws -> Int? {
        let (data, _) = try await send("GET", "\(Self.playback)/shuffle-mode")
        return JSONValue.firstNumber(in: data, preferredKeys: ["value", "shuffleMode"]).map { Int($0) }
    }

    public func repeatMode() async throws -> Int? {
        let (data, _) = try await send("GET", "\(Self.playback)/repeat-mode")
        return JSONValue.firstNumber(in: data, preferredKeys: ["value", "repeatMode"]).map { Int($0) }
    }

    public func toggleShuffle() async throws { try await command("toggle-shuffle") }
    public func toggleRepeat() async throws { try await command("toggle-repeat") }

    public func addToLibrary() async throws { try await command("add-to-library") }

    /// -1 dislike, 0 clear, 1 love.
    public func setRating(_ rating: Int) async throws {
        try await command("set-rating", body: ["rating": rating])
    }

    // MARK: - Playing things

    public func playItem(type: String, id: String) async throws {
        try await command("play-item", body: ["type": type, "id": id])
    }

    public func playItem(href: String) async throws {
        try await command("play-item-href", body: ["href": href])
    }

    public func playURL(_ url: String) async throws {
        try await command("play-url", body: ["url": url])
    }

    public func playNext(type: String, id: String) async throws {
        try await command("play-next", body: ["type": type, "id": id])
    }

    public func playLater(type: String, id: String) async throws {
        try await command("play-later", body: ["type": type, "id": id])
    }

    // MARK: - Queue

    public func queue() async throws -> [AMResource] {
        let (data, status) = try await send("GET", "\(Self.playback)/queue", timeout: 10)
        if status == 204 || data.isEmpty { return [] }
        return QueueParser.parse(data)
    }

    /// Positions here are 0-based in the app; the API's base is applied here.
    public func moveQueueItem(from source: Int, to destination: Int) async throws {
        let payload: [String: Any] = [
            "startIndex": source + Self.queueIndexBase,
            "destinationIndex": destination + Self.queueIndexBase,
            "returnQueue": false,
        ]
        try await command("queue/move-to-position", body: payload)
    }

    public func removeQueueItem(at index: Int) async throws {
        try await command("queue/remove-by-index", body: ["index": index + Self.queueIndexBase])
    }

    public func clearQueue() async throws {
        try await command("queue/clear-queue")
    }

    // MARK: - Apple Music API passthrough

    /// Runs an Apple Music API request (`/v1/...`) through Cider, which signs
    /// it with the listener's own account, and returns the raw response for
    /// endpoints whose shape isn't a plain page (such as charts).
    public func amapiData(_ path: String) async throws -> Data {
        let (data, _) = try await send("POST", "/api/v1/amapi/run-v3", body: ["path": path], timeout: 20)
        return data
    }

    /// Runs an Apple Music API request and decodes a page of resources.
    public func amapi(_ path: String) async throws -> AMPage {
        try AMAPIDecoding.page(from: await amapiData(path))
    }
}

public enum NowPlayingParser {
    /// `{ "status": "ok", "info": { ...song attributes... } }`
    public static func parse(_ data: Data) -> MediaAttributes? {
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let info = object["info"] as? [String: Any],
            let bytes = try? JSONSerialization.data(withJSONObject: info)
        else { return nil }
        return try? JSONDecoder().decode(MediaAttributes.self, from: bytes)
    }
}

public enum QueueParser {
    /// The queue is a JSON array of resources; some versions wrap it in an
    /// object. Both are accepted.
    public static func parse(_ data: Data) -> [AMResource] {
        guard let object = try? JSONSerialization.jsonObject(with: data) else { return [] }
        var array: [Any]?
        if let direct = object as? [Any] {
            array = direct
        } else if let dict = object as? [String: Any] {
            for key in ["queue", "items", "data"] {
                if let found = dict[key] as? [Any] {
                    array = found
                    break
                }
            }
        }
        guard let array, let bytes = try? JSONSerialization.data(withJSONObject: array) else { return [] }
        let lossy = (try? JSONDecoder().decode([Lossy<AMResource>].self, from: bytes)) ?? []
        return lossy.compactMap { $0.value }
    }
}
