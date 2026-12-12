import SwiftUI
import JackdawKit

struct NowPlayingView: View {
    enum Mode {
        case artwork, lyrics, queue
    }

    @Environment(PlayerStore.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State private var mode: Mode = .artwork

    private var palette: [Color] {
        (player.nowPlaying?.artwork?.paletteHex ?? []).map { Color(hex: $0) }
    }

    var body: some View {
        ZStack {
            AmbientBackground(colors: palette)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Capsule()
                    .fill(.white.opacity(0.4))
                    .frame(width: 40, height: 5)
                    .padding(.top, 8)

                Group {
                    switch mode {
                    case .artwork: artworkPage
                    case .lyrics: LyricsView()
                    case .queue: QueueView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if mode != .artwork {
                    compactHeader
                }

                ScrubberView()
                transport
                VolumeRow()
                bottomBar
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
    }

    // MARK: - Pieces

    private var artworkPage: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)
            ArtworkView(artwork: player.nowPlaying?.artwork, pixelSize: 1000, cornerRadius: 22)
                .scaleEffect(player.isPlaying ? 1 : 0.86)
                .shadow(color: .black.opacity(0.4), radius: 30, y: 18)
                .animation(.spring(response: 0.5, dampingFraction: 0.75), value: player.isPlaying)
            titleRow
            Spacer(minLength: 0)
        }
    }

    private var titleRow: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(player.nowPlaying?.displayName ?? "Not Playing")
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                Text(player.nowPlaying?.artistName ?? "Open Cider and play something")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            favoriteButton
        }
    }

    private var compactHeader: some View {
        HStack(spacing: 12) {
            ArtworkView(artwork: player.nowPlaying?.artwork, pixelSize: 160, cornerRadius: 8)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 1) {
                Text(player.nowPlaying?.displayName ?? "Not Playing")
                    .font(.headline)
                    .lineLimit(1)
                Text(player.nowPlaying?.artistName ?? "")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            favoriteButton
        }
    }

    private var favoriteButton: some View {
        Button {
            player.toggleFavorite()
        } label: {
            Image(systemName: (player.nowPlaying?.inFavorites ?? false) ? "heart.fill" : "heart")
                .font(.title3)
                .frame(width: 44, height: 44)
        }
        .glassCircle()
    }

    private var transport: some View {
        HStack(spacing: 44) {
            Button { player.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: 30))
            }
            Button { player.togglePlay() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 42))
                    .frame(width: 60)
            }
            Button { player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 30))
            }
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
    }

    private var bottomBar: some View {
        GlassEffectContainer(spacing: 14) {
            HStack(spacing: 14) {
                bottomButton("quote.bubble", active: mode == .lyrics) {
                    mode = (mode == .lyrics) ? .artwork : .lyrics
                }
                bottomButton(
                    "shuffle",
                    active: player.shuffleOn
                ) { player.toggleShuffle() }
                bottomButton(
                    player.repeatMode == 1 ? "repeat.1" : "repeat",
                    active: player.repeatMode != 0
                ) { player.cycleRepeat() }
                bottomButton("list.bullet", active: mode == .queue) {
                    mode = (mode == .queue) ? .artwork : .queue
                }
            }
        }
    }

    private func bottomButton(_ symbol: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.headline)
                .frame(width: 52, height: 44)
        }
        .buttonStyle(.plain)
        .glassCapsule(tint: active ? Theme.magenta.opacity(0.7) : nil, interactive: true)
    }
}

struct ScrubberView: View {
    @Environment(PlayerStore.self) private var player
    @State private var scrubbing = false
    @State private var scrubValue = 0.0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let position = scrubbing ? scrubValue : player.position(at: context.date)
            VStack(spacing: 4) {
                Slider(
                    value: Binding(get: { position }, set: { scrubValue = $0 }),
                    in: 0 ... max(player.duration, 1)
                ) { editing in
                    if editing {
                        scrubValue = player.position(at: Date())
                        scrubbing = true
                    } else {
                        player.seek(to: scrubValue)
                        scrubbing = false
                    }
                }
                HStack {
                    Text(formatTime(position))
                    Spacer()
                    Text("-" + formatTime(max(0, player.duration - position)))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.white.opacity(0.6))
            }
        }
    }
}

struct VolumeRow: View {
    @Environment(PlayerStore.self) private var player

    var body: some View {
        @Bindable var player = player
        HStack(spacing: 10) {
            Image(systemName: "speaker.fill")
            Slider(value: $player.volume, in: 0 ... 1) { editing in
                if !editing { player.commitVolume() }
            }
            Image(systemName: "speaker.wave.3.fill")
        }
        .font(.footnote)
        .foregroundStyle(.white.opacity(0.7))
    }
}

// MARK: - Lyrics

struct LyricsView: View {
    @Environment(PlayerStore.self) private var player
    @State private var activeIndex: Int?
    /// False while the person scrolls the lyrics by hand. Playback stops
    /// pulling the list until they've been idle for a moment.
    @State private var followsPlayback = true
    @State private var resumeTask: Task<Void, Never>?
    private let timer = Timer.publish(every: 0.12, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            switch player.lyricsState {
            case .ready:
                if let lyrics = player.lyrics { lines(lyrics) }
            case .loading:
                ProgressView().tint(.white)
            case .idle, .unavailable:
                ContentUnavailableView(
                    "No Lyrics",
                    systemImage: "quote.bubble",
                    description: Text("Lyrics aren't available for this song.")
                )
            }
        }
    }

    private func lines(_ lyrics: Lyrics) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 26) {
                    ForEach(lyrics.lines) { line in
                        LyricLineView(line: line, distance: distance(from: line, in: lyrics))
                            .id(line.id)
                            .onTapGesture {
                                guard lyrics.isTimed else { return }
                                player.seek(to: line.begin)
                                scroll(proxy, to: line.id)
                            }
                    }
                }
                .padding(.vertical, 100)
            }
            .mask(fade)
            .onReceive(timer) { _ in
                guard lyrics.isTimed else { return }
                let next = lyrics.currentLineIndex(at: player.position(at: Date()))
                if next != activeIndex { activeIndex = next }
            }
            .onChange(of: activeIndex) { _, index in
                guard followsPlayback, let index else { return }
                scroll(proxy, to: index)
            }
            .onChange(of: followsPlayback) { _, follows in
                guard follows, let activeIndex else { return }
                scroll(proxy, to: activeIndex)
            }
            .onChange(of: lyrics) { _, newLyrics in
                activeIndex = newLyrics.currentLineIndex(at: player.position(at: Date()))
                if let activeIndex { proxy.scrollTo(activeIndex, anchor: .center) }
            }
            .onAppear {
                guard lyrics.isTimed else { return }
                activeIndex = lyrics.currentLineIndex(at: player.position(at: Date()))
                if let activeIndex { proxy.scrollTo(activeIndex, anchor: .center) }
            }
            .onDisappear { resumeTask?.cancel() }
            .onScrollPhaseChange { _, phase in
                switch phase {
                case .tracking, .interacting, .decelerating:
                    followsPlayback = false
                    resumeTask?.cancel()
                case .idle:
                    guard !followsPlayback else { break }
                    resumeTask?.cancel()
                    resumeTask = Task {
                        try? await Task.sleep(for: .seconds(2.5))
                        guard !Task.isCancelled else { return }
                        followsPlayback = true
                    }
                default:
                    break
                }
            }
        }
    }

    /// How many lines `line` sits from the one being sung (0 = active).
    /// Before the first line starts, line 0 counts as "next".
    private func distance(from line: LyricLine, in lyrics: Lyrics) -> Int {
        guard lyrics.isTimed else { return 0 }
        return abs(line.id - (activeIndex ?? -1))
    }

    private func scroll(_ proxy: ScrollViewProxy, to id: Int) {
        withAnimation(.spring(response: 0.55, dampingFraction: 0.88)) {
            proxy.scrollTo(id, anchor: .center)
        }
    }

    private var fade: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.14),
                .init(color: .black, location: 0.82),
                .init(color: .clear, location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

struct LyricLineView: View {
    @Environment(PlayerStore.self) private var player
    let line: LyricLine
    /// 0 for the line being sung, 1 for the next one, and so on.
    let distance: Int

    private var isActive: Bool { distance == 0 }
    /// Distance past the active line, used to fade the rest out.
    private var falloff: CGFloat { CGFloat(max(0, distance - 1)) }

    var body: some View {
        Group {
            if isActive && !line.words.isEmpty {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    Text(filled(at: player.position(at: context.date)))
                }
            } else {
                Text(line.text)
                    .foregroundStyle(.white.opacity(isActive ? 1 : max(0.22, 0.5 - Double(falloff) * 0.07)))
            }
        }
        .font(.system(size: 30, weight: .bold))
        .frame(maxWidth: .infinity, alignment: .leading)
        .scaleEffect(isActive ? 1 : max(0.9, 0.94 - falloff * 0.006), anchor: .leading)
        .blur(radius: isActive ? 0 : min(3, 1 + falloff * 0.3))
        .shadow(color: .white.opacity(isActive ? 0.16 : 0), radius: 18)
        .animation(.smooth(duration: 0.35), value: distance)
    }

    /// Word-by-word karaoke fill: each word brightens smoothly while it's sung.
    private func filled(at time: Double) -> AttributedString {
        var result = AttributedString()
        for word in line.words {
            var part = AttributedString(word.text)
            part.foregroundColor = Color.white.opacity(0.35 + 0.65 * word.sungProgress(at: time))
            result += part
        }
        return result
    }
}

// MARK: - Queue

struct QueueView: View {
    @Environment(PlayerStore.self) private var player

    var body: some View {
        List {
            if let current = player.nowPlaying {
                Section("Now Playing") {
                    row(title: current.displayName, subtitle: current.artistName ?? "", artwork: current.artwork)
                }
            }
            Section("Up Next") {
                if player.upNext.isEmpty {
                    Text("Nothing queued.")
                        .foregroundStyle(.white.opacity(0.6))
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(Array(player.upNext.enumerated()), id: \.offset) { _, item in
                        row(
                            title: item.title,
                            subtitle: item.attributes?.artistName ?? "",
                            artwork: item.attributes?.artwork
                        )
                    }
                    .onMove { source, destination in
                        guard let from = source.first else { return }
                        player.moveUpNext(from: from, to: destination > from ? destination - 1 : destination)
                    }
                    .onDelete { offsets in
                        for index in offsets.sorted(by: >) { player.removeUpNext(at: index) }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, .constant(.active))
        .task { await player.refreshQueue() }
    }

    private func row(title: String, subtitle: String, artwork: Artwork?) -> some View {
        HStack(spacing: 12) {
            ArtworkView(artwork: artwork, pixelSize: 120, cornerRadius: 6)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).lineLimit(1)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
        }
        .listRowBackground(Color.clear)
    }
}
