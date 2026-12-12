import Foundation

/// A decoded `API:Playback` message from Cider's Socket.IO server.
public enum PlaybackEvent: Equatable, Sendable {
    case nowPlayingChanged(MediaAttributes?)
    case stateChanged(state: String, attributes: MediaAttributes?)
    case timeChanged(current: Double, duration: Double?, isPlaying: Bool?)
    case other(type: String)

    public var isPlayingHint: Bool? {
        switch self {
        case .stateChanged(let state, _):
            return state == "playing"
        case .timeChanged(_, _, let isPlaying):
            return isPlaying
        default:
            return nil
        }
    }
}

public enum PlaybackEventParser {
    /// `payload` is the JSON of the event's first argument:
    /// `{ "type": "playbackStatus.…", "data": { … } }`.
    public static func parse(_ payload: Data) -> PlaybackEvent? {
        guard
            let object = try? JSONSerialization.jsonObject(with: payload) as? [String: Any],
            let type = object["type"] as? String
        else { return nil }

        let data = object["data"] as? [String: Any]

        switch type {
        case "playbackStatus.nowPlayingItemDidChange":
            return .nowPlayingChanged(data.flatMap(attributes(from:)))

        case "playbackStatus.playbackStateDidChange":
            let state = stateName(data?["state"])
            let nested = (data?["attributes"] as? [String: Any]).flatMap(attributes(from:))
            return .stateChanged(state: state, attributes: nested)

        case "playbackStatus.playbackTimeDidChange":
            guard let current = JSONValue.double(data?["currentPlaybackTime"]) else {
                return .other(type: type)
            }
            return .timeChanged(
                current: current,
                duration: JSONValue.double(data?["currentPlaybackDuration"]),
                isPlaying: data?["isPlaying"] as? Bool
            )

        default:
            return .other(type: type)
        }
    }

    /// Cider has used both names ("playing") and MusicKit's numeric states.
    static func stateName(_ raw: Any?) -> String {
        if let s = raw as? String { return s.lowercased() }
        if let n = JSONValue.int(raw) {
            switch n {
            case 1: return "loading"
            case 2: return "playing"
            case 3: return "paused"
            case 4: return "stopped"
            case 5: return "ended"
            case 6: return "seeking"
            case 8: return "waiting"
            case 9: return "stalled"
            case 10: return "completed"
            default: return "none"
            }
        }
        return ""
    }

    /// The item is either flat attributes or `{ attributes: { … } }`.
    static func attributes(from dict: [String: Any]) -> MediaAttributes? {
        let source = (dict["attributes"] as? [String: Any]) ?? dict
        guard let bytes = try? JSONSerialization.data(withJSONObject: source) else { return nil }
        return try? JSONDecoder().decode(MediaAttributes.self, from: bytes)
    }
}
