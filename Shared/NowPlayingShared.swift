import AppIntents
import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

// Shared by the app and the widget extension.

enum SharedConfig {
    /// The App Group the app and its widgets share. Sideloading tools that
    /// re-sign the app usually rewrite this for you; if they don't, the
    /// widget simply shows "Nothing Playing".
    static let appGroup = "group.io.github.dudebeast01.plasma"
}

/// What the Home Screen widget shows.
struct NowPlayingSnapshot: Codable, Equatable {
    var title: String
    var artist: String
    var album: String
    var isPlaying: Bool
    var duration: Double
    var position: Double
    var updated: Date
}

enum SharedStore {
    private static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedConfig.appGroup)
    }

    static func write(_ snapshot: NowPlayingSnapshot?) {
        guard let url = folder?.appendingPathComponent("nowplaying.json") else { return }
        if let snapshot, let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: url, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: url)
        }
    }

    static func read() -> NowPlayingSnapshot? {
        guard let url = folder?.appendingPathComponent("nowplaying.json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(NowPlayingSnapshot.self, from: data)
    }

    static func writeArtwork(_ jpeg: Data?) {
        guard let url = folder?.appendingPathComponent("artwork.jpg") else { return }
        if let jpeg {
            try? jpeg.write(to: url, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: url)
        }
    }

    static func readArtwork() -> Data? {
        guard let url = folder?.appendingPathComponent("artwork.jpg") else { return nil }
        return try? Data(contentsOf: url)
    }
}

#if canImport(ActivityKit)
/// The Live Activity on the Lock Screen and in the Dynamic Island.
struct PlasmaActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var artist: String
        var isPlaying: Bool
        var duration: Double
        var position: Double
        var updated: Date
        /// Bumped when the artwork file changes, so the view redraws.
        var artworkVersion: Int
    }

    var name: String = "Plasma"
}
#endif

// MARK: - Buttons in the Live Activity

/// Live Activity buttons run inside the app (which stays alive while it plays
/// its silent track), so they can reach the player directly.
enum NowPlayingAction {
    case playPause, next, previous
}

enum NowPlayingBridge {
    /// Set by the app. Never set in the widget process, where it isn't needed.
    @MainActor static var handler: ((NowPlayingAction) -> Void)?
}

struct TogglePlaybackActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Play or Pause"
    static var isDiscoverable: Bool { false }

    func perform() async throws -> some IntentResult {
        await MainActor.run { NowPlayingBridge.handler?(.playPause) }
        return .result()
    }
}

struct NextTrackActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Next Track"
    static var isDiscoverable: Bool { false }

    func perform() async throws -> some IntentResult {
        await MainActor.run { NowPlayingBridge.handler?(.next) }
        return .result()
    }
}

struct PreviousTrackActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Previous Track"
    static var isDiscoverable: Bool { false }

    func perform() async throws -> some IntentResult {
        await MainActor.run { NowPlayingBridge.handler?(.previous) }
        return .result()
    }
}
