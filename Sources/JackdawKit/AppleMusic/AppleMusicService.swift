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

    var path: String {
        "/v1/me/library/\(rawValue)?limit=100"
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
        if let page = try? await client.amapi("/v1/me/storefront"),
           let id = page.data.first?.id, !id.isEmpty {
            cachedStorefront = id
            return id
        }
        return "us"
    }

    // MARK: - Home

    public func homeShelves() async -> [Shelf] {
        async let recentlyPlayed = try? client.amapi("/v1/me/recent/played?limit=10")
        async let recentlyAdded = try? client.amapi("/v1/me/library/recently-added?limit=15")
        async let recommendations = try? client.amapi("/v1/me/recommendations?limit=8")

        var shelves: [Shelf] = []

        if let page = await recentlyPlayed, !page.data.isEmpty {
            shelves.append(Shelf(id: "recent", title: "Recently Played", items: page.data))
        }

        if let page = await recommendations {
            for (index, recommendation) in page.data.enumerated() {
                let items = recommendation.contents ?? []
                guard !items.isEmpty else { continue }
                let title = recommendation.attributes?.displayName ?? ""
                shelves.append(Shelf(
                    id: "rec-\(index)-\(recommendation.id)",
                    title: title.isEmpty ? "Made for You" : title,
                    items: items
                ))
            }
        }

        if let page = await recentlyAdded, !page.data.isEmpty {
            shelves.append(Shelf(id: "added", title: "Recently Added", items: page.data))
        }

        return shelves
    }

    // MARK: - Library

    /// Follows `next` links for up to `maxPages` pages (100 items each).
    public func library(_ section: LibrarySection, maxPages: Int = 5) async throws -> [AMResource] {
        try await collect(path: section.path, maxPages: maxPages)
    }

    /// The newest items in the library, for the Library tab's top shelf.
    public func recentlyAdded(limit: Int = 12) async -> [AMResource] {
        (try? await client.amapi("/v1/me/library/recently-added?limit=\(limit)"))?.data ?? []
    }

    // MARK: - New & Radio

    /// The New tab: new releases when the catalog offers them, then charts.
    public func newShelves(limit: Int = 10) async -> [Shelf] {
        let storefront = await storefront()
        async let releases = try? client.amapi("/v1/catalog/\(storefront)/new-releases?limit=15")
        async let charts = chartData(storefront: storefront, limit: limit)

        var shelves: [Shelf] = []
        if let page = await releases, !page.data.isEmpty {
            shelves.append(Shelf(id: "new-releases", title: "New Releases", items: page.data))
        }
        if let data = await charts {
            shelves.append(contentsOf: ChartsParser.shelves(from: data))
        }
        return shelves
    }

    private func chartData(storefront: String, limit: Int) async -> Data? {
        try? await client.amapiData("/v1/catalog/\(storefront)/charts?types=albums,playlists,songs&limit=\(limit)")
    }

    /// Apple Music radio stations, for the Radio tab.
    public func radioStations(limit: Int = 20) async -> [AMResource] {
        let storefront = await storefront()
        guard let page = try? await client.amapi("/v1/catalog/\(storefront)/stations?limit=\(limit)") else {
            return []
        }
        return page.data
    }

    func collect(path: String, maxPages: Int) async throws -> [AMResource] {
        var items: [AMResource] = []
        var nextPath: String? = path
        var pages = 0
        while let current = nextPath, pages < maxPages {
            let page = try await client.amapi(current)
            items.append(contentsOf: page.data)
            nextPath = page.next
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
        guard let base = await href(for: resource) else { return [] }
        let suffix = resource.kind == .artist ? "albums" : "tracks"
        return try await collect(path: "\(base)/\(suffix)?limit=100", maxPages: 4)
    }

    /// The API path of a resource, built from its type and id if it has no `href`.
    public func href(for resource: AMResource) async -> String? {
        if let href = resource.href, !href.isEmpty { return href }
        guard let type = resource.type else { return nil }
        if type.hasPrefix("library-") {
            return "/v1/me/library/\(type.dropFirst("library-".count))/\(resource.id)"
        }
        let storefront = await storefront()
        return "/v1/catalog/\(storefront)/\(type)/\(resource.id)"
    }

    // MARK: - Lyrics

    /// Word-synced lyrics when the song has them, otherwise line-synced.
    public func lyrics(forSongID id: String) async -> Lyrics? {
        let storefront = await storefront()
        for kind in ["syllable-lyrics", "lyrics"] {
            guard let page = try? await client.amapi("/v1/catalog/\(storefront)/songs/\(id)/\(kind)"),
                  let ttml = page.data.first?.attributes?.ttml,
                  let lyrics = TTMLParser.parse(ttml)
            else { continue }
            return lyrics
        }
        return nil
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
