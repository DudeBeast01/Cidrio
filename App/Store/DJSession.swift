import Foundation
import Observation
import CidrioKit

/// The current mix. It lives outside the DJ page, so closing the page neither
/// loses the songs nor stops a mix that is still being made.
@MainActor
@Observable
final class DJSession {
    static let shared = DJSession()

    var prompt = ""
    private(set) var songs: [AMResource] = []
    /// What the shown mix was asked for.
    private(set) var title = ""
    private(set) var progress: String?
    private(set) var problem: String?
    private var task: Task<Void, Never>?

    var isWorking: Bool { progress != nil }

    func stop() {
        task?.cancel()
        progress = nil
    }

    func make(count: Int, source: DJSource, music: AppleMusicService) {
        let request = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !request.isEmpty else { return }
        task?.cancel()
        songs = []
        problem = nil
        title = request
        progress = "Choosing songs…"
        task = Task {
            do {
                let ideas = try await DJ.ideas(for: request, count: count, from: source)
                for (index, idea) in ideas.songs.enumerated() {
                    try Task.checkCancellation()
                    progress = "Finding \(index + 1) of \(ideas.songs.count)…"
                    let results = try await music.search("\(idea.title) \(idea.artist)")
                    try Task.checkCancellation()
                    if let song = SongMatcher.best(for: idea, in: results.songs),
                       !songs.contains(where: { $0.id == song.id }) {
                        songs.append(song)
                    }
                }
                let all = await DJ.topUp(songs, with: ideas.searches, to: count, music: music)
                try Task.checkCancellation()
                songs = all
                if songs.isEmpty { problem = "Couldn't find any of those songs. Try asking another way." }
            } catch {
                if Task.isCancelled { return }
                problem = error.localizedDescription
                DiagnosticLog.shared.add("AI: \(error.localizedDescription)")
            }
            progress = nil
        }
    }
}
