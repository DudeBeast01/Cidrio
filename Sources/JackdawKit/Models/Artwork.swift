import Foundation

/// Artwork as returned by the Apple Music API / Cider. `url` is a template
/// containing `{w}`, `{h}` (and sometimes `{c}`/`{f}`) placeholders. The colour
/// fields are Apple's precomputed palette (hex without a leading `#`) and are
/// what drives the ambient background in the Now Playing screen.
public struct Artwork: Decodable, Hashable, Sendable {
    public var url: String?
    public var width: Int?
    public var height: Int?
    public var bgColor: String?
    public var textColor1: String?
    public var textColor2: String?
    public var textColor3: String?
    public var textColor4: String?

    public init(
        url: String? = nil,
        width: Int? = nil,
        height: Int? = nil,
        bgColor: String? = nil,
        textColor1: String? = nil,
        textColor2: String? = nil,
        textColor3: String? = nil,
        textColor4: String? = nil
    ) {
        self.url = url
        self.width = width
        self.height = height
        self.bgColor = bgColor
        self.textColor1 = textColor1
        self.textColor2 = textColor2
        self.textColor3 = textColor3
        self.textColor4 = textColor4
    }

    private enum CodingKeys: String, CodingKey {
        case url, width, height, bgColor, textColor1, textColor2, textColor3, textColor4
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        url = c.lenient(String.self, .url)
        width = c.lenientInt(.width)
        height = c.lenientInt(.height)
        bgColor = c.lenient(String.self, .bgColor)
        textColor1 = c.lenient(String.self, .textColor1)
        textColor2 = c.lenient(String.self, .textColor2)
        textColor3 = c.lenient(String.self, .textColor3)
        textColor4 = c.lenient(String.self, .textColor4)
    }

    /// A square image URL at roughly `size` pixels.
    public func imageURL(size: Int) -> URL? {
        guard var template = url, !template.isEmpty else { return nil }
        template = template
            .replacingOccurrences(of: "{w}", with: String(size))
            .replacingOccurrences(of: "{h}", with: String(size))
            .replacingOccurrences(of: "{c}", with: "bb")
            .replacingOccurrences(of: "{f}", with: "jpg")
        return URL(string: template)
    }

    /// Palette colours as 6-digit hex strings, background first.
    public var paletteHex: [String] {
        [bgColor, textColor1, textColor2, textColor3, textColor4]
            .compactMap { $0 }
            .map { $0.hasPrefix("#") ? String($0.dropFirst()) : $0 }
            .filter { $0.count == 6 }
    }
}
