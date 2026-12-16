import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum CiderPublicAPIError: Error, LocalizedError, Equatable, Sendable {
    case invalidLink
    case badStatus(Int)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .invalidLink:
            return "Enter a valid HTTPS Cider Public API link."
        case .badStatus(let code):
            return "Cider Public API answered with HTTP \(code)."
        case .invalidResponse:
            return "Cider returned an unreadable public playback response."
        }
    }
}

/// Reads the read-only playback snapshot from a Cider Public API link.
/// The link grants access to the current or most recently played track, so
/// callers should keep it in secure storage and never log it.
public final class CiderPublicAPIClient: @unchecked Sendable {
    private let url: URL
    private let session: URLSession

    public init?(link: String, session: URLSession? = nil) {
        let trimmed = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = Self.validatedURL(trimmed) else { return nil }
        self.url = url

        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 8
            configuration.timeoutIntervalForResource = 20
            configuration.waitsForConnectivity = false
            configuration.urlCache = nil
            configuration.httpCookieStorage = nil
            self.session = URLSession(configuration: configuration)
        }
    }

    public static func isValidLink(_ link: String) -> Bool {
        validatedURL(link.trimmingCharacters(in: .whitespacesAndNewlines)) != nil
    }

    private static func validatedURL(_ link: String) -> URL? {
        guard
            let components = URLComponents(string: link),
            components.scheme?.lowercased() == "https",
            let host = components.host?.lowercased(),
            host == "cider.sh" || host.hasSuffix(".cider.sh"),
            components.user == nil,
            components.password == nil,
            components.query == nil,
            components.fragment == nil
        else { return nil }

        let pieces = components.path.split(separator: "/")
        guard pieces.count == 5,
              pieces[0] == "api", pieces[1] == "v2", pieces[2] == "link",
              pieces[3] == "public", !pieces[4].isEmpty
        else { return nil }

        return components.url
    }

    public func fetch() async throws -> CiderPublicState {
        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
            timeoutInterval: 8
        )
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode)
        else {
            throw CiderPublicAPIError.badStatus((response as? HTTPURLResponse)?.statusCode ?? -1)
        }
        guard let snapshot = try? JSONDecoder().decode(CiderPublicState.self, from: data) else {
            throw CiderPublicAPIError.invalidResponse
        }
        return snapshot
    }
}

public struct CiderPublicState: Decodable, Sendable {
    public var status: String?
    public var playback: CiderPublicPlayback?
    public var track: CiderPublicTrack?
    public var lastPlayed: CiderPublicLastPlayed?

    public var currentTrack: CiderPublicTrack? {
        track ?? lastPlayed?.track
    }

    public var isPlaying: Bool {
        status?.lowercased() == "playing"
    }

    /// Position in seconds at `date`, using Cider's epoch-millisecond anchor.
    public func position(at date: Date) -> Double {
        guard let playback else { return 0 }
        let position = max(0, playback.positionMs ?? 0)
        guard isPlaying else { return position / 1000 }

        let anchor = playback.at ?? date.timeIntervalSince1970 * 1000
        let elapsed = max(0, date.timeIntervalSince1970 * 1000 - anchor)
            * max(0, playback.rate ?? 1)
        let current = (position + elapsed) / 1000
        if let duration = playback.durationMs, duration > 0 {
            return min(current, duration / 1000)
        }
        return current
    }
}

public struct CiderPublicLastPlayed: Decodable, Sendable {
    public var track: CiderPublicTrack?
}

public struct CiderPublicPlayback: Decodable, Sendable {
    public var positionMs: Double?
    public var durationMs: Double?
    public var at: Double?
    public var rate: Double?
}

public struct CiderPublicTrack: Decodable, Sendable {
    public var kind: String?
    public var title: String?
    public var artist: String?
    public var artists: [CiderPublicArtist]?
    public var album: CiderPublicAlbum?
    public var artwork: CiderPublicArtwork?
    public var durationMs: Double?
    public var ids: CiderPublicIDs?
    public var trackNumber: Int?
    public var releaseDate: String?
    public var genres: [String]?
    public var hasLyrics: Bool?
    public var audioTraits: [String]?

    public var mediaAttributes: MediaAttributes {
        let catalogID = ids?.catalogId
        let duration = durationMs.flatMap { value -> Int? in
            guard value.isFinite, value >= 0, value < Double(Int.max) else { return nil }
            return Int(value)
        }
        return MediaAttributes(
            name: title,
            artistName: artist ?? artists?.first?.name,
            albumName: album?.title,
            artwork: artwork?.url.map { Artwork(url: $0) },
            durationInMillis: duration,
            trackNumber: trackNumber,
            genreNames: genres,
            releaseDate: releaseDate,
            playParams: catalogID.map { PlayParams(id: $0, kind: kind, catalogId: $0) },
            hasLyrics: hasLyrics,
            audioTraits: audioTraits
        )
    }
}

public struct CiderPublicArtist: Decodable, Sendable {
    public var name: String?
}

public struct CiderPublicAlbum: Decodable, Sendable {
    public var title: String?
}

public struct CiderPublicArtwork: Decodable, Sendable {
    public var url: String?
}

public struct CiderPublicIDs: Decodable, Sendable {
    public var catalogId: String?
}
