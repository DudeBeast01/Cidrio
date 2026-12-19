import Foundation

/// A titled row of content on the Home screen.
public struct Shelf: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var items: [AMResource]

    public init(id: String, title: String, items: [AMResource]) {
        self.id = id
        self.title = title
        self.items = items
    }
}

/// The library categories Apple Music's Library tab lists, in its order.
public enum LibrarySection: String, CaseIterable, Hashable, Identifiable, Sendable {
    case playlists, artists, albums, songs

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .playlists: return "Playlists"
        case .artists: return "Artists"
        case .albums: return "Albums"
        case .songs: return "Songs"
        }
    }

    public var path: String {
        "/v1/me/library/\(rawValue)?limit=100"
    }
}

/// One page of a paged Apple Music API list.
public struct ResourcePage: Sendable {
    public var items: [AMResource]
    /// The path of the next page, or nil on the last one.
    public var next: String?

    public init(items: [AMResource], next: String?) {
        self.items = items
        self.next = next
    }
}

/// Browsing, search and lyrics, all via Cider's Apple Music API passthrough,
/// so everything is the signed-in listener's own library and catalog.
public actor AppleMusicService {
    private let client: CiderClient
    private var cachedStorefront: String?

    public init(client: CiderClient) {
        self.client = client
    }

    // MARK: - Storefront

    public func storefront() async -> String {
        if let cachedStorefront { return cachedStorefront }
        if let page = try? await client.amapi("/v1/me/storefront", policy: .cacheFirst),
           let id = page.data.first?.id, !id.isEmpty {
            cachedStorefront = id
            return id
        }
        return "us"
    }

    // MARK: - Home

    /// `cacheOnly` answers from the saved copy alone (empty if there is none).
    public func homeShelves(cacheOnly: Bool = false) async -> [Shelf] {
        let policy: CachePolicy = cacheOnly ? .cacheOnly : .network
        async let recentlyPlayed = try? client.amapi("/v1/me/recent/played?limit=10", policy: policy)
        async let recommendations = try? client.amapi("/v1/me/recommendations?limit=8", policy: policy)

        var recommended: [Shelf] = []
        if let page = await recommendations {
            for (index, recommendation) in page.data.enumerated() {
                let items = recommendation.contents ?? []
                guard !items.isEmpty else { continue }
                let title = recommendation.attributes?.displayName ?? ""
                recommended.append(Shelf(
                    id: "rec-\(index)-\(recommendation.id)",
                    title: title.isEmpty ? "Made for You" : title,
                    items: items
                ))
            }
        }

        // Like Apple Music: the first picks, then what you played, then the rest.
        var shelves = Array(recommended.prefix(1))
        if let page = await recentlyPlayed, !page.data.isEmpty {
            shelves.append(Shelf(id: "recent", title: "Recently Played", items: page.data))
        }
        shelves.append(contentsOf: recommended.dropFirst())

        return shelves
    }

    // MARK: - Library

    /// The library's recently added albums and playlists, newest first.
    public static let recentlyAddedPath = "/v1/me/library/recently-added?limit=25"

    /// Loads one page. Apple's `next` link can drop the `limit` that was asked
    /// for, which would shrink every later page, so it is carried over.
    public func page(path: String, fresh: Bool = false) async throws -> ResourcePage {
        let page = try await client.amapi(path, policy: fresh ? .network : .cacheFirst)
        return ResourcePage(items: page.data, next: page.next.map { Self.carryingLimit($0, from: path) })
    }

    static func carryingLimit(_ next: String, from path: String) -> String {
        guard !next.contains("limit="), let limit = queryValue("limit", in: path) else { return next }
        return next + (next.contains("?") ? "&" : "?") + "limit=" + limit
    }

    static func queryValue(_ name: String, in path: String) -> String? {
        guard let query = path.split(separator: "?", maxSplits: 1).dropFirst().first else { return nil }
        for pair in query.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1)
            if parts.count == 2, parts[0] == name { return String(parts[1]) }
        }
        return nil
    }

    // MARK: - Pins

    /// The items pinned to the top of the account's Apple Music Library, in
    /// Apple's order. This is the request Apple's own web player makes (it is
    /// not part of the documented API), so an answer that can't be read gives
    /// an empty list rather than an error.
    public func pins(cacheOnly: Bool = false) async -> [AMResource] {
        let path = "/v1/me/library/pins?meta=libraryPin&limit=25"
            + "&include[library-songs]=albums,playlists,artists"
            + "&include[library-music-videos]=albums,playlists,artists"
            + "&include[library-artists]=catalog&fields[artists]=artwork,name"
        guard let page = try? await client.amapi(path, policy: cacheOnly ? .cacheOnly : .network) else {
            return []
        }
        return page.data.map { pin in
            var pin = pin
            // A library artist (or playlist) often carries no picture of its
            // own; the catalog copy has the real one.
            if pin.attributes?.artwork?.url == nil,
               let artwork = pin.catalog?.first?.attributes?.artwork {
                var attributes = pin.attributes ?? MediaAttributes()
                attributes.artwork = artwork
                pin.attributes = attributes
            }
            return pin
        }
    }

    // MARK: - New & Radio

    /// The New tab: new releases when the catalog offers them, then charts.
    public func newShelves(limit: Int = 10, cacheOnly: Bool = false) async -> [Shelf] {
        let storefront = await storefront()
        let policy: CachePolicy = cacheOnly ? .cacheOnly : .network
        async let releases = try? client.amapi("/v1/catalog/\(storefront)/new-releases?limit=15", policy: policy)
        async let charts = chartData(storefront: storefront, limit: limit, policy: policy)

        var shelves: [Shelf] = []
        if let page = await releases, !page.data.isEmpty {
            shelves.append(Shelf(id: "new-releases", title: "New Releases", items: page.data))
        }
        if let data = await charts {
            shelves.append(contentsOf: ChartsParser.shelves(from: data))
        }
        return shelves
    }

    private func chartData(storefront: String, limit: Int, policy: CachePolicy) async -> Data? {
        try? await client.amapiData("/v1/catalog/\(storefront)/charts?types=albums,playlists,songs&limit=\(limit)", policy: policy)
    }

    /// Apple Music's live radio stations, for the Radio tab. This is the
    /// request Apple documents for stations: `filter[featured]` is required,
    /// a bare `/stations` is not a listing.
    public func radioStations(cacheOnly: Bool = false) async -> [AMResource] {
        let storefront = await storefront()
        guard let page = try? await client.amapi(
            "/v1/catalog/\(storefront)/stations?filter[featured]=apple-music-live-radio",
            policy: cacheOnly ? .cacheOnly : .network
        ) else {
            return []
        }
        return page.data
    }

    func collect(path: String, maxPages: Int, policy: CachePolicy = .cacheFirst) async throws -> [AMResource] {
        var items: [AMResource] = []
        var nextPath: String? = path
        var pages = 0
        while let current = nextPath, pages < maxPages {
            let page = try await client.amapi(current, policy: policy)
            items.append(contentsOf: page.data)
            nextPath = page.next.map { Self.carryingLimit($0, from: current) }
            pages += 1
        }
        return items
    }

    // MARK: - Search

    public func search(_ term: String) async throws -> AMSearchResults {
        let storefront = await storefront()
        let encoded = Self.encodeQueryValue(term)
        let path = "/v1/catalog/\(storefront)/search?term=\(encoded)&types=songs,albums,artists,playlists&limit=10"
        let page = try await client.amapi(path)
        guard let results = page.results else {
            throw CiderError.decoding("Search returned nothing readable.")
        }
        return results
    }

    // MARK: - Details

    /// The tracks inside an album or playlist, or the albums of an artist.
    public func children(of resource: AMResource) async throws -> [AMResource] {
        let found = try await rawChildren(of: resource)
        // Never list an item inside itself.
        return found.filter { $0.id != resource.id }
    }

    private func rawChildren(of resource: AMResource) async throws -> [AMResource] {
        guard let base = await href(for: resource) else { return [] }
        let suffix = resource.kind == .artist ? "albums" : "tracks"
        do {
            return try await collect(path: "\(base)/\(suffix)?limit=100", maxPages: 4, policy: .network)
        } catch {
            // Some library items answer 400 to the limit. Try the plain
            // request, then the tracks included with the album itself.
            if let plain = try? await collect(path: "\(base)/\(suffix)", maxPages: 8, policy: .network), !plain.isEmpty {
                return plain
            }
            if resource.kind != .artist,
               let page = try? await client.amapi("\(base)?include=tracks", policy: .network),
               let inline = page.data.first?.tracks, !inline.isEmpty {
                return inline
            }
            throw error
        }
    }

    /// The API path of a resource, built from its type and id if it has no `href`.
    public func href(for resource: AMResource) async -> String? {
        // A pin's own link points at the pin, not at what it pins, so library
        // items are always addressed by their type and id.
        if let href = resource.href, !href.isEmpty, !href.contains("/pins") {
            // Apple's links can end in "?l=en-GB"; "/tracks" has to go before that.
            return String(href.prefix { $0 != "?" })
        }
        guard let type = resource.type else { return nil }
        if type.hasPrefix("library-") {
            return "/v1/me/library/\(type.dropFirst("library-".count))/\(resource.id)"
        }
        let storefront = await storefront()
        return "/v1/catalog/\(storefront)/\(type)/\(resource.id)"
    }

    // MARK: - Related

    /// The album and the artist a catalog song belongs to.
    public func albumAndArtist(ofSongID id: String) async -> (album: AMResource?, artist: AMResource?) {
        let storefront = await storefront()
        async let albums = try? client.amapi("/v1/catalog/\(storefront)/songs/\(id)/albums", policy: .cacheFirst)
        async let artists = try? client.amapi("/v1/catalog/\(storefront)/songs/\(id)/artists", policy: .cacheFirst)
        return (await albums?.data.first, await artists?.data.first)
    }

    // MARK: - Lyrics

    /// Word-synced lyrics when the song has them, otherwise line-synced.
    public func lyrics(forSongID id: String) async -> Lyrics? {
        let storefront = await storefront()
        for kind in ["syllable-lyrics", "lyrics"] {
            guard let page = try? await client.amapi("/v1/catalog/\(storefront)/songs/\(id)/\(kind)", policy: .cacheFirst),
                  let ttml = page.data.first?.attributes?.ttml,
                  let lyrics = TTMLParser.parse(ttml)
            else { continue }
            return lyrics
        }
        return nil
    }

    // MARK: - Warming up

    /// Loads the main screens, the library's first pages and the track lists
    /// of the first albums and playlists in the background right after
    /// connecting, so they are saved and open at once. `onShelves` gets the
    /// Home and New shelves as soon as they arrive (for artwork).
    public func prewarm(onShelves: @escaping @Sendable ([Shelf]) -> Void) async {
        // One request at a time (two for Home): Cider passes these on to Apple
        // in turn, and a flood of them would make the screen you open next
        // wait in line behind them.
        _ = await storefront()
        let homeResult = await homeShelves()
        onShelves(homeResult)
        guard !Task.isCancelled else { return }
        let newResult = await newShelves()
        onShelves(newResult)
        guard !Task.isCancelled else { return }
        _ = await radioStations()
        _ = await pins()
        for path in [Self.recentlyAddedPath] + LibrarySection.allCases.map(\.path) {
            guard !Task.isCancelled else { return }
            _ = try? await page(path: path, fresh: true)
        }
        await warmDetails(of: homeResult + newResult)
    }

    /// Track lists for the first few albums and playlists, one after another.
    private func warmDetails(of shelves: [Shelf]) async {
        let targets = shelves.prefix(2).flatMap { shelf in
            shelf.items.prefix(3).filter { $0.kind == .album || $0.kind == .playlist }
        }
        for item in targets.prefix(4) where item.tracks?.isEmpty != false {
            guard !Task.isCancelled else { return }
            _ = try? await children(of: item)
        }
    }

    // MARK: - Helpers

    static func encodeQueryValue(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

/// Turns the `results` of `/v1/catalog/{storefront}/charts` into shelves, one
/// per chart ("Top Songs", "Top Albums", ...).
public enum ChartsParser {
    private struct Chart: Decodable {
        var name: String?
        var data: [Lossy<AMResource>]?
    }

    private struct Results: Decodable {
        var songs: [Chart]?
        var albums: [Chart]?
        var playlists: [Chart]?
    }

    public static func shelves(from data: Data) -> [Shelf] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }
        let payload = AMAPIDecoding.unwrap(object, depth: 0)
        guard
            let results = payload["results"] as? [String: Any],
            let bytes = try? JSONSerialization.data(withJSONObject: results),
            let decoded = try? JSONDecoder().decode(Results.self, from: bytes)
        else { return [] }

        var shelves: [Shelf] = []
        let groups: [(String, [Chart]?)] = [
            ("songs", decoded.songs),
            ("albums", decoded.albums),
            ("playlists", decoded.playlists),
        ]
        for (key, charts) in groups {
            for (index, chart) in (charts ?? []).enumerated() {
                let items = (chart.data ?? []).compactMap { $0.value }
                guard !items.isEmpty else { continue }
                shelves.append(Shelf(
                    id: "chart-\(key)-\(index)",
                    title: chart.name ?? "Top \(key.capitalized)",
                    items: items
                ))
            }
        }
        return shelves
    }
}
