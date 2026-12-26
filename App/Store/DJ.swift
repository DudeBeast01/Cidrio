import Foundation
import FoundationModels
import CidrioKit

/// Who picks the songs: the free model on this iPhone, or a service the
/// person has their own key for.
enum DJSource: String, CaseIterable, Identifiable {
    case apple, claude, openai, gemini

    var id: String { rawValue }
    var provider: AIProvider? { AIProvider(rawValue: rawValue) }
    var title: String { provider?.title ?? "Apple" }

    /// True only on iPhones with Apple Intelligence switched on and ready.
    static var onDeviceAvailable: Bool { SystemLanguageModel.default.isAvailable }

    /// The on-device choice is hidden where it can't run.
    static var choices: [DJSource] {
        allCases.filter { $0 != .apple || onDeviceAvailable }
    }

    /// The saved choice, or the free one when nothing has been chosen.
    static var current: DJSource {
        let saved = UserDefaults.standard.string(forKey: "cidrio.ai.provider") ?? ""
        if let source = DJSource(rawValue: saved), choices.contains(source) { return source }
        return onDeviceAvailable ? .apple : .claude
    }

    var isReady: Bool {
        guard let provider else { return Self.onDeviceAvailable }
        return !AIVault.key(for: provider).isEmpty
    }
}

@Generable
struct DJSong {
    var title: String
    var artist: String
}

@Generable
struct DJPlan {
    @Guide(description: "Real, well-known released songs that fit the request, in listening order")
    var songs: [DJSong]
    @Guide(description: "Three short music searches that fit the request, such as a genre, era or artist")
    var searches: [String]
}

/// What the DJ suggested, before the songs are found in Apple Music.
struct DJIdeas {
    var songs: [SongIdea]
    /// Fill-in searches for when too few suggestions turn out to exist.
    var searches: [String]
}

enum DJ {
    static func ideas(for request: String, count: Int, from source: DJSource) async throws -> DJIdeas {
        if let provider = source.provider {
            guard let client = AIVault.client(for: provider) else { throw AIError.badKey("No key is saved.") }
            return DJIdeas(songs: try await client.pickSongs(for: request, count: count), searches: [])
        }
        let session = LanguageModelSession(instructions: """
            You are a music DJ. Suggest only songs you are sure really exist, \
            with the correct artist. Prefer well-known songs.
            """)
        let plan = try await session.respond(
            to: "Pick \(count) songs for this request: \(request)",
            generating: DJPlan.self
        ).content
        return DJIdeas(
            songs: plan.songs.prefix(count).map { SongIdea(title: $0.title, artist: $0.artist) },
            searches: plan.searches
        )
    }

    /// Adds search results until there are enough songs. The small on-device
    /// model sometimes names songs that don't exist; this covers the gap.
    static func topUp(
        _ songs: [AMResource],
        with searches: [String],
        to count: Int,
        music: AppleMusicService
    ) async -> [AMResource] {
        var result = songs
        var seen = Set(songs.map(\.id))
        for term in searches.prefix(3) where result.count < count {
            guard let found = try? await music.search(term) else { continue }
            let share = max(2, (count - songs.count) / 3)
            for song in found.songs.filter({ !seen.contains($0.id) }).prefix(share) where result.count < count {
                result.append(song)
                seen.insert(song.id)
            }
        }
        return result
    }

    /// Ideas turned into real songs, for Siri and Shortcuts.
    static func songs(
        for request: String,
        count: Int,
        from source: DJSource,
        client: CiderClient
    ) async throws -> [AMResource] {
        let ideas = try await ideas(for: request, count: count, from: source)
        let music = AppleMusicService(client: client)
        var songs: [AMResource] = []
        for idea in ideas.songs {
            guard let results = try? await music.search("\(idea.title) \(idea.artist)"),
                  let song = SongMatcher.best(for: idea, in: results.songs),
                  !songs.contains(where: { $0.id == song.id })
            else { continue }
            songs.append(song)
        }
        return await topUp(songs, with: ideas.searches, to: count, music: music)
    }
}
