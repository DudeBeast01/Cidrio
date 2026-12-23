import AppIntents
import Foundation
import CidrioKit

/// Controls the last-used computer without opening the app, so the actions
/// work from Shortcuts, Spotlight and Siri.
enum RemoteError: Error, CustomLocalizedStringResourceConvertible {
    case noDevice
    case nothingFound
    case noKey

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noDevice: "Set up a computer in Cidrio first."
        case .nothingFound: "I couldn't find that in Apple Music."
        case .noKey: "Add an AI key in Cidrio first."
        }
    }
}

enum RemoteControl {
    static func client() throws -> CiderClient {
        guard
            let id = DeviceVault.activeID,
            let endpoint = DeviceVault.loadDevices().first(where: { $0.id == id })
        else { throw RemoteError.noDevice }
        return CiderClient(endpoint: endpoint, token: DeviceVault.token(for: id))
    }
}

struct PlayPauseIntent: AppIntent {
    static var title: LocalizedStringResource = "Play or Pause"
    static var description = IntentDescription("Toggles playback on your computer.")

    func perform() async throws -> some IntentResult {
        try await RemoteControl.client().playPause()
        return .result()
    }
}

struct NextTrackIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Track"

    func perform() async throws -> some IntentResult {
        try await RemoteControl.client().next()
        return .result()
    }
}

struct PreviousTrackIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous Track"

    func perform() async throws -> some IntentResult {
        try await RemoteControl.client().previous()
        return .result()
    }
}

// MARK: - Reading

struct WhatsPlayingIntent: AppIntent {
    static var title: LocalizedStringResource = "What's Playing"
    static var description = IntentDescription("Says which song is playing on your computer.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let client = try RemoteControl.client()
        guard let song = try await client.nowPlaying() else {
            return .result(value: "", dialog: "Nothing is playing.")
        }
        var text = song.displayName
        if let artist = song.artistName, !artist.isEmpty { text += " by \(artist)" }
        let playing = try await client.isPlaying() ?? true
        let sentence = playing ? "\(text) is playing." : "\(text) is paused."
        return .result(value: text, dialog: "\(sentence)")
    }
}

// MARK: - Choosing music

extension RemoteControl {
    /// The first Apple Music match for some words, songs before anything else.
    static func find(_ words: String, with client: CiderClient) async throws -> AMResource {
        let results = try await AppleMusicService(client: client).search(words)
        guard let match = results.songs.first ?? results.albums.first
            ?? results.playlists.first
        else { throw RemoteError.nothingFound }
        return match
    }

    static func spoken(_ resource: AMResource) -> String {
        let name = resource.attributes?.displayName ?? "that"
        guard let artist = resource.attributes?.artistName, !artist.isEmpty else { return name }
        return "\(name) by \(artist)"
    }
}

struct PlayMusicIntent: AppIntent {
    static var title: LocalizedStringResource = "Play Music"
    static var description = IntentDescription("Finds a song, album or playlist and plays it on your computer.")

    @Parameter(title: "Music", requestValueDialog: "What would you like to play?")
    var words: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let client = try RemoteControl.client()
        let match = try await RemoteControl.find(words, with: client)
        if let href = match.href, !href.isEmpty {
            try await client.playItem(href: href)
        } else {
            try await client.playItem(type: match.type ?? "songs", id: match.id)
        }
        return .result(dialog: "Playing \(RemoteControl.spoken(match)).")
    }
}

struct QueueMusicIntent: AppIntent {
    static var title: LocalizedStringResource = "Add to Queue"
    static var description = IntentDescription("Finds a song or album and adds it to the end of the queue.")

    @Parameter(title: "Music", requestValueDialog: "What should I add to the queue?")
    var words: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let client = try RemoteControl.client()
        let match = try await RemoteControl.find(words, with: client)
        try await client.playLater(type: match.type ?? "songs", id: match.id)
        return .result(dialog: "Added \(RemoteControl.spoken(match)) to the queue.")
    }
}

struct AskDJIntent: AppIntent {
    static var title: LocalizedStringResource = "Ask the AI DJ"
    static var description = IntentDescription("Your chosen AI picks songs and Cidrio plays them.")

    @Parameter(title: "Request", requestValueDialog: "What are you in the mood for?")
    var request: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let client = try RemoteControl.client()
        let chosen = UserDefaults.standard.string(forKey: "cidrio.ai.provider") ?? ""
        let provider = AIProvider(rawValue: chosen) ?? .claude
        guard let ai = AIVault.client(for: provider) else { throw RemoteError.noKey }

        // A short list, so Siri isn't kept waiting too long.
        let ideas = try await ai.pickSongs(for: request, count: 8)
        let music = AppleMusicService(client: client)
        var songs: [AMResource] = []
        for idea in ideas {
            let results = try await music.search("\(idea.title) \(idea.artist)")
            if let song = SongMatcher.best(for: idea, in: results.songs) { songs.append(song) }
        }
        guard let first = songs.first else { throw RemoteError.nothingFound }

        if let href = first.href, !href.isEmpty {
            try await client.playItem(href: href)
        } else {
            try await client.playItem(type: first.type ?? "songs", id: first.id)
        }
        for song in songs.dropFirst() {
            try await client.playLater(type: song.type ?? "songs", id: song.id)
        }
        return .result(dialog: "Playing \(songs.count) songs from \(provider.title).")
    }
}

// MARK: - Settings

struct ShuffleIntent: AppIntent {
    static var title: LocalizedStringResource = "Turn Shuffle On or Off"

    func perform() async throws -> some IntentResult {
        try await RemoteControl.client().toggleShuffle()
        return .result()
    }
}

struct LikeSongIntent: AppIntent {
    static var title: LocalizedStringResource = "Favourite This Song"

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await RemoteControl.client().setRating(1)
        return .result(dialog: "Added to your favourites.")
    }
}

struct SetVolumeIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Volume"

    @Parameter(title: "Percent", inclusiveRange: (0, 100), requestValueDialog: "What volume, from 0 to 100?")
    var percent: Int

    func perform() async throws -> some IntentResult {
        try await RemoteControl.client().setVolume(Double(percent) / 100)
        return .result()
    }
}

struct CidrioShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PlayPauseIntent(),
            phrases: ["Play or pause with \(.applicationName)"],
            shortTitle: "Play / Pause",
            systemImageName: "playpause.fill"
        )
        AppShortcut(
            intent: NextTrackIntent(),
            phrases: ["Next track with \(.applicationName)"],
            shortTitle: "Next Track",
            systemImageName: "forward.fill"
        )
        AppShortcut(
            intent: PreviousTrackIntent(),
            phrases: ["Previous track with \(.applicationName)"],
            shortTitle: "Previous Track",
            systemImageName: "backward.fill"
        )
        AppShortcut(
            intent: WhatsPlayingIntent(),
            phrases: ["What's playing on \(.applicationName)", "What song is on \(.applicationName)"],
            shortTitle: "What's Playing",
            systemImageName: "music.note"
        )
        AppShortcut(
            intent: PlayMusicIntent(),
            phrases: ["Play something with \(.applicationName)", "Play music on \(.applicationName)"],
            shortTitle: "Play Music",
            systemImageName: "play.circle"
        )
        AppShortcut(
            intent: QueueMusicIntent(),
            phrases: ["Add to the queue with \(.applicationName)"],
            shortTitle: "Add to Queue",
            systemImageName: "text.append"
        )
        AppShortcut(
            intent: AskDJIntent(),
            phrases: ["Ask the DJ on \(.applicationName)"],
            shortTitle: "AI DJ",
            systemImageName: "sparkles"
        )
        AppShortcut(
            intent: ShuffleIntent(),
            phrases: ["Shuffle with \(.applicationName)"],
            shortTitle: "Shuffle",
            systemImageName: "shuffle"
        )
        AppShortcut(
            intent: LikeSongIntent(),
            phrases: ["Favourite this song with \(.applicationName)", "I like this song on \(.applicationName)"],
            shortTitle: "Favourite",
            systemImageName: "star.fill"
        )
        AppShortcut(
            intent: SetVolumeIntent(),
            phrases: ["Set the volume with \(.applicationName)"],
            shortTitle: "Volume",
            systemImageName: "speaker.wave.2.fill"
        )
    }
}
