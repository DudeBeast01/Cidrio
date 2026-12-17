import Foundation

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
