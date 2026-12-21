import SwiftUI
import CidrioKit

/// Lyrics the way Apple Music shows them: big bold lines, the current one lit
/// word by word, the rest blurred by distance, instrumental gaps as dots, and
/// auto-scroll that steps aside while you scroll.
struct LyricsView: View {
    @Environment(PlayerStore.self) private var player

    var body: some View {
        switch player.lyricsState {
        case .ready:
            if let lyrics = player.lyrics {
                LyricsScroller(lyrics: lyrics)
            }
        case .loading:
            ProgressView()
                .tint(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .idle, .unavailable:
            ContentUnavailableView(
                "No Lyrics",
                systemImage: "quote.bubble",
                description: Text("Lyrics aren't available for this song.")
            )
        }
    }
}

// MARK: - Scrolling

private struct LyricsScroller: View {
    @Environment(PlayerStore.self) private var player
    let lyrics: Lyrics

    @State private var userScrolling = false
    @State private var resumeTask: Task<Void, Never>?

    /// Where the current line comes to rest, as a fraction of the visible height.
    private let anchor = UnitPoint(x: 0.5, y: 0.22)

    var body: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                        let time = player.position(at: context.date)
                        LyricsLines(
                            lyrics: lyrics,
                            time: time,
                            relaxed: userScrolling || !lyrics.isTimed,
                            seek: { player.seek(to: $0) }
                        )
                        .onChange(of: lyrics.currentLineIndex(at: time)) { _, index in
                            if !userScrolling { scroll(to: index, using: proxy) }
                        }
                    }
                    .padding(.top, geometry.size.height * 0.04)
                    // Room below the last line so it can reach the anchor too.
                    .padding(.bottom, geometry.size.height * 0.75)
                }
                .onScrollPhaseChange { _, phase in
                    handle(phase)
                }
                .onChange(of: userScrolling) { _, scrolling in
                    if !scrolling { scrollToCurrent(using: proxy) }
                }
                .task {
                    // Jump to the right line when the screen opens. The second
                    // jump corrects the first, which can land short while the
                    // lazily built lines above are still being measured.
                    scrollToCurrent(using: proxy, animated: false)
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    if !userScrolling { scrollToCurrent(using: proxy, animated: false) }
                }
            }
        }
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.06),
                    .init(color: .black, location: 0.88),
                    .init(color: .clear, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .onDisappear { resumeTask?.cancel() }
    }

    private func handle(_ phase: ScrollPhase) {
        switch phase {
        case .interacting, .decelerating:
            resumeTask?.cancel()
            userScrolling = true
        case .idle:
            guard userScrolling else { return }
            resumeTask?.cancel()
            resumeTask = Task {
                try? await Task.sleep(nanoseconds: 3_500_000_000)
                if !Task.isCancelled { userScrolling = false }
            }
        default:
            break
        }
    }

    private func scrollToCurrent(using proxy: ScrollViewProxy, animated: Bool = true) {
        scroll(to: lyrics.currentLineIndex(at: player.position(at: Date())), using: proxy, animated: animated)
    }

    private func scroll(to index: Int?, using proxy: ScrollViewProxy, animated: Bool = true) {
        guard let index else { return }
        if animated {
            withAnimation(.smooth(duration: 0.7)) { proxy.scrollTo(index, anchor: anchor) }
        } else {
            proxy.scrollTo(index, anchor: anchor)
        }
    }
}

// MARK: - Lines

private struct LyricsLines: View {
    let lyrics: Lyrics
    let time: Double
    /// No blur and softer dimming, used while scrolling and for plain text.
    let relaxed: Bool
    let seek: (Double) -> Void

    var body: some View {
        let active = lyrics.activeIndices(at: time)
        let current = lyrics.currentLineIndex(at: time) ?? -1
        LazyVStack(spacing: 22) {
            ForEach(lyrics.lines) { line in
                let isActive = active.contains(line.id) || !lyrics.isTimed
                LyricLineRow(
                    line: line,
                    distance: isActive ? 0 : abs(line.id - current),
                    isActive: isActive,
                    time: isActive ? time : 0,
                    relaxed: relaxed,
                    sizeScale: AppSettings.shared.lyricsSize.scale
                )
                .equatable()
                .id(line.id)
                .onTapGesture {
                    if lyrics.isTimed { seek(line.begin) }
                }
            }
        }
    }
}

private struct LyricLineRow: View, Equatable {
    let line: LyricLine
    /// 0 for lines being sung, otherwise how many lines away the current one is.
    let distance: Int
    let isActive: Bool
    /// Playback time, passed only to active lines so the rest never redraw.
    let time: Double
    let relaxed: Bool
    /// From Settings > Lyrics > Text Size.
    let sizeScale: CGFloat

    @ScaledMetric(relativeTo: .largeTitle) private var baseFontSize: CGFloat = 36

    private var fontSize: CGFloat { baseFontSize * sizeScale }

    static func == (lhs: LyricLineRow, rhs: LyricLineRow) -> Bool {
        lhs.distance == rhs.distance
            && lhs.isActive == rhs.isActive
            && lhs.time == rhs.time
            && lhs.relaxed == rhs.relaxed
            && lhs.sizeScale == rhs.sizeScale
            && lhs.line == rhs.line
    }

    private var alignment: Alignment { line.isSecondVoice ? .trailing : .leading }

    private var blurRadius: CGFloat {
        isActive || relaxed ? 0 : CGFloat(min(distance, 4)) * 0.9
    }

    private var opacity: Double {
        if isActive { return 1 }
        return relaxed ? 0.6 : 0.38
    }

    var body: some View {
        Group {
            if line.isInterlude {
                InterludeDots(isActive: isActive, begin: line.begin, end: line.end, time: time)
            } else {
                VStack(alignment: line.isSecondVoice ? .trailing : .leading, spacing: 6) {
                    vocal(line.words, text: line.text, size: fontSize, emphasis: 1)
                    if !line.background.isEmpty {
                        vocal(line.background, text: line.backgroundText, size: fontSize * 0.68, emphasis: 0.65)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: alignment)
        .scaleEffect(isActive ? 1 : 0.93, anchor: line.isSecondVoice ? .trailing : .leading)
        .opacity(opacity)
        .blur(radius: blurRadius)
        .animation(.smooth(duration: 0.45), value: isActive)
        .animation(.smooth(duration: 0.45), value: distance)
        .animation(.smooth(duration: 0.45), value: relaxed)
        .contentShape(Rectangle())
    }

    /// Word-synced lines light up syllable by syllable while they are being
    /// sung. Everything else is plain text.
    @ViewBuilder
    private func vocal(_ words: [LyricWord], text: String, size: CGFloat, emphasis: Double) -> some View {
        let font = Font.system(size: size, weight: .bold)
        if words.isEmpty {
            Text(text)
                .font(font)
                .foregroundStyle(.white)
                .multilineTextAlignment(line.isSecondVoice ? .trailing : .leading)
                .frame(maxWidth: .infinity, alignment: alignment)
        } else {
            WrappingLayout(spacing: size * 0.28, lineSpacing: 2, trailing: line.isSecondVoice) {
                ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                    if isActive {
                        WordView(word: word, time: time, font: font, emphasis: emphasis)
                    } else {
                        Text(word.text)
                            .font(font)
                            .foregroundStyle(.white.opacity(emphasis))
                    }
                }
            }
        }
    }
}

// MARK: - Words

private struct WordView: View {
    let word: LyricWord
    let time: Double
    let font: Font
    let emphasis: Double

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(word.syllables.enumerated()), id: \.offset) { _, syllable in
                SyllableView(syllable: syllable, time: time, font: font, emphasis: emphasis)
            }
        }
    }
}

/// A syllable drawn twice: dim underneath, bright on top, with the bright
/// layer revealed left to right through a soft-edged mask as it is sung.
private struct SyllableView: View {
    let syllable: LyricSyllable
    let time: Double
    let font: Font
    let emphasis: Double

    var body: some View {
        let progress = syllable.progress(at: time)
        // Only held notes float and glow, easing up and back down. Short
        // syllables just get the colour sweep, so the line stays still.
        let lift = syllable.isLongNote ? sin(progress * .pi) : 0
        Text(syllable.text)
            .font(font)
            .foregroundStyle(.white.opacity(0.4 * emphasis))
            .overlay(alignment: .leading) {
                Text(syllable.text)
                    .font(font)
                    .foregroundStyle(.white.opacity(emphasis))
                    .fixedSize()
                    .mask(alignment: .leading) { sweep(progress) }
                    .shadow(color: .white.opacity(0.5 * lift), radius: 9)
            }
            .scaleEffect(1 + 0.04 * lift, anchor: .bottom)
            .offset(y: -2 * lift)
    }

    private func sweep(_ progress: Double) -> LinearGradient {
        let fade = 0.3
        let center = progress * (1 + 2 * fade) - fade
        let lower = min(max(center - fade, 0), 1)
        let upper = min(max(center + fade, 0), 1)
        return LinearGradient(
            stops: [
                .init(color: .white, location: lower),
                .init(color: .clear, location: upper),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

/// The three breathing dots shown during an instrumental break. They fill in
/// one by one until the next line starts.
private struct InterludeDots: View {
    let isActive: Bool
    let begin: Double
    let end: Double
    let time: Double

    var body: some View {
        let progress = end > begin ? min(max((time - begin) / (end - begin), 0), 1) : 0
        HStack(spacing: 7) {
            ForEach(0 ..< 3, id: \.self) { index in
                let fill = isActive ? min(max(progress * 3 - Double(index), 0), 1) : 0
                let breathing = isActive ? 1 + 0.15 * sin(time * 2.4 + Double(index) * 0.6) : 0.8
                Circle()
                    .fill(.white.opacity(0.4 + 0.6 * fill))
                    .frame(width: 9, height: 9)
                    .scaleEffect(breathing)
            }
        }
        // Only there during the break itself; before and after, it takes no room.
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: isActive ? 26 : 0)
        .opacity(isActive ? 1 : 0)
        .clipped()
        .animation(.smooth(duration: 0.45), value: isActive)
    }
}

// MARK: - Layout

/// Lays views out left to right and wraps to a new row when one doesn't fit,
/// so a line of lyrics wraps between words and never inside one.
private struct WrappingLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat
    var trailing = false

    private struct Row {
        var range: Range<Int>
        var width: CGFloat
        var height: CGFloat
    }

    private func rows(for subviews: Subviews, maxWidth: CGFloat) -> [Row] {
        var rows: [Row] = []
        var start = 0
        var width: CGFloat = 0
        var height: CGFloat = 0
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if index == start {
                width = size.width
                height = size.height
            } else if width + spacing + size.width > maxWidth {
                rows.append(Row(range: start ..< index, width: width, height: height))
                start = index
                width = size.width
                height = size.height
            } else {
                width += spacing + size.width
                height = max(height, size.height)
            }
        }
        if start < subviews.count {
            rows.append(Row(range: start ..< subviews.count, width: width, height: height))
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(for: subviews, maxWidth: proposal.width ?? .infinity)
        let height = rows.reduce(CGFloat(0)) { $0 + $1.height } + lineSpacing * CGFloat(max(rows.count - 1, 0))
        let width = proposal.width ?? (rows.map(\.width).max() ?? 0)
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(for: subviews, maxWidth: bounds.width) {
            var x = trailing ? bounds.maxX - row.width : bounds.minX
            for index in row.range {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }
}
