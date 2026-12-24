import Foundation
import Observation
import CidrioKit

/// Remembers which songs the AI DJ put on, so the queue and players can mark
/// them. Choosing a song yourself takes its mark off again.
@MainActor
@Observable
final class AIPicks {
    static let shared = AIPicks()

    private static let storageKey = "cidrio.ai.picks"
    private var keys: [String]
    private var lookup: Set<String>

    private init() {
        let saved = UserDefaults.standard.stringArray(forKey: Self.storageKey) ?? []
        keys = saved
        lookup = Set(saved)
    }

    /// The queue doesn't always use the same id as a search result, so a song
    /// is also known by its name and artist.
    private func names(id: String?, _ attributes: MediaAttributes?) -> [String] {
        var result = [id, attributes?.playParams?.id, attributes?.playParams?.catalogId]
            .compactMap { $0 }.filter { !$0.isEmpty }
        if let name = attributes?.name, let artist = attributes?.artistName {
            result.append("\(name)|\(artist)".lowercased())
        }
        return result
    }

    func mark(_ songs: [AMResource]) {
        let added = songs.flatMap { names(id: $0.id, $0.attributes) }
        let fresh = Set(added)
        keys.removeAll { fresh.contains($0) }
        keys.append(contentsOf: added)
        keys = Array(keys.suffix(600))
        save()
    }

    func unmark(_ songs: [AMResource]) {
        let gone = Set(songs.flatMap { names(id: $0.id, $0.attributes) })
        guard !lookup.isDisjoint(with: gone) else { return }
        keys.removeAll { gone.contains($0) }
        save()
    }

    func contains(_ song: AMResource) -> Bool {
        names(id: song.id, song.attributes).contains { lookup.contains($0) }
    }

    func contains(_ playing: MediaAttributes?) -> Bool {
        names(id: nil, playing).contains { lookup.contains($0) }
    }

    private func save() {
        lookup = Set(keys)
        UserDefaults.standard.set(keys, forKey: Self.storageKey)
    }
}
