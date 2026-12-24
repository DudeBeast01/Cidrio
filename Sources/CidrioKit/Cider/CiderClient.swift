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
    case notCached
    case needsV2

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
        case .notCached:
            return "Nothing saved for that yet."
        case .needsV2:
            return "That needs the V2 connection. Choose Auto or V2 in Settings."
        }
    }
}

/// How an Apple Music API request may use the saved copies.
public enum CachePolicy: Sendable {
    /// Always ask Cider (and save the answer).
    case network
    /// Only the saved copy; throws `notCached` when there is none.
    case cacheOnly
    /// The saved copy at once if there is one (refreshing it behind the
    /// scenes when it is getting old), otherwise ask Cider.
    case cacheFirst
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
    private let fixedVersion: APIVersion?
    /// Read each time, so changing the setting applies at once.
    private var version: APIVersion { fixedVersion ?? .current }
    private var isV2: Bool { version == .v2 }

    private let session: URLSession
    private let cache: ResponseCache?
    private let flightLock = NSLock()
    private var inFlight: [String: Task<Data, Error>] = [:]
    /// A saved answer older than this is refreshed in the background.
    private static let revalidateAfter: TimeInterval = 30
    private static let playback = "/api/v1/playback"

    /// Cider Remote (the official app) sends plain 0-based list positions, so no shift.
    static let queueIndexBase = 0

    public init(
        endpoint: CiderEndpoint,
        token: String?,
        session: URLSession? = nil,
        cache: ResponseCache? = nil,
        version: APIVersion? = nil
    ) {
        fixedVersion = version
        self.endpoint = endpoint
        self.token = token
        self.cache = cache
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
            DiagnosticLog.shared.add("\(method) \(path): \(error.localizedDescription)")
            throw error
        } catch {
            if (error as? URLError)?.code != .cancelled {
                DiagnosticLog.shared.add("\(method) \(path): \(error.localizedDescription)")
            }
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
            try await send("GET", isV2 ? "/api/v2/playback/state" : "\(Self.playback)/active", timeout: 3)
            return .ready
        } catch CiderError.unauthorized {
            return .needsToken
        } catch {
            return .unreachable
        }
    }

    public func nowPlaying() async throws -> MediaAttributes? {
        if isV2 {
            let (data, _) = try await send("GET", "/api/v2/playback")
            return CiderV2.nowPlaying(data)
        }
        let (data, status) = try await send("GET", "\(Self.playback)/now-playing")
        if status == 204 || data.isEmpty { return nil }
        return NowPlayingParser.parse(data)
    }

    // MARK: - Transport controls

    public func playPause() async throws {
        if isV2 { try await send("POST", "/api/v2/playback/toggle") } else { try await command("playpause") }
    }
    public func play() async throws {
        if isV2 { try await send("POST", "/api/v2/playback/play") } else { try await command("play") }
    }

    /// Whether Cider is playing right now, or nil if it didn't say.
    public func isPlaying() async throws -> Bool? {
        if isV2 {
            let (data, _) = try await send("GET", "/api/v2/playback/state")
            return (CiderV2.payload(data)?["state"] as? String).map { $0 == "playing" }
        }
        let (data, _) = try await send("GET", "\(Self.playback)/is-playing")
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        for key in ["is_playing", "isPlaying", "playing"] {
            if let value = object[key] as? Bool { return value }
        }
        return nil
    }
    public func next() async throws {
        if isV2 { try await send("POST", "/api/v2/playback/next") } else { try await command("next") }
    }

    public func previous() async throws {
        if isV2 { try await send("POST", "/api/v2/playback/previous") } else { try await command("previous") }
    }

    public func seek(to seconds: Double) async throws {
        let body = ["position": max(0, seconds)]
        if isV2 { try await send("POST", "/api/v2/playback/seek", body: body) } else { try await command("seek", body: body) }
    }

    public func volume() async throws -> Double? {
        let (data, _) = try await send("GET", isV2 ? "/api/v2/audio/volume" : "\(Self.playback)/volume")
        if isV2 { return (CiderV2.payload(data)?["volume"] as? NSNumber)?.doubleValue }
        return JSONValue.firstNumber(in: data, preferredKeys: ["volume", "value"])
    }

    public func setVolume(_ value: Double) async throws {
        let body = ["volume": min(1, max(0, value))]
        if isV2 { try await send("PATCH", "/api/v2/audio/volume", body: body) } else { try await command("volume", body: body) }
    }

    public func shuffleMode() async throws -> Int? {
        if isV2 {
            let (data, _) = try await send("GET", "/api/v2/playback/shuffle")
            return (CiderV2.payload(data)?["enabled"] as? Bool).map { $0 ? 1 : 0 }
        }
        let (data, _) = try await send("GET", "\(Self.playback)/shuffle-mode")
        return JSONValue.firstNumber(in: data, preferredKeys: ["value", "shuffleMode"]).flatMap { Int(finite: $0) }
    }

    public func repeatMode() async throws -> Int? {
        if isV2 {
            let (data, _) = try await send("GET", "/api/v2/playback/repeat")
            return (CiderV2.payload(data)?["mode"] as? String).flatMap(CiderV2.repeatNumber)
        }
        let (data, _) = try await send("GET", "\(Self.playback)/repeat-mode")
        return JSONValue.firstNumber(in: data, preferredKeys: ["value", "repeatMode"]).flatMap { Int(finite: $0) }
    }

    public func toggleShuffle() async throws {
        if isV2 { try await send("POST", "/api/v2/playback/shuffle/toggle") } else { try await command("toggle-shuffle") }
    }

    public func toggleRepeat() async throws {
        if isV2 { try await send("POST", "/api/v2/playback/repeat/toggle") } else { try await command("toggle-repeat") }
    }

    public func addToLibrary() async throws {
        if isV2 {
            try await send("POST", "/api/v2/library/now-playing/add")
        } else {
            try await command("add-to-library")
        }
    }

    /// -1 dislike, 0 clear, 1 love.
    public func setRating(_ rating: Int) async throws {
        let body = ["rating": rating]
        if isV2 {
            try await send("PUT", "/api/v2/library/now-playing/rating", body: body)
        } else {
            try await command("set-rating", body: body)
        }
    }

    // MARK: - Playing things

    /// The same body goes to either API; only the path differs.
    private func play(_ v1: String, _ v2: String, body: [String: String]) async throws {
        if isV2 { try await send("POST", "/api/v2/\(v2)", body: body) } else { try await command(v1, body: body) }
    }

    public func playItem(type: String, id: String) async throws {
        try await play("play-item", "playback/play-item", body: ["type": type, "id": id])
    }

    public func playItem(href: String) async throws {
        try await play("play-item-href", "playback/play-href", body: ["href": href])
    }

    public func playNext(type: String, id: String) async throws {
        try await play("play-next", "queue/add-next", body: ["type": type, "id": id])
    }

    public func playLater(type: String, id: String) async throws {
        try await play("play-later", "queue/add-later", body: ["type": type, "id": id])
    }

    // MARK: - Queue

    public func queue() async throws -> [AMResource] {
        if isV2 {
            var items: [AMResource] = []
            var offset = 0
            var total = 0
            repeat {
                let (data, _) = try await send("GET", "/api/v2/queue?offset=\(offset)&limit=200", timeout: 10)
                let page = CiderV2.queuePage(data)
                items += page.items
                total = page.total
                offset += 200
            } while offset < min(total, 1000)
            return items
        }
        let (data, status) = try await send("GET", "\(Self.playback)/queue", timeout: 10)
        if status == 204 || data.isEmpty { return [] }
        return QueueParser.parse(data)
    }

    /// Moves a song and checks that Cider really did it. `source` and
    /// `destination` are positions in the list on screen; the ids find the
    /// same songs in Cider's own list, whose numbering can differ. V2 is tried
    /// first (unless V1 is chosen), then V1 if nothing changed.
    /// Returns false when Cider's queue stayed the same.
    @discardableResult
    public func moveQueueItem(
        from source: Int,
        to destination: Int,
        moving: String? = nil,
        target: String? = nil
    ) async throws -> Bool {
        var ways: [Bool] = []
        if version != .v1 { ways.append(true) }
        if version != .v2 { ways.append(false) }

        var failure: Error?
        var answered = false
        for useV2 in ways {
            let name = useV2 ? "v2" : "v1"
            do {
                let before = try await queueIDs(v2: useV2)
                let from = QueueIndex.find(moving, in: before, near: source)
                let to = QueueIndex.find(target, in: before, near: destination)
                DiagnosticLog.shared.add("Queue move (\(name)): \(source)>\(destination) on screen, \(from)>\(to) of \(before.count) in Cider")
                if useV2 {
                    try await send("POST", "/api/v2/queue/move", body: ["from": from, "to": to])
                } else {
                    try await command("queue/move-to-position", body: [
                        "startIndex": from + Self.queueIndexBase,
                        "destinationIndex": to + Self.queueIndexBase,
                        "returnQueue": false,
                    ])
                }
                answered = true
                // Give Cider a moment; some moves take a little to show.
                for _ in 0..<3 {
                    try await Task.sleep(nanoseconds: 400_000_000)
                    if try await queueIDs(v2: useV2) != before { return true }
                }
                DiagnosticLog.shared.add("Queue move (\(name)): Cider accepted it but the queue didn't change")
            } catch let error as CiderError {
                DiagnosticLog.shared.add("Queue move (\(name)) failed: \(error.localizedDescription)")
                failure = error
            }
        }
        if !answered, let failure { throw failure }
        return false
    }

    /// Every entry in Cider's queue, in order. Entries are never skipped, so
    /// positions here are Cider's positions.
    private func queueIDs(v2: Bool) async throws -> [String] {
        if v2 {
            var ids: [String] = []
            var offset = 0
            var total = 0
            repeat {
                let (data, _) = try await send("GET", "/api/v2/queue?offset=\(offset)&limit=200", timeout: 10)
                ids += QueueIndex.v2IDs(data)
                total = CiderV2.queuePage(data).total
                offset += 200
            } while offset < min(total, 1000)
            return ids
        }
        let (data, _) = try await send("GET", "\(Self.playback)/queue", timeout: 10)
        return QueueIndex.v1IDs(data)
    }

    public func removeQueueItem(at index: Int) async throws {
        if isV2 {
            try await send("DELETE", "/api/v2/queue/items/\(index)")
            return
        }
        if version == .auto {
            do {
                try await send("DELETE", "/api/v2/queue/items/\(index)")
                return
            } catch CiderError.badStatus(let code) where code == 404 || code == 405 {
                DiagnosticLog.shared.add("Queue remove: v2 not available, using v1")
            } catch CiderError.unauthorized {
                DiagnosticLog.shared.add("Queue remove: v2 refused the token, using v1")
            }
        }
        try await command("queue/remove-by-index", body: ["index": index + Self.queueIndexBase])
    }

    // MARK: - Audio settings (Cider 4.1, v2 API)

    /// Reads crossfade, Automix, Atmos, Listening Mode and the Smart Queue
    /// Optimizer. Anything Cider doesn't answer is left nil.
    public func audioSettings() async throws -> AudioSettings {
        if version == .v1 { throw CiderError.needsV2 }
        var result = AudioSettings()
        var firstError: Error?

        func object(_ path: String) async -> [String: Any]? {
            do {
                let (data, _) = try await send("GET", path)
                let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                return root?["data"] as? [String: Any]
            } catch {
                if firstError == nil { firstError = error }
                return nil
            }
        }

        if let crossfade = await object("/api/v2/audio/crossfade") {
            result.crossfade = crossfade["enabled"] as? Bool
            result.crossfadeSeconds = (crossfade["durationSec"] as? NSNumber)?.doubleValue
        }
        if let automix = await object("/api/v2/audio/automix") {
            result.automix = automix["enabled"] as? Bool
        }
        if let atmos = await object("/api/v2/audio/atmos") {
            result.atmos = atmos["enabled"] as? Bool
        }
        if let mode = await object("/api/v2/audio/listening-mode") {
            result.listeningMode = mode["mode"] as? String
            result.listeningModeAvailable = mode["available"] as? Bool ?? true
        }
        if let queue = await object("/api/v2/queue/smart-optimizer") {
            result.smartQueue = queue["enabled"] as? Bool
        }

        if result.isEmpty, let firstError { throw firstError }
        return result
    }

    public func setCrossfade(enabled: Bool) async throws {
        try await send("PATCH", "/api/v2/audio/crossfade", body: ["enabled": enabled])
    }

    public func setCrossfade(seconds: Double) async throws {
        try await send("PATCH", "/api/v2/audio/crossfade", body: ["durationSec": seconds])
    }

    public func setAutomix(enabled: Bool) async throws {
        try await send("PATCH", "/api/v2/audio/automix", body: ["enabled": enabled])
    }

    public func setAtmos(enabled: Bool) async throws {
        try await send("PATCH", "/api/v2/audio/atmos", body: ["enabled": enabled])
    }

    public func setListeningMode(_ mode: String) async throws {
        try await send("PATCH", "/api/v2/audio/listening-mode", body: ["mode": mode])
    }

    public func toggleSmartQueue() async throws {
        try await send("POST", "/api/v2/queue/smart-optimizer/toggle")
    }

    // MARK: - Apple Music API passthrough

    /// Runs an Apple Music API request (`/v1/...`) through Cider, which signs
    /// it with the listener's own account, and returns the raw response for
    /// endpoints whose shape isn't a plain page (such as charts).
    public func amapiData(_ path: String, policy: CachePolicy = .network) async throws -> Data {
        guard let cache else {
            if policy == .cacheOnly { throw CiderError.notCached }
            return try await fetchAmapi(path)
        }
        let key = "\(endpoint.id.uuidString)|\(path)"
        switch policy {
        case .network:
            return try await sharedFetch(path, key: key, cache: cache)
        case .cacheOnly:
            guard let saved = cache.entry(for: key) else { throw CiderError.notCached }
            return saved.data
        case .cacheFirst:
            if let saved = cache.entry(for: key) {
                if Date().timeIntervalSince(saved.date) > Self.revalidateAfter {
                    Task { _ = try? await self.sharedFetch(path, key: key, cache: cache) }
                }
                return saved.data
            }
            return try await sharedFetch(path, key: key, cache: cache)
        }
    }

    private func fetchAmapi(_ path: String) async throws -> Data {
        if isV2 {
            let (data, _) = try await send("GET", CiderV2.amapiPath(path), timeout: 20)
            return data
        }
        let (data, _) = try await send("POST", "/api/v1/amapi/run-v3", body: ["path": path], timeout: 20)
        return data
    }

    /// One request per path at a time: everyone asking for the same thing
    /// shares it, and the answer is saved even if nobody is still waiting.
    private func sharedFetch(_ path: String, key: String, cache: ResponseCache) async throws -> Data {
        try await claim(path, key: key, cache: cache).value
    }

    private func claim(_ path: String, key: String, cache: ResponseCache) -> Task<Data, Error> {
        flightLock.lock()
        defer { flightLock.unlock() }
        if let running = inFlight[key] { return running }
        let task = Task<Data, Error> { [self] in
            defer { release(key) }
            let data = try await fetchAmapi(path)
            cache.store(data, for: key)
            return data
        }
        inFlight[key] = task
        return task
    }

    private func release(_ key: String) {
        flightLock.lock()
        inFlight[key] = nil
        flightLock.unlock()
    }

    /// Runs an Apple Music API request and decodes a page of resources.
    public func amapi(_ path: String, policy: CachePolicy = .network) async throws -> AMPage {
        try AMAPIDecoding.page(from: await amapiData(path, policy: policy))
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

/// Cider's sound settings, as read from the v2 API.
public struct AudioSettings: Equatable, Sendable {
    public var crossfade: Bool?
    public var crossfadeSeconds: Double?
    public var automix: Bool?
    public var atmos: Bool?
    public var listeningMode: String?
    public var listeningModeAvailable = true
    public var smartQueue: Bool?

    public init() {}

    var isEmpty: Bool {
        crossfade == nil && automix == nil && atmos == nil && listeningMode == nil && smartQueue == nil
    }
}
