import SwiftUI
import PlasmaKit

struct NowPlayingView: View {
    enum Mode {
        case artwork, lyrics, queue
    }

    @Environment(PlayerStore.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State private var mode: Mode = .artwork
    @State private var showDevices = false
    @Namespace private var artworkSpace

    private var palette: [Color] {
        (player.nowPlaying?.artwork?.paletteHex ?? []).map { Color(hex: $0) }
    }

    var body: some View {
        ZStack {
            AmbientBackground(colors: palette)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Full screen has no sheet to swipe away, so the grabber is a
                // button (swiping down also closes it with the zoom transition).
                Button { dismiss() } label: {
                    Capsule()
                        .fill(.white.opacity(0.4))
                        .frame(width: 40, height: 5)
                        .padding(.vertical, 12)
                        .padding(.horizontal, 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close Player")
                .padding(.bottom, 2)

                content
                controls
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showDevices) { DevicesView() }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch mode {
        case .artwork:
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ArtworkView(artwork: player.nowPlaying?.artwork, pixelSize: 1000, cornerRadius: 14)
                    .matchedGeometryEffect(id: "artwork", in: artworkSpace)
                    .scaleEffect(player.isPlaying ? 1 : 0.86)
                    .shadow(color: .black.opacity(0.35), radius: 30, y: 18)
                    .animation(.spring(response: 0.5, dampingFraction: 0.75), value: player.isPlaying)
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
        case .lyrics:
            VStack(spacing: 12) {
                header
                LyricsView()
            }
            .frame(maxHeight: .infinity)
        case .queue:
            VStack(spacing: 12) {
                header
                QueueView()
            }
            .frame(maxHeight: .infinity)
        }
    }

    /// The small artwork row that replaces the big artwork behind lyrics and the queue.
    private var header: some View {
        HStack(spacing: 12) {
            ArtworkView(artwork: player.nowPlaying?.artwork, pixelSize: 200, cornerRadius: 8)
                .frame(width: 56, height: 56)
                .matchedGeometryEffect(id: "artwork", in: artworkSpace)
            titleBlock(large: false)
            Spacer(minLength: 0)
            actionButtons
        }
    }

    private func titleBlock(large: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            MarqueeText(
                text: player.nowPlaying?.displayName ?? "Not Playing",
                font: large ? .title3.weight(.semibold) : .headline
            )
            MarqueeText(
                text: player.nowPlaying?.artistName ?? "Play something in Cider",
                font: large ? .title3 : .subheadline
            )
            .foregroundStyle(.white.opacity(0.6))
        }
    }

    private var actionButtons: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    player.toggleFavorite()
                } label: {
                    Image(systemName: (player.nowPlaying?.inFavorites ?? false) ? "star.fill" : "star")
                        .font(.body.weight(.semibold))
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .glassCircle()

                Menu {
                    Button {
                        player.addToLibrary()
                    } label: {
                        Label("Add to Library", systemImage: "plus")
                    }
                    .disabled(player.nowPlaying?.inLibrary == true)
                    Button {
                        player.suggestLess()
                    } label: {
                        Label("Suggest Less Like This", systemImage: "hand.thumbsdown")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .glassCircle()
            }
        }
    }

    // MARK: - Controls

    private var controls: some View {
        VStack(spacing: 22) {
            if mode == .artwork {
                HStack(spacing: 12) {
                    titleBlock(large: true)
                    Spacer(minLength: 0)
                    actionButtons
                }
            }
            ScrubberView()
            transport
            VolumeRow()
            bottomBar
        }
        .padding(.top, 16)
    }

    private var transport: some View {
        HStack(spacing: 40) {
            Button { player.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: 34))
            }
            Button { player.togglePlay() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 48))
                    .frame(width: 60)
                    .contentTransition(.symbolEffect(.replace))
            }
            Button { player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 34))
            }
        }
        .buttonStyle(TransportButtonStyle())
    }

    private var bottomBar: some View {
        HStack {
            bottomButton(
                mode == .lyrics ? "quote.bubble.fill" : "quote.bubble",
                active: mode == .lyrics,
                enabled: player.nowPlaying?.hasLyrics != false
            ) { toggle(.lyrics) }
            Spacer()
            bottomButton("desktopcomputer") { showDevices = true }
            Spacer()
            bottomButton("list.bullet", active: mode == .queue) { toggle(.queue) }
        }
        .padding(.horizontal, 24)
    }

    private func toggle(_ target: Mode) {
        withAnimation(.smooth(duration: 0.5)) {
            mode = (mode == target) ? .artwork : target
        }
    }

    private func bottomButton(
        _ symbol: String,
        active: Bool = false,
        enabled: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3)
                .frame(width: 56, height: 40)
                .background(active ? Color.white.opacity(0.25) : Color.clear, in: .rect(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.35)
        .disabled(!enabled)
    }
}

/// Apple Music's transport buttons: no background, but a soft highlight and
/// a small squeeze while pressed.
struct TransportButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(10)
            .background(
                Circle().fill(.white.opacity(configuration.isPressed ? 0.22 : 0))
            )
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

// MARK: - Scrubber and volume

/// Apple Music's slim bar: a thin track that thickens while you drag.
struct ThinSlider: View {
    /// 0 to 1.
    @Binding var value: Double
    var onEditingChanged: (Bool) -> Void = { _ in }

    @State private var dragging = false

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.3))
                Capsule()
                    .fill(.white.opacity(0.9))
                    .frame(width: geometry.size.width * min(max(value, 0), 1))
            }
            .frame(height: dragging ? 12 : 6)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if !dragging {
                            dragging = true
                            onEditingChanged(true)
                        }
                        value = min(max(drag.location.x / max(geometry.size.width, 1), 0), 1)
                    }
                    .onEnded { _ in
                        dragging = false
                        onEditingChanged(false)
                    }
            )
            .animation(.snappy(duration: 0.15), value: dragging)
        }
        .frame(height: 24)
    }
}

struct ScrubberView: View {
    @Environment(PlayerStore.self) private var player
    @State private var scrubbing = false
    @State private var scrubValue = 0.0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let duration = max(player.duration, 1)
            let position = scrubbing ? scrubValue : min(player.position(at: context.date), duration)
            VStack(spacing: 2) {
                ThinSlider(
                    value: Binding(
                        get: { position / duration },
                        set: { scrubValue = $0 * duration }
                    ),
                    onEditingChanged: { editing in
                        if editing {
                            scrubValue = position
                            scrubbing = true
                        } else {
                            player.seek(to: scrubValue)
                            scrubbing = false
                        }
                    }
                )
                HStack {
                    Text(formatTime(position))
                    Spacer()
                    if let badge = player.nowPlaying?.qualityBadge {
                        Text(badge)
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.white.opacity(0.25), in: .rect(cornerRadius: 4))
                    }
                    Spacer()
                    Text("-" + formatTime(max(0, duration - position)))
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
            ThinSlider(value: $player.volume) { editing in
                if !editing { player.commitVolume() }
            }
            Image(systemName: "speaker.wave.3.fill")
        }
        .font(.footnote)
        .foregroundStyle(.white.opacity(0.7))
    }
}

// MARK: - Queue

struct QueueView: View {
    @Environment(PlayerStore.self) private var player

    var body: some View {
        List {
            Section {
                if player.upNext.isEmpty {
                    Text("Nothing queued.")
                        .foregroundStyle(.white.opacity(0.6))
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(Array(player.upNext.enumerated()), id: \.offset) { index, item in
                        row(item)
                            .contextMenu {
                                Button(role: .destructive) {
                                    player.removeUpNext(at: index)
                                } label: {
                                    Label("Remove", systemImage: "minus.circle")
                                }
                            }
                    }
                    .onMove { source, destination in
                        guard let from = source.first else { return }
                        player.moveUpNext(from: from, to: destination > from ? destination - 1 : destination)
                    }
                }
            } header: {
                header
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, .constant(.active))
        .task { await player.refreshQueue() }
    }

    private var header: some View {
        HStack {
            Text("Playing Next")
                .font(.title3.bold())
            Spacer()
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    modeButton("shuffle", on: player.shuffleOn) { player.toggleShuffle() }
                    modeButton(player.repeatMode == 1 ? "repeat.1" : "repeat", on: player.repeatMode != 0) {
                        player.cycleRepeat()
                    }
                }
            }
        }
        .textCase(nil)
        .foregroundStyle(.white)
        .padding(.vertical, 4)
    }

    private func modeButton(_ symbol: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .frame(width: 34, height: 34)
        }
        .buttonStyle(.plain)
        .glassCircle(tint: on ? Color.accentColor.opacity(0.85) : nil)
    }

    private func row(_ item: AMResource) -> some View {
        HStack(spacing: 12) {
            ArtworkView(artwork: item.attributes?.artwork, pixelSize: 120, cornerRadius: 6)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).lineLimit(1)
                Text(item.attributes?.artistName ?? "")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
        }
        .listRowBackground(Color.clear)
    }
}
