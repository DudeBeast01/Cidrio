import Foundation

public struct LyricWord: Hashable, Sendable {
    public var text: String
    public var begin: Double
    public var end: Double

    public init(text: String, begin: Double, end: Double) {
        self.text = text
        self.begin = begin
        self.end = end
    }

    /// How much of the word has been sung at `time`: 0 before it starts, 1
    /// once it ends, smoothly eased in between (for a karaoke-style fill).
    public func sungProgress(at time: Double) -> Double {
        // Zero-length words are either not started or done, never NaN.
        guard end > begin else { return time >= begin ? 1 : 0 }
        let raw = min(max((time - begin) / (end - begin), 0), 1)
        return raw * raw * (3 - 2 * raw)
    }
}

public struct LyricLine: Hashable, Identifiable, Sendable {
    public var id: Int
    public var begin: Double
    public var end: Double
    public var text: String
    public var words: [LyricWord]

    public init(id: Int, begin: Double, end: Double, text: String, words: [LyricWord] = []) {
        self.id = id
        self.begin = begin
        self.end = end
        self.text = text
        self.words = words
    }
}

public struct Lyrics: Hashable, Sendable {
    public var lines: [LyricLine]
    /// False when the lyrics carry no timing at all (plain text).
    public var isTimed: Bool
    public var isWordSynced: Bool

    public init(lines: [LyricLine], isTimed: Bool, isWordSynced: Bool) {
        self.lines = lines
        self.isTimed = isTimed
        self.isWordSynced = isWordSynced
    }

    /// Index of the line being sung at `time` (the last line that has started).
    public func currentLineIndex(at time: Double) -> Int? {
        guard isTimed, !lines.isEmpty else { return nil }
        var result: Int?
        for (index, line) in lines.enumerated() {
            if line.begin <= time + 0.05 { result = index } else { break }
        }
        return result
    }
}

/// Parses the TTML Apple Music serves for lyrics. Line-level timing lives on
/// `<p begin end>`; word-level ("syllable") timing on nested `<span begin end>`.
public enum TTMLParser {
    public static func parse(_ ttml: String) -> Lyrics? {
        guard let data = ttml.data(using: .utf8) else { return nil }
        let delegate = TTMLDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldProcessNamespaces = false
        guard parser.parse() || !delegate.lines.isEmpty else { return nil }
        return delegate.build()
    }

    /// Parses `1:23.456`, `01:02:03.5`, `83.4`, `83.4s` and `12000ms`.
    public static func parseTime(_ text: String) -> Double? {
        var value = text.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else { return nil }
        if value.hasSuffix("ms") {
            value.removeLast(2)
            return Double(value).map { $0 / 1000 }
        }
        if value.hasSuffix("s") { value.removeLast() }
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard (1 ... 3).contains(parts.count) else { return nil }
        var total = 0.0
        for part in parts {
            guard let number = Double(part) else { return nil }
            total = total * 60 + number
        }
        return total
    }
}

private final class TTMLDelegate: NSObject, XMLParserDelegate {
    struct RawLine {
        var begin: Double?
        var end: Double?
        var words: [LyricWord]
        var text: String
    }

    var lines: [RawLine] = []

    private var current: RawLine?
    private var spanStack: [(begin: Double?, end: Double?, text: String, background: Bool)] = []

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String]
    ) {
        switch elementName {
        case "p":
            current = RawLine(
                begin: attributeDict["begin"].flatMap(TTMLParser.parseTime),
                end: attributeDict["end"].flatMap(TTMLParser.parseTime),
                words: [],
                text: ""
            )
        case "span":
            guard current != nil else { return }
            let isBackground = attributeDict["ttm:role"] == "x-bg"
                || (spanStack.last?.background ?? false)
            spanStack.append((
                begin: attributeDict["begin"].flatMap(TTMLParser.parseTime),
                end: attributeDict["end"].flatMap(TTMLParser.parseTime),
                text: "",
                background: isBackground
            ))
        case "br":
            if current != nil { appendText(" ") }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard current != nil else { return }
        appendText(string)
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        switch elementName {
        case "span":
            guard current != nil, let span = spanStack.popLast() else { return }
            // Text of a nested span also belongs to its parent span.
            if !spanStack.isEmpty { spanStack[spanStack.count - 1].text += span.text }
            if span.background { return }
            if let begin = span.begin, !span.text.isEmpty {
                let end = span.end ?? begin
                current?.words.append(LyricWord(text: span.text, begin: begin, end: end))
            }
        case "p":
            if let line = current { lines.append(line) }
            current = nil
            spanStack.removeAll()
        default:
            break
        }
    }

    private func appendText(_ string: String) {
        guard var line = current else { return }

        // Background vocals are collected on their span but never shown.
        if spanStack.contains(where: { $0.background }) {
            spanStack[spanStack.count - 1].text += string
            return
        }

        if spanStack.isEmpty {
            // Text between words: keep a single space after the previous word.
            let isOnlySpace = string.allSatisfy { $0.isWhitespace }
            if isOnlySpace, let last = line.words.last, !last.text.hasSuffix(" ") {
                line.words[line.words.count - 1].text += " "
            }
            line.text += isOnlySpace ? " " : string
        } else {
            spanStack[spanStack.count - 1].text += string
            line.text += string
        }
        current = line
    }

    func build() -> Lyrics? {
        let anyTimed = lines.contains { $0.begin != nil }
        var result: [LyricLine] = []

        for (index, raw) in lines.enumerated() {
            let text: String
            if raw.words.isEmpty {
                text = raw.text
            } else {
                text = raw.words.map(\.text).joined()
            }
            let collapsed = text
                .split(whereSeparator: { $0.isWhitespace })
                .joined(separator: " ")
            guard !collapsed.isEmpty else { continue }

            let begin = raw.begin ?? raw.words.first?.begin ?? 0
            let nextBegin = lines.dropFirst(index + 1).compactMap { $0.begin }.first
            let end = raw.end ?? raw.words.last?.end ?? nextBegin ?? begin
            result.append(LyricLine(id: result.count, begin: begin, end: end, text: collapsed, words: raw.words))
        }

        guard !result.isEmpty else { return nil }
        let wordSynced = result.contains { !$0.words.isEmpty }
        return Lyrics(lines: result, isTimed: anyTimed, isWordSynced: wordSynced)
    }
}
