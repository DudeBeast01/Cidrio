import AppIntents
import Foundation
import MediaIntents
import CidrioKit

// Siri AI on iOS 27: "Play Blinding Lights on Cidrio" or "Play something chill
// on Cidrio". Siri asks `SiriSongQuery` what matches, then runs
// `SiriPlayAudioIntent`. Older iPhones never see any of this.

/// Songs handed to Siri, kept so they can be looked up again, plus the songs
/// to queue after the one Siri plays.
@available(iOS 27.0, *)
enum SiriCatalog {
    private static let songsKey = "cidrio.siri.songs"
    private static let nextKey = "cidrio.siri.next"

    static func remember(_ first: SiriSong, then rest: [AMResource]) {
        let record = [first.id, first.title, first.artistName, first.albumTitle ?? ""]
        var records = (UserDefaults.standard.array(forKey: songsKey) as? [[String]]) ?? []
        records.removeAll { $0.first == first.id }
        records.append(record)
        UserDefaults.standard.set(Array(records.suffix(50)), forKey: songsKey)
        UserDefaults.standard.set([first.id] + rest.map(\.id), forKey: nextKey)
    }

    static func songs(_ ids: [String]) -> [SiriSong] {
        let records = (UserDefaults.standard.array(forKey: songsKey) as? [[String]]) ?? []
        return records
            .filter { $0.count == 4 && ids.contains($0[0]) }
            .map { SiriSong(id: $0[0], title: $0[1], artist: $0[2], album: $0[3]) }
    }

    static func following(_ id: String) -> [String] {
        let ids = UserDefaults.standard.stringArray(forKey: nextKey) ?? []
        return ids.first == id ? Array(ids.dropFirst()) : []
    }
}

// MARK: - What Siri can be told about

@available(iOS 27.0, *)
@AppEntity(schema: .audio.artist)
struct SiriArtist {
    static let defaultQuery = SiriArtistQuery()

    let id: String
    var name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    init(name: String) {
        id = name
        self.name = name
    }
}

@available(iOS 27.0, *)
struct SiriArtistQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [SiriArtist] {
        identifiers.map { SiriArtist(name: $0) }
    }
}

@available(iOS 27.0, *)
@AppEntity(schema: .audio.album)
struct SiriAlbum {
    static let defaultQuery = SiriAlbumQuery()

    let id: String
    var title: String
    var artistName: String
    var artists: [SiriArtist]
    var universalProductCode: String?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(artistName)")
    }

    init(title: String, artist: String) {
        id = title + "|" + artist
        self.title = title
        artistName = artist
        artists = [SiriArtist(name: artist)]
        universalProductCode = nil
    }
}

@available(iOS 27.0, *)
struct SiriAlbumQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [SiriAlbum] {
        identifiers.map { id in
            let parts = id.split(separator: "|", maxSplits: 1).map(String.init)
            return SiriAlbum(title: parts.first ?? "", artist: parts.count > 1 ? parts[1] : "")
        }
    }
}

@available(iOS 27.0, *)
@AppEntity(schema: .audio.song)
struct SiriSong {
    static let defaultQuery = SiriSongQuery()

    let id: String
    var title: String
    var artistName: String
    var composerName: String?
    var albumTitle: String?
    var artists: [SiriArtist]
    var album: SiriAlbum?
    var composers: [SiriArtist]
    var internationalStandardRecordingCode: String?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(artistName)")
    }

    init(id: String, title: String, artist: String, album albumName: String) {
        self.id = id
        self.title = title
        artistName = artist
        composerName = nil
        albumTitle = albumName.isEmpty ? nil : albumName
        artists = [SiriArtist(name: artist)]
        album = albumName.isEmpty ? nil : SiriAlbum(title: albumName, artist: artist)
        composers = []
        internationalStandardRecordingCode = nil
    }

    init(_ song: AMResource) {
        self.init(
            id: song.id,
            title: song.attributes?.displayName ?? "",
            artist: song.attributes?.artistName ?? "",
            album: song.attributes?.albumName ?? ""
        )
    }
}

@available(iOS 27.0, *)
struct SiriSongQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [SiriSong] {
        SiriCatalog.songs(identifiers)
    }
}

@available(iOS 27.0, *)
extension SiriSongQuery: IntentValueQuery {
    /// A named song or artist is searched for. Anything vaguer, such as a
    /// mood, goes to the DJ.
    func values(for audioSearch: AudioSearch) async throws -> [SiriSong] {
        let client = try RemoteControl.client()
        var words = ""
        switch audioSearch.criteria {
        case .searchQuery(let query): words = "\(query)"
        default: break
        }

        let music = AppleMusicService(client: client)
        var songs: [AMResource] = []
        if !words.isEmpty {
            let found = try await music.search(words).songs
            let asked = words.lowercased()
            let named = found.first.map { song in
                let title = (song.attributes?.name ?? "").lowercased()
                let artist = (song.attributes?.artistName ?? "").lowercased()
                return (!title.isEmpty && asked.contains(title)) || (!artist.isEmpty && asked.contains(artist))
            } ?? false
            if named { songs = Array(found.prefix(8)) }
        }

        if !songs.isEmpty { await AIPicks.shared.unmark(songs) }
        if songs.isEmpty {
            let request = words.isEmpty ? "A good mix of popular songs for right now" : words
            let source = DJSource.current
            if source.isReady {
                songs = try await DJ.songs(for: request, count: 8, from: source, client: client)
                await AIPicks.shared.mark(songs)
            }
            if songs.isEmpty { songs = Array(try await music.search(request).songs.prefix(8)) }
        }

        guard let first = songs.first else { return [] }
        let song = SiriSong(first)
        SiriCatalog.remember(song, then: Array(songs.dropFirst()))
        return [song]
    }
}

// MARK: - Playing

@available(iOS 27.0, *)
@UnionValue
enum SiriAudioItem {
    case song(SiriSong)
}

@available(iOS 27.0, *)
@AppEnum(schema: .audio.playbackAttributes)
enum SiriPlaybackAttribute: String {
    case shuffle
    case `repeat`

    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .shuffle: "Shuffle",
        .`repeat`: "Repeat"
    ]
}

@available(iOS 27.0, *)
@AppEnum(schema: .audio.queueInsertionLocation)
enum SiriQueueLocation: String {
    case next
    case tail

    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .next: "Play Next",
        .tail: "Play Last"
    ]
}

/// The schema asks for this type; Cidrio doesn't prepare queues in advance.
@available(iOS 27.0, *)
@AppEntity(schema: .audio.warmupAudioQueueResult)
struct SiriWarmupResult {
    static let defaultQuery = SiriWarmupQuery()

    let id: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "Queue")
    }
}

@available(iOS 27.0, *)
struct SiriWarmupQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [SiriWarmupResult] { [] }
    func entities(matching string: String) async throws -> [SiriWarmupResult] { [] }
}

@available(iOS 27.0, *)
@AppIntent(schema: .audio.playAudio)
struct SiriPlayAudioIntent: AudioStartingIntent {
    var audioEntity: SiriAudioItem
    var playbackAttributes: Set<SiriPlaybackAttribute>
    var warmupAudioQueueResult: SiriWarmupResult?
    var queueLocation: SiriQueueLocation?

    func perform() async throws -> some IntentResult {
        let client = try RemoteControl.client()
        switch audioEntity {
        case .song(let song):
            switch queueLocation {
            case .next:
                try await client.playNext(type: "songs", id: song.id)
            case .tail:
                try await client.playLater(type: "songs", id: song.id)
            default:
                try await client.playItem(type: "songs", id: song.id)
                for id in SiriCatalog.following(song.id) {
                    try await client.playLater(type: "songs", id: id)
                }
            }
        }
        if playbackAttributes.contains(.shuffle), try await client.shuffleMode() == 0 {
            try await client.toggleShuffle()
        }
        return .result()
    }
}
