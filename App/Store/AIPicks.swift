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
        send(add: added, remove: [])
    }

    func unmark(_ songs: [AMResource]) {
        let gone = Set(songs.flatMap { names(id: $0.id, $0.attributes) })
        guard !lookup.isDisjoint(with: gone) else { return }
        keys.removeAll { gone.contains($0) }
        save()
        send(add: [], remove: Array(gone))
    }

    func contains(_ song: AMResource) -> Bool {
        names(id: song.id, song.attributes).contains { lookup.contains($0) }
    }

    func contains(_ playing: MediaAttributes?) -> Bool {
        names(id: nil, playing).contains { lookup.contains($0) }
    }

    // MARK: - Sharing marks with Cider

    /// The code from the Cidrio helper on the computer. Empty turns sharing off.
    var syncCode: String = UserDefaults.standard.string(forKey: "cidrio.sync.code") ?? "" {
        didSet {
            UserDefaults.standard.set(syncCode, forKey: "cidrio.sync.code")
            revision = 0
            // Hand over what this phone already knows.
            if syncCode.count == 6 { send(add: keys, remove: []) }
        }
    }

    enum SyncState: Equatable { case off, unreachable, wrongCode, noPlugin, connected }
    private(set) var syncState = SyncState.off

    private var revision = 0
    private var waiting: [(add: [String], remove: [String])] = []

    private struct Shared: Decodable {
        var revision: Int
        var plugin: Bool
        var marks: [String]?
        var job: Job?
    }

    /// Songs Cider's DJ wants Apple's model on this iPhone to pick.
    private struct Job: Decodable {
        var id: Int
        var request: String
        var count: Int
    }

    private struct Answer: Encodable {
        struct Song: Encodable { var title: String; var artist: String }
        var id: Int
        var songs: [Song]
        var searches: [String]
        var error: String?
    }

    private func answer(_ job: Job) async {
        var answer = Answer(id: job.id, songs: [], searches: [])
        do {
            let ideas = try await DJ.ideas(for: job.request, count: job.count, from: .apple)
            answer.songs = ideas.songs.map { .init(title: $0.title, artist: $0.artist) }
            answer.searches = ideas.searches
        } catch {
            answer.error = error.localizedDescription
        }
        guard var post = request("/answer") else { return }
        post.httpMethod = "POST"
        post.httpBody = try? JSONEncoder().encode(answer)
        _ = try? await URLSession.shared.data(for: post)
    }

    private func send(add: [String], remove: [String]) {
        guard syncCode.count == 6 else { return }
        waiting.append((add, remove))
        Task { await exchange() }
    }

    private func request(_ path: String) -> URLRequest? {
        guard let id = DeviceVault.activeID,
              let computer = DeviceVault.loadDevices().first(where: { $0.id == id })
        else { return nil }
        var parts = URLComponents()
        parts.scheme = "http"
        parts.host = computer.host
        parts.port = 10790
        guard let base = parts.url, let url = URL(string: path, relativeTo: base) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 6)
        request.setValue(syncCode, forHTTPHeaderField: "X-Cidrio-Code")
        return request
    }

    private func exchange() async {
        guard syncCode.count == 6 else { syncState = .off; return }
        do {
            while let change = waiting.first {
                guard var post = request("/marks") else { return }
                post.httpMethod = "POST"
                post.httpBody = try JSONEncoder().encode(["add": change.add, "remove": change.remove])
                let (_, response) = try await URLSession.shared.data(for: post)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { syncState = .wrongCode; return }
                if !waiting.isEmpty { waiting.removeFirst() }
            }
            let apple = DJSource.onDeviceAvailable ? 1 : 0
            guard let fetch = request("/marks?since=\(revision)&apple=\(apple)") else { return }
            let (data, response) = try await URLSession.shared.data(for: fetch)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { syncState = .wrongCode; return }
            let shared = try JSONDecoder().decode(Shared.self, from: data)
            syncState = shared.plugin ? .connected : .noPlugin
            // Answered on the side, so marks keep syncing meanwhile.
            if let job = shared.job { Task { await answer(job) } }
            // Only take the list when nothing newer is still waiting to be sent.
            if let marks = shared.marks, waiting.isEmpty {
                revision = shared.revision
                if marks != keys {
                    keys = marks
                    save()
                }
            }
        } catch {
            syncState = .unreachable
        }
    }

    /// Runs while the app is open, picking up marks made in Cider.
    func keepInSync() async {
        while !Task.isCancelled {
            await exchange()
            try? await Task.sleep(for: .seconds(4))
        }
    }

    private func save() {
        lookup = Set(keys)
        UserDefaults.standard.set(keys, forKey: Self.storageKey)
    }
}
