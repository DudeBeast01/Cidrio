import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The AI services that can pick songs. Each needs the person's own API key.
public enum AIProvider: String, CaseIterable, Identifiable, Sendable {
    case claude, openai, gemini

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .claude: return "Claude"
        case .openai: return "ChatGPT"
        case .gemini: return "Gemini"
        }
    }

    /// Small, quick models. The person can pick another in AI settings.
    public var defaultModel: String {
        switch self {
        case .claude: return "claude-haiku-5-5"
        case .openai: return "gpt-6-luna"
        case .gemini: return "gemini-3.8-flash"
        }
    }

    public var keyPage: URL {
        switch self {
        case .claude: return URL(string: "https://platform.claude.com/settings/keys")!
        case .openai: return URL(string: "https://platform.openai.com/api-keys")!
        case .gemini: return URL(string: "https://aistudio.google.com/apikey")!
        }
    }
}

/// One song the AI suggested, before it has been found in Apple Music.
public struct SongIdea: Equatable, Sendable {
    public var title: String
    public var artist: String

    public init(title: String, artist: String) {
        self.title = title
        self.artist = artist
    }
}

public enum AIError: LocalizedError, Equatable {
    case badKey(String)
    case service(String)
    case unreadable

    public var errorDescription: String? {
        switch self {
        case .badKey(let message): return "The API key was refused. \(message)"
        case .service(let message): return message
        case .unreadable: return "The answer didn't contain a song list. Try asking another way."
        }
    }
}

/// Talks to Claude, ChatGPT or Gemini directly from the phone. Only the
/// request text is sent: nothing about the library or the computer.
public struct AIClient: Sendable {
    public let provider: AIProvider
    private let key: String
    private let model: String
    private let session: URLSession

    public init(provider: AIProvider, key: String, model: String? = nil, session: URLSession = .shared) {
        self.provider = provider
        self.key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let chosen = model?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.model = chosen.isEmpty ? provider.defaultModel : chosen
        self.session = session
    }

    static func instructions(count: Int) -> String {
        """
        You are a DJ choosing songs from the Apple Music catalogue. Pick \(count) real, released \
        songs that fit the request, in a good listening order. Never invent songs. \
        Answer with only a JSON array, no other text, in this form: \
        [{"title": "Song name", "artist": "Artist name"}]
        """
    }

    public func pickSongs(for request: String, count: Int) async throws -> [SongIdea] {
        let data = try await send(songRequest(for: request, count: count))
        let ideas = Self.songs(in: Self.text(in: data, from: provider))
        guard !ideas.isEmpty else { throw AIError.unreadable }
        return Array(ideas.prefix(count))
    }

    /// The models this key can use, for the picker in AI settings.
    public func models() async throws -> [String] {
        let address: String
        switch provider {
        case .claude: address = "https://api.anthropic.com/v1/models?limit=100"
        case .openai: address = "https://api.openai.com/v1/models"
        case .gemini: address = "https://generativelanguage.googleapis.com/v1beta/models?pageSize=200"
        }
        let data = try await send(authorised(URL(string: address)!))
        return Self.modelNames(in: data, from: provider)
    }

    // MARK: - Requests

    private func authorised(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.timeoutInterval = 90
        switch provider {
        case .claude:
            request.setValue(key, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        case .openai:
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        case .gemini:
            request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        }
        return request
    }

    func songRequest(for text: String, count: Int) throws -> URLRequest {
        let system = Self.instructions(count: count)
        let address: String
        let body: [String: Any]
        switch provider {
        case .claude:
            address = "https://api.anthropic.com/v1/messages"
            body = [
                "model": model,
                "max_tokens": 4096,
                "system": system,
                "messages": [["role": "user", "content": text]],
            ]
        case .openai:
            address = "https://api.openai.com/v1/chat/completions"
            body = [
                "model": model,
                "messages": [
                    ["role": "system", "content": system],
                    ["role": "user", "content": text],
                ],
            ]
        case .gemini:
            let name = model.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? model
            address = "https://generativelanguage.googleapis.com/v1beta/models/\(name):generateContent"
            body = [
                "system_instruction": ["parts": [["text": system]]],
                "contents": [["role": "user", "parts": [["text": text]]]],
            ]
        }
        guard let url = URL(string: address) else { throw AIError.service("That model name isn't valid.") }
        var request = authorised(url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if (200..<300).contains(status) { return data }
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let detail = (root?["error"] as? [String: Any])?["message"] as? String
        let message = detail ?? "\(provider.title) answered with error \(status)."
        if status == 401 || status == 403 { throw AIError.badKey(message) }
        throw AIError.service(message)
    }

    // MARK: - Reading answers

    static func text(in data: Data, from provider: AIProvider) -> String {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return "" }
        switch provider {
        case .claude:
            let blocks = root["content"] as? [[String: Any]] ?? []
            return blocks.filter { $0["type"] as? String == "text" }
                .compactMap { $0["text"] as? String }.joined()
        case .openai:
            let choices = root["choices"] as? [[String: Any]] ?? []
            let message = choices.first?["message"] as? [String: Any]
            return message?["content"] as? String ?? ""
        case .gemini:
            let candidates = root["candidates"] as? [[String: Any]] ?? []
            let content = candidates.first?["content"] as? [String: Any]
            let parts = content?["parts"] as? [[String: Any]] ?? []
            return parts.filter { $0["thought"] as? Bool != true }
                .compactMap { $0["text"] as? String }.joined()
        }
    }

    /// Finds the JSON array in an answer, even with words or code fences around it.
    static func songs(in text: String) -> [SongIdea] {
        guard let start = text.firstIndex(of: "["), let end = text.lastIndex(of: "]"), start < end,
              let data = String(text[start...end]).data(using: .utf8),
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else { return [] }
        return list.compactMap { entry in
            guard let title = entry["title"] as? String, !title.isEmpty,
                  let artist = entry["artist"] as? String, !artist.isEmpty
            else { return nil }
            return SongIdea(title: title, artist: artist)
        }
    }

    static func modelNames(in data: Data, from provider: AIProvider) -> [String] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        switch provider {
        case .claude:
            return (root["data"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
        case .openai:
            // The list also holds speech, image and embedding models.
            let skip = ["audio", "tts", "transcribe", "realtime", "image", "embedding", "moderation", "search"]
            return (root["data"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
                .filter { name in name.hasPrefix("gpt") && !skip.contains { name.contains($0) } }
                .sorted()
        case .gemini:
            return (root["models"] as? [[String: Any]] ?? [])
                .filter { ($0["supportedGenerationMethods"] as? [String] ?? []).contains("generateContent") }
                .compactMap { ($0["name"] as? String)?.replacingOccurrences(of: "models/", with: "") }
                .filter { $0.hasPrefix("gemini") }
        }
    }
}

/// Picks the search result that really is the suggested song.
public enum SongMatcher {
    static func plain(_ text: String) -> String {
        var value = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
        // Drop "(Remastered 2011)", "[Live]" and the like.
        value = value.replacingOccurrences(of: "\\([^)]*\\)|\\[[^\\]]*\\]", with: "", options: .regularExpression)
        value = value.replacingOccurrences(of: "&", with: "and")
        return String(value.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }

    private static func overlaps(_ a: String, _ b: String) -> Bool {
        !a.isEmpty && !b.isEmpty && (a.contains(b) || b.contains(a))
    }

    /// Nil when nothing matches both title and artist, so a wrong song is never played.
    public static func best(for idea: SongIdea, in songs: [AMResource]) -> AMResource? {
        let title = plain(idea.title)
        let artist = plain(idea.artist)
        let byArtist = songs.filter { overlaps(plain($0.attributes?.artistName ?? ""), artist) }
        return byArtist.first { plain($0.attributes?.name ?? "") == title }
            ?? byArtist.first { overlaps(plain($0.attributes?.name ?? ""), title) }
    }
}
