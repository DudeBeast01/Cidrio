import Foundation

public struct PlayParams: Decodable, Hashable, Sendable {
    public var id: String?
    public var kind: String?
    public var catalogId: String?

    public init(id: String? = nil, kind: String? = nil, catalogId: String? = nil) {
        self.id = id
        self.kind = kind
        self.catalogId = catalogId
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, catalogId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.lenientString(.id)
        kind = c.lenient(String.self, .kind)
        catalogId = c.lenientString(.catalogId)
    }
}

/// The attributes of a song, album, playlist or artist, plus the live playback
/// fields Cider adds to the "now playing" item. Everything is optional because
/// the same shape is used for very different resources.
public struct MediaAttributes: Decodable, Hashable, Sendable {
    public var name: String?
    public var artistName: String?
    public var albumName: String?
    public var curatorName: String?
    public var artwork: Artwork?
    public var durationInMillis: Int?
    public var trackNumber: Int?
    public var genreNames: [String]?
    public var releaseDate: String?
    /// "℗ 2010 Sony Music Entertainment", shown at the foot of album pages.
    public var copyright: String?
    public var playParams: PlayParams?
    public var hasLyrics: Bool?
    public var audioTraits: [String]?
    public var titleForDisplay: String?
    public var ttml: String?

    // Live playback state (only present on the now-playing item).
    public var currentPlaybackTime: Double?
    public var inFavorites: Bool?
    public var inLibrary: Bool?

    public init(
        name: String? = nil,
        artistName: String? = nil,
        albumName: String? = nil,
        curatorName: String? = nil,
        artwork: Artwork? = nil,
        durationInMillis: Int? = nil,
        trackNumber: Int? = nil,
        genreNames: [String]? = nil,
        releaseDate: String? = nil,
        copyright: String? = nil,
        playParams: PlayParams? = nil,
        hasLyrics: Bool? = nil,
        audioTraits: [String]? = nil,
        titleForDisplay: String? = nil,
        ttml: String? = nil,
        currentPlaybackTime: Double? = nil,
        inFavorites: Bool? = nil,
        inLibrary: Bool? = nil
    ) {
        self.name = name
        self.artistName = artistName
        self.albumName = albumName
        self.curatorName = curatorName
        self.artwork = artwork
        self.durationInMillis = durationInMillis
        self.trackNumber = trackNumber
        self.genreNames = genreNames
        self.releaseDate = releaseDate
        self.copyright = copyright
        self.playParams = playParams
        self.hasLyrics = hasLyrics
        self.audioTraits = audioTraits
        self.titleForDisplay = titleForDisplay
        self.ttml = ttml
        self.currentPlaybackTime = currentPlaybackTime
        self.inFavorites = inFavorites
        self.inLibrary = inLibrary
    }

    private enum CodingKeys: String, CodingKey {
        case name, artistName, albumName, curatorName, artwork
        case durationInMillis, trackNumber, genreNames, releaseDate, copyright
        case playParams, hasLyrics, audioTraits, title, ttml
        case currentPlaybackTime, inFavorites, inLibrary
    }

    private enum TitleKeys: String, CodingKey {
        case stringForDisplay
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.lenient(String.self, .name)
        artistName = c.lenient(String.self, .artistName)
        albumName = c.lenient(String.self, .albumName)
        curatorName = c.lenient(String.self, .curatorName)
        artwork = c.lenient(Artwork.self, .artwork)
        durationInMillis = c.lenientInt(.durationInMillis)
        trackNumber = c.lenientInt(.trackNumber)
        genreNames = c.lenient([String].self, .genreNames)
        releaseDate = c.lenient(String.self, .releaseDate)
        copyright = c.lenient(String.self, .copyright)
        playParams = c.lenient(PlayParams.self, .playParams)
        hasLyrics = c.lenientBool(.hasLyrics)
        audioTraits = c.lenient([String].self, .audioTraits)
        ttml = c.lenient(String.self, .ttml)
        currentPlaybackTime = c.lenientDouble(.currentPlaybackTime)
        inFavorites = c.lenientBool(.inFavorites)
        inLibrary = c.lenientBool(.inLibrary)

        // Recommendations carry `title: { stringForDisplay: "..." }`; some
        // payloads use a plain string instead.
        if let nested = try? c.nestedContainer(keyedBy: TitleKeys.self, forKey: .title) {
            titleForDisplay = nested.lenient(String.self, .stringForDisplay)
        } else {
            titleForDisplay = c.lenient(String.self, .title)
        }
    }

    public var displayName: String {
        name ?? titleForDisplay ?? ""
    }

    public var duration: Double? {
        durationInMillis.map { Double($0) / 1000 }
    }

    /// "Dolby Atmos", "Hi-Res Lossless" or "Lossless" when the song offers it.
    public var qualityBadge: String? {
        let traits = Set((audioTraits ?? []).map { $0.lowercased() })
        if traits.contains("atmos") { return "Dolby Atmos" }
        if traits.contains("hi-res-lossless") { return "Hi-Res Lossless" }
        if traits.contains("lossless") { return "Lossless" }
        return nil
    }

    /// The identifier used to look a song up in the Apple Music catalog.
    public var catalogSongID: String? {
        if let catalog = playParams?.catalogId, !catalog.isEmpty { return catalog }
        guard let id = playParams?.id, !id.isEmpty else { return nil }
        // Library ids look like "i.AbCd123" and can't be used for catalog lookups.
        if id.hasPrefix("i.") || id.hasPrefix("l.") || id.hasPrefix("p.") { return nil }
        return id
    }
}

public enum ResourceKind: Sendable {
    case song, album, playlist, artist, station, musicVideo, other
}

/// One Apple Music API resource (a song in a queue, an album on the Home
/// screen, a search hit...).
public struct AMResource: Decodable, Hashable, Identifiable, Sendable {
    public var id: String
    public var type: String?
    public var href: String?
    public var attributes: MediaAttributes?
    /// `relationships.contents.data` (used by personal recommendations).
    public var contents: [AMResource]?
    /// `relationships.tracks.data`, when the API includes it inline.
    public var tracks: [AMResource]?
    /// `relationships.catalog.data`: the catalog version of a library item.
    public var catalog: [AMResource]?

    public init(
        id: String,
        type: String? = nil,
        href: String? = nil,
        attributes: MediaAttributes? = nil,
        contents: [AMResource]? = nil,
        tracks: [AMResource]? = nil,
        catalog: [AMResource]? = nil
    ) {
        self.id = id
        self.type = type
        self.href = href
        self.attributes = attributes
        self.contents = contents
        self.tracks = tracks
        self.catalog = catalog
    }

    private enum CodingKeys: String, CodingKey {
        case id, type, href, attributes, relationships
    }

    private enum RelationshipKeys: String, CodingKey {
        case contents, tracks, catalog
    }

    private struct RelationshipData: Decodable {
        var data: [Lossy<AMResource>]?
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.lenientString(.id) ?? UUID().uuidString
        type = c.lenient(String.self, .type)
        href = c.lenient(String.self, .href)
        attributes = c.lenient(MediaAttributes.self, .attributes)
        if let rel = try? c.nestedContainer(keyedBy: RelationshipKeys.self, forKey: .relationships) {
            contents = rel.lenient(RelationshipData.self, .contents)?.data?.compactMap { $0.value }
            tracks = rel.lenient(RelationshipData.self, .tracks)?.data?.compactMap { $0.value }
            catalog = rel.lenient(RelationshipData.self, .catalog)?.data?.compactMap { $0.value }
        }
    }

    public var kind: ResourceKind {
        let t = (type ?? attributes?.playParams?.kind ?? "").lowercased()
        if t.contains("song") { return .song }
        if t.contains("album") { return .album }
        if t.contains("playlist") { return .playlist }
        if t.contains("artist") { return .artist }
        if t.contains("station") { return .station }
        if t.contains("music-video") { return .musicVideo }
        return .other
    }

    public var title: String {
        attributes?.displayName ?? ""
    }

    public var subtitle: String {
        switch kind {
        case .song, .album, .musicVideo:
            return attributes?.artistName ?? ""
        case .playlist:
            return attributes?.curatorName ?? ""
        case .artist:
            return "Artist"
        case .station:
            return "Station"
        case .other:
            return attributes?.curatorName ?? attributes?.artistName ?? ""
        }
    }
}

/// A page of results from the Apple Music API.
public struct AMPage: Decodable, Sendable {
    public var data: [AMResource]
    public var next: String?
    public var results: AMSearchResults?

    private enum CodingKeys: String, CodingKey {
        case data, next, results
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let lossy = c.lenient([Lossy<AMResource>].self, .data) ?? []
        data = lossy.compactMap { $0.value }
        next = c.lenient(String.self, .next)
        results = c.lenient(AMSearchResults.self, .results)
    }
}

public struct AMSearchResults: Decodable, Sendable {
    public var songs: [AMResource]
    public var albums: [AMResource]
    public var artists: [AMResource]
    public var playlists: [AMResource]

    private enum CodingKeys: String, CodingKey {
        case songs, albums, artists, playlists
    }

    private struct Bucket: Decodable {
        var data: [Lossy<AMResource>]?
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func items(_ key: CodingKeys) -> [AMResource] {
            c.lenient(Bucket.self, key)?.data?.compactMap { $0.value } ?? []
        }
        songs = items(.songs)
        albums = items(.albums)
        artists = items(.artists)
        playlists = items(.playlists)
    }

    public var isEmpty: Bool {
        songs.isEmpty && albums.isEmpty && artists.isEmpty && playlists.isEmpty
    }
}

/// Cider wraps Apple Music API responses in an envelope whose depth has varied
/// between versions (`{data: [...]}` or `{data: {data: [...]}}`). This finds
/// the real payload.
public enum AMAPIDecoding {
    public static func page(from data: Data) throws -> AMPage {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw CiderError.decoding("The response wasn't valid JSON.")
        }
        guard let root = object as? [String: Any] else {
            throw CiderError.decoding("The response had an unexpected shape.")
        }
        let payload = unwrap(root, depth: 0)
        do {
            let bytes = try JSONSerialization.data(withJSONObject: payload)
            return try JSONDecoder().decode(AMPage.self, from: bytes)
        } catch {
            throw CiderError.decoding("Couldn't read the Apple Music response.")
        }
    }

    static func unwrap(_ dict: [String: Any], depth: Int) -> [String: Any] {
        if dict["results"] is [String: Any] { return dict }
        if dict["data"] is [Any] { return dict }
        if depth < 3, let inner = dict["data"] as? [String: Any] {
            return unwrap(inner, depth: depth + 1)
        }
        return dict
    }
}
