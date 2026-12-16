import Foundation
import PlasmaKit

/// A pretend Cider that lives inside the app, for testing Plasma with no PC.
///
/// Requests to `DemoCider.host` are answered by `DemoCiderProtocol` from the
/// in-memory state below. Nothing touches the network (except the sample
/// artwork, which is fetched from picsum.photos by the image loader). The
/// response shapes follow `Tools/mock-cider`, which follows Cider's public
/// API docs. This proves the app's screens and logic only. It says nothing
/// about how a real Cider, or Cider Connect, behaves.
final class DemoCider: @unchecked Sendable {
    static let shared = DemoCider()
    static let host = "demo.plasma.invalid"

    static var endpoint: CiderEndpoint {
        CiderEndpoint(id: demoID, name: "Demo Cider (simulated)", host: host)
    }
    static let demoID = UUID(uuidString: "D3A0D3A0-0000-4000-8000-00000000D3A0")!

    static func isDemo(_ endpoint: CiderEndpoint) -> Bool { endpoint.host == host }

    /// A `URLSession` whose every request is answered by the demo.
    static var session: URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DemoCiderProtocol.self]
        return URLSession(configuration: configuration)
    }

    // MARK: - Catalogue

    private struct Song {
        let id: String, name: String, artist: String, album: String, albumID: String
        let ms: Int, bg: String
    }

    private let songs: [Song] = [
        Song(id: "2001", name: "Patch Cable", artist: "The Operators", album: "Switchboard", albumID: "al1", ms: 214_000, bg: "2b1a66"),
        Song(id: "2002", name: "Late Night Relay", artist: "The Operators", album: "Switchboard", albumID: "al1", ms: 241_000, bg: "2b1a66"),
        Song(id: "2003", name: "Dial Tone Dreams", artist: "The Operators", album: "Switchboard", albumID: "al1", ms: 96_000, bg: "2b1a66"),
        Song(id: "2004", name: "Glass Hours", artist: "Liquid Static", album: "Refraction", albumID: "al2", ms: 187_000, bg: "7a2bd8"),
        Song(id: "2005", name: "Prism", artist: "Liquid Static", album: "Refraction", albumID: "al2", ms: 203_000, bg: "7a2bd8"),
        Song(id: "2006", name: "Caustic", artist: "Liquid Static", album: "Refraction", albumID: "al2", ms: 178_000, bg: "7a2bd8"),
        Song(id: "2007", name: "Night Signal", artist: "Halcyon Wire", album: "Collector", albumID: "al3", ms: 199_000, bg: "1c5f8a"),
        Song(id: "2008", name: "Static Bloom", artist: "Halcyon Wire", album: "Collector", albumID: "al3", ms: 225_000, bg: "1c5f8a"),
    ]

    private let albums: [(id: String, name: String, artist: String, bg: String)] = [
        ("al1", "Switchboard", "The Operators", "2b1a66"),
        ("al2", "Refraction", "Liquid Static", "7a2bd8"),
        ("al3", "Collector", "Halcyon Wire", "1c5f8a"),
    ]

    // MARK: - State

    private let lock = NSLock()
    private var queue: [Int] = []          // indexes into `songs`
    private var current = 0                // index into `queue`
    private var playing = true
    private var base = 12.0                // seconds at `anchor`
    private var anchor = Date()
    private var volume = 0.6
    private var shuffle = 0
    private var repeatMode = 0
    private var favorite = false
    private var inLibrary = false

    private init() { resetLocked() }

    /// Back to the starting state. Called each time demo mode is started.
    func reset() {
        lock.lock(); defer { lock.unlock() }
        resetLocked()
    }

    private func resetLocked() {
        queue = Array(songs.indices)
        current = 0
        playing = true
        base = 12
        anchor = Date()
        volume = 0.6
        shuffle = 0
        repeatMode = 0
        favorite = false
        inLibrary = false
    }

    private var now: Song { songs[queue[current]] }

    private func position() -> Double {
        playing ? base + Date().timeIntervalSince(anchor) : base
    }

    private func seek(to seconds: Double) {
        base = max(0, seconds)
        anchor = Date()
    }

    private func setPlaying(_ value: Bool) {
        base = position()
        anchor = Date()
        playing = value
    }

    private func startTrack(at index: Int) {
        current = (index + queue.count) % queue.count
        seek(to: 0)
        favorite = false
        inLibrary = false
    }

    /// Moves on when the song has run out, like a real player would.
    private func settle() {
        guard !queue.isEmpty else { return }
        var guardCount = 0
        while playing, position() >= Double(now.ms) / 1000, guardCount < 20 {
            guardCount += 1
            if repeatMode == 1 {
                seek(to: 0)
            } else if current + 1 < queue.count || repeatMode == 2 {
                startTrack(at: current + 1)
            } else {
                setPlaying(false)
                seek(to: 0)
            }
        }
    }

    // MARK: - JSON helpers

    private func art(_ bg: String, seed: String) -> [String: Any] {
        [
            "url": "https://picsum.photos/seed/plasma-\(seed)/{w}/{h}",
            "bgColor": bg, "textColor1": "ffffff", "textColor2": "e6d9ff",
            "textColor3": "c9b8ff", "textColor4": "b399ff",
        ]
    }

    private func attributes(_ s: Song) -> [String: Any] {
        [
            "name": s.name, "artistName": s.artist, "albumName": s.album,
            "durationInMillis": s.ms, "hasLyrics": true,
            "artwork": art(s.bg, seed: s.albumID),
            "playParams": ["id": s.id, "kind": "song"],
        ]
    }

    private func resource(_ s: Song) -> [String: Any] {
        ["id": s.id, "type": "songs", "href": "/v1/catalog/us/songs/\(s.id)", "attributes": attributes(s)]
    }

    private func albumResource(_ a: (id: String, name: String, artist: String, bg: String)) -> [String: Any] {
        [
            "id": a.id, "type": "albums", "href": "/v1/catalog/us/albums/\(a.id)",
            "attributes": [
                "name": a.name, "artistName": a.artist, "artwork": art(a.bg, seed: a.id),
                "playParams": ["id": a.id, "kind": "album"],
            ] as [String: Any],
        ]
    }

    private var playlistResource: [String: Any] {
        [
            "id": "pl1", "type": "playlists", "href": "/v1/catalog/us/playlists/pl1",
            "attributes": [
                "name": "Demo Mix", "curatorName": "Plasma Demo", "artwork": art("c2306b", seed: "pl1"),
                "playParams": ["id": "pl1", "kind": "playlist"],
            ] as [String: Any],
        ]
    }

    private func artistResource(_ a: (id: String, name: String, artist: String, bg: String)) -> [String: Any] {
        [
            "id": "ar-\(a.id)", "type": "artists", "href": "/v1/catalog/us/artists/ar-\(a.id)",
            "attributes": ["name": a.artist, "artwork": art(a.bg, seed: "ar-\(a.id)")] as [String: Any],
        ]
    }

    private func recentAlbum(_ i: Int) -> [String: Any] {
        let a = albums[i % albums.count]
        let id = "l.\(1000 + i)"
        return [
            "id": id, "type": "library-albums", "href": "/v1/me/library/albums/\(id)",
            "attributes": [
                "name": i < albums.count ? a.name : "\(a.name) (\(i / albums.count + 1))",
                "artistName": a.artist, "artwork": art(a.bg, seed: a.id),
                "playParams": ["id": id, "kind": "album", "isLibrary": true] as [String: Any],
            ] as [String: Any],
        ]
    }

    /// Songs inside an album, the playlist, or a library album.
    private func songIndexes(inContainer id: String) -> [Int] {
        if id.hasPrefix("l."), let n = Int(id.dropFirst(2)) {
            return indexes(inAlbum: albums[(n - 1000) % albums.count].id)
        }
        if albums.contains(where: { $0.id == id }) { return indexes(inAlbum: id) }
        if id.hasPrefix("ar-") { return indexes(inAlbum: String(id.dropFirst(3))) }
        return Array(songs.indices)   // the playlist, or anything unknown
    }

    private func indexes(inAlbum id: String) -> [Int] {
        songs.indices.filter { songs[$0].albumID == id }
    }

    // MARK: - Lyrics

    private let ttml = """
    <tt xmlns:ttm="http://www.w3.org/ns/ttml#metadata" xmlns:itunes="http://music.apple.com/lyric-ttml-internal"><head><metadata><ttm:agent type="person" xml:id="v1"/><ttm:agent type="person" xml:id="v2"/></metadata></head><body><div>
    <p begin="0:08.000" end="0:12.000" ttm:agent="v1"><span begin="0:08.000" end="0:08.500">Plug</span> <span begin="0:08.500" end="0:09.200">me</span> <span begin="0:09.200" end="0:10.000">in</span> <span begin="0:10.000" end="0:10.600">and</span> <span begin="0:10.600" end="0:11.200">light</span><span begin="0:11.200" end="0:11.700">en</span> <span begin="0:11.700" end="0:12.000">up</span></p>
    <p begin="0:12.500" end="0:16.500" ttm:agent="v2"><span begin="0:12.500" end="0:13.300">Every</span> <span begin="0:13.300" end="0:14.000">wire</span> <span begin="0:14.000" end="0:14.800">is</span> <span begin="0:14.800" end="0:16.500">singing</span><span ttm:role="x-bg"><span begin="0:15.200" end="0:15.800">(oh</span> <span begin="0:15.800" end="0:16.500">yeah)</span></span></p>
    <p begin="0:17.000" end="0:21.000" ttm:agent="v1">Line-synced lines work too</p>
    <p begin="0:34.000" end="0:38.000" ttm:agent="v1"><span begin="0:34.000" end="0:35.000">After</span> <span begin="0:35.000" end="0:35.800">the</span> <span begin="0:35.800" end="0:38.000">break</span></p>
    </div></body></tt>
    """

    // MARK: - Request handling

    func respond(method: String, path: String, query: String?, body: [String: Any]) -> (Int, Data) {
        lock.lock(); defer { lock.unlock() }
        settle()
        let ok: [String: Any] = ["status": "ok"]
        let prefix = "/api/v1/playback/"

        if path == "/api/v1/amapi/run-v3" {
            return json(["status": "ok", "data": amapi(body["path"] as? String ?? "")])
        }
        guard path.hasPrefix(prefix) else { return (404, Data()) }
        let p = String(path.dropFirst(prefix.count))

        switch p {
        case "active": return (204, Data())
        case "now-playing":
            var info = attributes(now)
            info["currentPlaybackTime"] = min(position(), Double(now.ms) / 1000)
            info["inFavorites"] = favorite ? 1 : 0
            info["inLibrary"] = inLibrary
            return json(["status": "ok", "info": info])
        case "is-playing": return json(["status": "ok", "is_playing": playing])
        case "queue": return jsonArray(queue.map { resource(songs[$0]) })
        case "volume":
            if method == "GET" { return json(["status": "ok", "volume": volume]) }
            volume = min(1, max(0, body["volume"] as? Double ?? volume))
        case "shuffle-mode": return json(["status": "ok", "value": shuffle])
        case "repeat-mode": return json(["status": "ok", "value": repeatMode])
        case "toggle-shuffle": shuffle = shuffle == 0 ? 1 : 0
        case "toggle-repeat": repeatMode = (repeatMode + 2) % 3
        case "playpause": setPlaying(!playing)
        case "play": setPlaying(true)
        case "pause": setPlaying(false)
        case "next": startTrack(at: current + 1)
        case "previous":
            if position() > 3 { seek(to: 0) } else { startTrack(at: current - 1) }
        case "seek": seek(to: body["position"] as? Double ?? 0)
        case "set-rating": favorite = (body["rating"] as? Int) == 1
        case "add-to-library": inLibrary = true
        case "play-item", "play-item-href":
            let id = (body["id"] as? String)
                ?? (body["href"] as? String).flatMap { $0.split(separator: "/").last.map(String.init) }
                ?? ""
            play(id: id)
        case "play-next", "play-later":
            let id = body["id"] as? String ?? ""
            let found = songs.firstIndex { $0.id == id }.map { [$0] } ?? songIndexes(inContainer: id)
            if p == "play-next" { queue.insert(contentsOf: found, at: current + 1) } else { queue.append(contentsOf: found) }
        case "queue/move-to-position":
            let from = (body["startIndex"] as? Int ?? 1) - 1
            let to = (body["destinationIndex"] as? Int ?? 1) - 1
            if queue.indices.contains(from), (0...queue.count).contains(to) {
                let playingSong = queue[current]
                let item = queue.remove(at: from)
                queue.insert(item, at: min(to, queue.count))
                current = queue.firstIndex(of: playingSong) ?? current
            }
        case "queue/remove-by-index":
            let at = (body["index"] as? Int ?? 0) - 1
            if queue.indices.contains(at), queue.count > 1 {
                let playingSong = queue[current]
                queue.remove(at: at)
                current = queue.firstIndex(of: playingSong) ?? min(current, queue.count - 1)
            }
        default: break
        }
        return json(ok)
    }

    private func play(id: String) {
        if let single = songs.firstIndex(where: { $0.id == id }) {
            queue = Array(songs.indices)
            startTrack(at: single)
        } else {
            queue = songIndexes(inContainer: id)
            startTrack(at: 0)
        }
        playing = true
        anchor = Date()
    }

    private func json(_ value: [String: Any]) -> (Int, Data) {
        (200, (try? JSONSerialization.data(withJSONObject: value)) ?? Data())
    }

    private func jsonArray(_ value: [[String: Any]]) -> (Int, Data) {
        (200, (try? JSONSerialization.data(withJSONObject: value)) ?? Data())
    }

    /// Gives a mixed-value dictionary literal its type.
    private func obj(_ value: [String: Any]) -> [String: Any] { value }

    // MARK: - Apple Music API passthrough

    private func amapi(_ fullPath: String) -> [String: Any] {
        let parts = fullPath.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let path = String(parts[0])
        var query: [String: String] = [:]
        if parts.count > 1, let items = URLComponents(string: "http://x/?\(parts[1])")?.queryItems {
            for item in items { query[item.name] = item.value ?? "" }
        }
        let allSongs = songs.map(resource)

        if path.hasPrefix("/v1/me/storefront") { return ["data": [["id": "us", "type": "storefronts"]]] }
        if path.hasSuffix("/lyrics") || path.hasSuffix("/syllable-lyrics") {
            return ["data": [obj(["id": "lyrics", "type": "lyrics", "attributes": ["ttml": ttml]])]]
        }
        if path.hasSuffix("/search") {
            return ["results": [
                "songs": ["data": allSongs],
                "albums": ["data": albums.map(albumResource)],
                "artists": ["data": albums.map(artistResource)],
                "playlists": ["data": [playlistResource]],
            ]]
        }
        if path.hasSuffix("/charts") {
            return ["results": [
                "songs": [obj(["chart": "most-played", "name": "Top Songs", "data": allSongs])],
                "albums": [obj(["chart": "most-played", "name": "Top Albums", "data": albums.map(albumResource)])],
                "playlists": [obj(["chart": "most-played", "name": "Top Playlists", "data": [playlistResource]])],
            ]]
        }
        if path.hasSuffix("/stations") {
            return ["data": [obj([
                "id": "ra.1", "type": "stations",
                "attributes": obj(["name": "Demo Radio", "artwork": art("c2306b", seed: "ra1"),
                                   "playParams": ["id": "ra.1", "kind": "radioStation"]]),
            ])]]
        }
        if path.hasSuffix("/new-releases") { return ["data": albums.map(albumResource)] }
        if path.hasPrefix("/v1/me/recommendations") {
            let contents: [[String: Any]] = [playlistResource] + albums.map(albumResource)
            return ["data": [obj([
                "id": "rec1", "type": "personal-recommendation",
                "attributes": ["title": ["stringForDisplay": "Made for You"]],
                "relationships": ["contents": ["data": contents]],
            ])]]
        }
        if path.hasPrefix("/v1/me/recent/played") { return ["data": [playlistResource] + albums.map(albumResource)] }
        if path.hasPrefix("/v1/me/library/recently-added") {
            let total = 40
            let offset = Int(query["offset"] ?? "") ?? 0
            let limit = min(Int(query["limit"] ?? "") ?? 25, 25)
            let slice = offset < total ? (offset..<min(offset + limit, total)).map(recentAlbum) : []
            var page: [String: Any] = ["data": slice]
            if offset + limit < total { page["next"] = "/v1/me/library/recently-added?offset=\(offset + limit)" }
            return page
        }
        let pieces = path.split(separator: "/").map(String.init)
        if path.hasSuffix("/tracks"), pieces.count >= 2 {
            return ["data": songIndexes(inContainer: pieces[pieces.count - 2]).map { resource(songs[$0]) }]
        }
        if path.hasSuffix("/albums"), pieces.count >= 2, pieces[pieces.count - 2].hasPrefix("ar-") {
            let id = String(pieces[pieces.count - 2].dropFirst(3))
            return ["data": albums.filter { $0.id == id }.map(albumResource)]
        }
        if path.hasPrefix("/v1/me/library/albums") { return ["data": (0..<12).map(recentAlbum)] }
        if path.hasPrefix("/v1/me/library/playlists") { return ["data": [playlistResource]] }
        if path.hasPrefix("/v1/me/library/artists") { return ["data": albums.map(artistResource)] }
        return ["data": allSongs]
    }
}

/// Answers `DemoCider.host` requests from `DemoCider.shared`.
final class DemoCiderProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == DemoCider.host
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        var raw = request.httpBody ?? Data()
        if raw.isEmpty, let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                raw.append(buffer, count: count)
            }
            stream.close()
        }
        let body = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any] ?? [:]
        let (status, data) = DemoCider.shared.respond(
            method: request.httpMethod ?? "GET", path: url.path, query: url.query, body: body
        )
        let response = HTTPURLResponse(
            url: url, statusCode: status, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if !data.isEmpty { client?.urlProtocol(self, didLoad: data) }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
