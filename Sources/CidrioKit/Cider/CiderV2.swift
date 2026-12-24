import Foundation

/// Reads the answers of Cider's V2 API, which wraps everything in `data`.
public enum CiderV2 {
    static func payload(_ data: Data) -> [String: Any]? {
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        return root?["data"] as? [String: Any]
    }

    /// `GET /api/v2/playback`: the song under `nowPlaying`, the position under `time`.
    public static func nowPlaying(_ data: Data) -> MediaAttributes? {
        guard
            let body = payload(data),
            let song = body["nowPlaying"] as? [String: Any],
            let bytes = try? JSONSerialization.data(withJSONObject: song),
            var result = try? JSONDecoder().decode(MediaAttributes.self, from: bytes)
        else { return nil }
        if let time = body["time"] as? [String: Any], let now = time["currentTime"] as? NSNumber {
            result.currentPlaybackTime = now.doubleValue
        }
        return result
    }

    /// One page of `GET /api/v2/queue`: the songs, and how many there are in all.
    public static func queuePage(_ data: Data) -> (items: [AMResource], total: Int) {
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let rows = (root?["data"] as? [String: Any])?["items"] as? [[String: Any]] ?? []
        let tracks = rows.compactMap { $0["track"] }
        let total = ((root?["meta"] as? [String: Any])?["total"] as? NSNumber)?.intValue ?? rows.count
        guard let bytes = try? JSONSerialization.data(withJSONObject: tracks) else { return ([], total) }
        return (QueueParser.parse(bytes), total)
    }

    /// The same numbers V1 uses: 0 off, 1 one song, 2 the whole queue.
    static func repeatNumber(_ mode: String) -> Int? {
        ["none": 0, "one": 1, "all": 2][mode]
    }

    /// `/v1/...` as the path of V2's Apple Music passthrough, safe to put in a URL.
    static func amapiPath(_ path: String) -> String {
        let parts = path.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let trimmed = parts[0].drop { $0 == "/" }
        var result = "/api/v2/amapi/raw/" + trimmed
        if parts.count > 1 {
            var allowed = CharacterSet.urlQueryAllowed
            allowed.insert("%")
            let query = String(parts[1])
            result += "?" + (query.addingPercentEncoding(withAllowedCharacters: allowed) ?? query)
        }
        return result
    }
}
