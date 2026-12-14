import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// One timed piece of a word. Apple Music times lyrics per syllable.
public struct LyricSyllable: Hashable, Sendable {
    public var text: String
    public var begin: Double
    public var end: Double

    public init(text: String, begin: Double, end: Double) {
        self.text = text
        self.begin = begin
        self.end = end
    }

    /// Notes held at least this long get the lift and glow; shorter ones only
    /// have the colour sweep, so a fast line doesn't bounce.
    public static let longNoteThreshold = 1.0

    public var isLongNote: Bool { end - begin >= Self.longNoteThreshold }

    /// 0 before the syllable starts, 1 once it has been sung.
    public func progress(at time: Double) -> Double {
        if time <= begin { return 0 }
        guard end > begin else { return 1 }
        return min(1, (time - begin) / (end - begin))
    }
}

/// Syllables are grouped into words so a line can wrap between words, never inside one.
public struct LyricWord: Hashable, Sendable {
    public var syllables: [LyricSyllable]

    public init(syllables: [LyricSyllable]) {
        self.syllables = syllables
    }

    public var text: String { syllables.map(\.text).joined() }
    public var begin: Double { syllables.first?.begin ?? 0 }
    public var end: Double { syllables.last?.end ?? 0 }
}

public struct LyricLine: Hashable, Identifiable, Sendable {
    public var id: Int
    public var begin: Double
    public var end: Double
    public var text: String
    /// Empty for line-synced and plain lyrics.
    public var words: [LyricWord]
    /// Background vocals, shown smaller and dimmer next to the main line.
    public var background: [LyricWord]
    /// The second singer of a duet, shown on the right.
    public var isSecondVoice: Bool
    /// A gap with no singing, shown as three dots.
    public var isInterlude: Bool

    public init(
        id: Int,
        begin: Double,
        end: Double,
        text: String,
        words: [LyricWord] = [],
        background: [LyricWord] = [],
        isSecondVoice: Bool = false,
        isInterlude: Bool = false
    ) {
        self.id = id
        self.begin = begin
        self.end = end
        self.text = text
        self.words = words
        self.background = background
        self.isSecondVoice = isSecondVoice
        self.isInterlude = isInterlude
    }

    public var backgroundText: String {
        background.map(\.text).joined(separator: " ")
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

    /// The last line that has started at `time`.
    public func currentLineIndex(at time: Double) -> Int? {
        guard isTimed else { return nil }
        return lines.lastIndex(where: { $0.begin <= time + 0.05 })
    }

    /// The current line, plus any earlier line still being sung (overlapping duets).
    public func activeIndices(at time: Double) -> Set<Int> {
        guard let current = currentLineIndex(at: time) else { return [] }
        var result: Set<Int> = [current]
        var index = current - 1
        while index >= 0, index >= current - 3 {
            if lines[index].end > time { result.insert(index) }
            index -= 1
        }
        return result
    }
}

/// Parses the TTML Apple Music serves for lyrics.
///
/// - Line timing sits on `<p begin end>`.
/// - Syllable timing sits on nested `<span begin end>`; spans with no space between
///   them belong to the same word.
/// - `ttm:role="x-bg"` marks background vocals and `ttm:agent` the singer.
public enum TTMLParser {
    /// Gaps at least this long (in seconds) get an interlude.
    static let interludeThreshold = 5.0

    public static func parse(_ ttml: String) -> Lyrics? {
        guard let data = ttml.data(using: .utf8) else { return nil }
        let builder = TTMLTreeBuilder()
        let parser = XMLParser(data: data)
        parser.delegate = builder
        parser.shouldProcessNamespaces = false
        let finished = parser.parse()
        guard let root = builder.root, finished || !root.children.isEmpty else { return nil }
        return TTMLReader(root: root).lyrics()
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

// MARK: - XML tree

/// Element and attribute names are stored without their namespace prefix
/// (`ttm:role` becomes `role`).
private final class TTMLNode {
    enum Child {
        case text(String)
        case element(TTMLNode)
    }

    let name: String
    let attributes: [String: String]
    var children: [Child] = []

    init(name: String, attributes: [String: String]) {
        self.name = name
        self.attributes = attributes
    }

    var elements: [TTMLNode] {
        var result: [TTMLNode] = []
        for child in children {
            if case .element(let node) = child { result.append(node) }
        }
        return result
    }

    func firstDescendant(named target: String) -> TTMLNode? {
        for node in elements {
            if node.name == target { return node }
            if let found = node.firstDescendant(named: target) { return found }
        }
        return nil
    }

    /// Paragraphs in document order. Paragraphs don't nest.
    func paragraphs() -> [TTMLNode] {
        var result: [TTMLNode] = []
        for node in elements {
            if node.name == "p" {
                result.append(node)
            } else {
                result.append(contentsOf: node.paragraphs())
            }
        }
        return result
    }
}

private func localName(_ name: String) -> String {
    guard let colon = name.lastIndex(of: ":") else { return name }
    return String(name[name.index(after: colon)...])
}

private final class TTMLTreeBuilder: NSObject, XMLParserDelegate {
    var root: TTMLNode?
    private var stack: [TTMLNode] = []

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String]
    ) {
        var attributes: [String: String] = [:]
        for (key, value) in attributeDict { attributes[localName(key)] = value }
        let node = TTMLNode(name: localName(elementName), attributes: attributes)
        if let parent = stack.last {
            parent.children.append(.element(node))
        } else if root == nil {
            root = node
        }
        stack.append(node)
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard let parent = stack.last else { return }
        if case .text(let existing)? = parent.children.last {
            parent.children[parent.children.count - 1] = .text(existing + string)
        } else {
            parent.children.append(.text(string))
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        _ = stack.popLast()
    }
}

// MARK: - Reading

private struct Piece {
    var text: String
    var begin: Double?
    var end: Double?
}

private enum Token {
    case piece(Piece)
    case space
}

private struct Collected {
    var main: [Token] = []
    var background: [Token] = []
}

private struct RawLine {
    var begin: Double?
    var end: Double?
    var text: String
    var words: [LyricWord]
    var background: [LyricWord]
    var agent: String?
}

private struct TTMLReader {
    let root: TTMLNode

    func lyrics() -> Lyrics? {
        let scope = root.firstDescendant(named: "body") ?? root
        var raws: [RawLine] = []
        for paragraph in scope.paragraphs() {
            if let raw = readLine(paragraph) { raws.append(raw) }
        }
        guard !raws.isEmpty else { return nil }

        let isTimed = raws.contains { $0.begin != nil }
        let primaryAgent = raws.compactMap { $0.agent }.first(where: { $0 != "v1000" })

        var lines: [LyricLine] = []
        var coveredUntil = 0.0
        for (index, raw) in raws.enumerated() {
            // A line with no timing in an otherwise timed song starts when the one before it ends.
            let begin = raw.begin ?? coveredUntil
            if isTimed, begin - coveredUntil >= TTMLParser.interludeThreshold {
                lines.append(LyricLine(
                    id: lines.count, begin: coveredUntil, end: begin, text: "", isInterlude: true
                ))
            }
            let nextBegin = raws[(index + 1)...].compactMap { $0.begin }.first
            let end = max(raw.end ?? nextBegin ?? begin, begin)
            let isSecond: Bool
            if let agent = raw.agent, agent != "v1000", let primary = primaryAgent {
                isSecond = agent != primary
            } else {
                isSecond = false
            }
            lines.append(LyricLine(
                id: lines.count,
                begin: begin,
                end: end,
                text: raw.text,
                words: raw.words,
                background: raw.background,
                isSecondVoice: isSecond
            ))
            coveredUntil = max(coveredUntil, end)
        }

        let wordSynced = lines.contains { !$0.words.isEmpty }
        return Lyrics(lines: lines, isTimed: isTimed, isWordSynced: wordSynced)
    }

    private func readLine(_ paragraph: TTMLNode) -> RawLine? {
        var collected = Collected()
        collect(paragraph, inBackground: false, into: &collected)

        let mainGroups = group(collected.main)
        var words = timedWords(mainGroups) ?? []
        var background = stripParentheses(timedWords(group(collected.background)) ?? [])
        var text: String
        if words.isEmpty {
            text = mainGroups.map { $0.map(\.text).joined() }.joined(separator: " ")
        } else {
            text = words.map(\.text).joined(separator: " ")
        }

        // A line that is only background vocals is shown as an ordinary line.
        if text.isEmpty, !background.isEmpty {
            words = background
            background = []
            text = words.map(\.text).joined(separator: " ")
        }
        guard !text.isEmpty else { return nil }

        let begin = paragraph.attributes["begin"].flatMap(TTMLParser.parseTime)
            ?? words.first?.begin
            ?? background.first?.begin
        var end = paragraph.attributes["end"].flatMap(TTMLParser.parseTime)
        for sung in [words.last?.end, background.last?.end] {
            if let sung, sung > (end ?? -Double.infinity) { end = sung }
        }

        return RawLine(
            begin: begin,
            end: end,
            text: text,
            words: words,
            background: background,
            agent: paragraph.attributes["agent"]
        )
    }

    private func collect(_ node: TTMLNode, inBackground: Bool, into out: inout Collected) {
        for child in node.children {
            switch child {
            case .text(let string):
                append(string, begin: nil, end: nil, background: inBackground, to: &out)
            case .element(let element):
                if element.name == "br" {
                    append(" ", begin: nil, end: nil, background: inBackground, to: &out)
                    continue
                }
                guard element.name == "span" else { continue }
                let role = element.attributes["role"]
                if role == "x-translation" || role == "x-roman" { continue }
                let isBackground = inBackground || role == "x-bg"
                if element.elements.isEmpty {
                    let begin = element.attributes["begin"].flatMap(TTMLParser.parseTime)
                    let end = element.attributes["end"].flatMap(TTMLParser.parseTime) ?? begin
                    var text = ""
                    for inner in element.children {
                        if case .text(let string) = inner { text += string }
                    }
                    append(text, begin: begin, end: end, background: isBackground, to: &out)
                } else {
                    collect(element, inBackground: isBackground, into: &out)
                }
            }
        }
    }

    /// Splits `string` into pieces and spaces. A timed span stays one piece.
    private func append(
        _ string: String,
        begin: Double?,
        end: Double?,
        background: Bool,
        to out: inout Collected
    ) {
        guard !string.isEmpty else { return }
        var tokens: [Token] = []
        let parts = string.split(whereSeparator: { $0.isWhitespace })
        if string.first?.isWhitespace == true { tokens.append(.space) }
        if begin != nil {
            let core = parts.joined(separator: " ")
            if !core.isEmpty { tokens.append(.piece(Piece(text: core, begin: begin, end: end))) }
        } else {
            for (index, part) in parts.enumerated() {
                if index > 0 { tokens.append(.space) }
                tokens.append(.piece(Piece(text: String(part), begin: nil, end: nil)))
            }
        }
        if string.last?.isWhitespace == true { tokens.append(.space) }

        if background {
            out.background.append(contentsOf: tokens)
        } else {
            out.main.append(contentsOf: tokens)
        }
    }

    private func group(_ tokens: [Token]) -> [[Piece]] {
        var words: [[Piece]] = []
        var current: [Piece] = []
        for token in tokens {
            switch token {
            case .space:
                if !current.isEmpty {
                    words.append(current)
                    current = []
                }
            case .piece(let piece):
                current.append(piece)
            }
        }
        if !current.isEmpty { words.append(current) }
        return words
    }

    /// Nil when any piece has no timing, so the line falls back to line-level sync.
    private func timedWords(_ groups: [[Piece]]) -> [LyricWord]? {
        var result: [LyricWord] = []
        for group in groups {
            var syllables: [LyricSyllable] = []
            for piece in group {
                guard let begin = piece.begin else { return nil }
                syllables.append(LyricSyllable(
                    text: piece.text, begin: begin, end: max(piece.end ?? begin, begin)
                ))
            }
            result.append(LyricWord(syllables: syllables))
        }
        return result
    }

    private func stripParentheses(_ words: [LyricWord]) -> [LyricWord] {
        var result = words
        if let firstWord = result.indices.first, !result[firstWord].syllables.isEmpty,
           result[firstWord].syllables[0].text.hasPrefix("(") {
            result[firstWord].syllables[0].text.removeFirst()
        }
        if let lastWord = result.indices.last, let lastSyllable = result[lastWord].syllables.indices.last,
           result[lastWord].syllables[lastSyllable].text.hasSuffix(")") {
            result[lastWord].syllables[lastSyllable].text.removeLast()
        }
        var cleaned: [LyricWord] = []
        for word in result {
            let syllables = word.syllables.filter { !$0.text.isEmpty }
            if !syllables.isEmpty { cleaned.append(LyricWord(syllables: syllables)) }
        }
        return cleaned
    }
}
