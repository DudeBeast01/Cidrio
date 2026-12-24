import SwiftUI
import UIKit
import CidrioKit

struct NowPlayingView: View {
    @Environment(PinnedAlbumsStore.self) private var pinned
    enum Mode {
        case artwork, lyrics, queue
    }

    @Environment(PlayerStore.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State private var mode: Mode = .artwork
    @State private var showDevices = false
    @State private var showInfo = false
    /// The album or artist opened from the menu.
    @State private var destination: AMResource?
    @Namespace private var artworkSpace

    private var palette: [Color] {
        (player.nowPlaying?.artwork?.paletteHex ?? []).map { Color(hex: $0) }
    }

    var body: some View {
        ZStack {
            AmbientBackground(artwork: player.nowPlaying?.artwork, colors: palette)
                .ignoresSafeArea()

            ThemeParticles(theme: AppSettings.shared.activeTheme)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                grabber
                content
                controls
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 20)
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showDevices) { DevicesView() }
        .sheet(isPresented: $showInfo) {
            if let info = player.nowPlaying { SongInfoView(info: info) }
        }
        .sheet(item: $destination) { item in
            NavigationStack {
                ResourceDetailView(resource: item)
                    .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { destination = nil }
                        }
                    }
            }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = AppSettings.shared.keepScreenAwake }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    /// Full screen has no sheet to swipe away, so the grabber is a button
    /// (swiping down also closes it with the zoom transition).
    private var grabber: some View {
        Button { dismiss() } label: {
            Capsule()
                .fill(.white.opacity(0.35))
                .frame(width: 60, height: 4)
                .padding(.vertical, 8)
                .padding(.horizontal, 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close Player")
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch mode {
        case .artwork:
            VStack(spacing: 0) {
                // Full width while playing; paused, it shrinks toward its top
                // edge, as in Apple Music.
                ArtworkView(artwork: player.nowPlaying?.artwork, pixelSize: 1000, cornerRadius: 4)
                    .aspectRatio(1, contentMode: .fit)
                    .matchedGeometryEffect(id: "artwork", in: artworkSpace)
                    .scaleEffect(player.isPlaying ? 1 : 0.756, anchor: .top)
                    .shadow(color: .black.opacity(player.isPlaying ? 0.35 : 0.2), radius: 24, y: 14)
                    .animation(.spring(response: 0.5, dampingFraction: 0.78), value: player.isPlaying)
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
        HStack(spacing: 14) {
            ArtworkView(artwork: player.nowPlaying?.artwork, pixelSize: 240, cornerRadius: 9)
                .frame(width: 72, height: 72)
                .matchedGeometryEffect(id: "artwork", in: artworkSpace)
            titleBlock(size: 20)
            actionButtons
        }
    }

    private func titleBlock(size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                MarqueeText(
                    text: player.nowPlaying?.displayName ?? "Not Playing",
                    font: .system(size: size, weight: .semibold),
                    hugs: true
                )
                if AIPicks.shared.contains(player.nowPlaying) { DJBadge(showsName: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(.smooth, value: AIPicks.shared.contains(player.nowPlaying))
            MarqueeText(
                text: player.nowPlaying?.artistName ?? "Play something in Cider",
                font: .system(size: size)
            )
            .foregroundStyle(.white.opacity(0.6))
        }
    }

    /// Plain star and three dots, with no backgrounds, as in Apple Music.
    private var actionButtons: some View {
        HStack(spacing: 12) {
            Button {
                player.toggleFavorite()
            } label: {
                Image(systemName: (player.nowPlaying?.inFavorites ?? false) ? "star.fill" : "star")
                    .font(.system(size: 24))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Favourite")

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
                if let info = player.nowPlaying {
                    Button { showInfo = true } label: {
                        Label("Song Info", systemImage: "info.circle")
                    }
                    if let songID = info.catalogSongID, let music = player.music {
                        Button {
                            Task { destination = await music.albumAndArtist(ofSongID: songID).album }
                        } label: {
                            Label("Go to Album", systemImage: "square.stack")
                        }
                        Button {
                            Task { destination = await music.albumAndArtist(ofSongID: songID).artist }
                        } label: {
                            Label("Go to Artist", systemImage: "music.mic")
                        }
                    }
                }
                if let info = player.nowPlaying, let id = info.playParams?.id {
                    let song = AMResource(id: id, type: "songs", attributes: info)
                    Button { pinned.toggle(song) } label: {
                        Label(pinned.isPinned(song) ? "Unpin Song" : "Pin Song",
                              systemImage: pinned.isPinned(song) ? "pin.slash" : "pin")
                    }
                }
                if let name = player.nowPlaying?.displayName {
                    ShareLink(item: "\(name) \u{2013} \(player.nowPlaying?.artistName ?? "")") {
                        Label("Share Song", systemImage: "square.and.arrow.up")
                    }
                }
                Menu {
                    ForEach([5, 15, 30, 45, 60], id: \.self) { minutes in
                        Button("\(minutes) minutes") { player.startSleepTimer(minutes: minutes) }
                    }
                    Button("End of Song") { player.startSleepTimer(minutes: nil) }
                    if player.sleepTimerActive {
                        Button("Turn Off", role: .destructive) { player.cancelSleepTimer() }
                    }
                } label: {
                    Label(player.sleepTimerActive ? "Sleep Timer On" : "Sleep Timer", systemImage: "moon.zzz")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 22, weight: .bold))
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("More")
        }
        .fixedSize()
    }

    // MARK: - Controls

    /// Spaced to match Apple Music's player from the bottom up, so the
    /// controls sit in the same place whether artwork, lyrics or the queue
    /// is showing.
    private var controls: some View {
        VStack(spacing: 0) {
            if mode == .artwork {
                HStack(spacing: 12) {
                    titleBlock(size: 22)
                    actionButtons
                }
                .padding(.bottom, 19)
            }
            ScrubberView()
            transport
                .padding(.top, 26)
            VolumeRow()
                .padding(.top, 46)
            bottomBar
                .padding(.top, 16)
        }
        .padding(.top, 16)
    }

    private var transport: some View {
        HStack {
            Button { player.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: 34))
            }
            Spacer()
            Button { player.togglePlay() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 46))
                    .frame(width: 44)
                    .contentTransition(.symbolEffect(.replace))
            }
            Spacer()
            Button { player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 34))
            }
        }
        .padding(.horizontal, 28)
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
        .padding(.horizontal, 28)
    }

    private func toggle(_ target: Mode) {
        withAnimation(.smooth(duration: 0.5)) {
            mode = (mode == target) ? .artwork : target
        }
    }

    /// An icon that sits in a light circle while its view is open.
    private func bottomButton(
        _ symbol: String,
        active: Bool = false,
        enabled: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 21))
                .foregroundStyle(active ? Color.black.opacity(0.55) : Color.white.opacity(0.62))
                .frame(width: 40, height: 40)
                .background(Circle().fill(active ? Color.white.opacity(0.45) : Color.clear))
                .frame(width: 44, height: 44)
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
                Capsule().fill(.white.opacity(0.22))
                Capsule()
                    .fill(.white.opacity(0.62))
                    .frame(width: geometry.size.width * min(max(value, 0), 1))
            }
            .frame(height: dragging ? 12 : 7)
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
                ZStack {
                    HStack {
                        Text(formatTime(position))
                        Spacer()
                        Text("\u{2212}" + formatTime(max(0, duration - position)))
                    }
                    if AppSettings.shared.showQualityBadge, let badge = player.nowPlaying?.qualityBadge {
                        Text(badge)
                            .font(.system(size: 15, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(.white.opacity(0.14), in: .rect(cornerRadius: 9))
                    }
                }
                .font(.system(size: 16, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.5))
            }
        }
    }
}

struct VolumeRow: View {
    @Environment(PlayerStore.self) private var player

    var body: some View {
        @Bindable var player = player
        HStack(spacing: 4) {
            Image(systemName: "speaker.fill")
                .frame(width: 22, alignment: .leading)
            ThinSlider(value: $player.volume) { editing in
                if !editing { player.commitVolume() }
            }
            Image(systemName: "speaker.wave.3.fill")
                .frame(width: 28, alignment: .trailing)
        }
        .font(.system(size: 15))
        .foregroundStyle(.white.opacity(0.5))
    }
}

// MARK: - Queue

private struct QueueRow: Identifiable {
    let id: String
    let index: Int
    let song: AMResource
}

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
                    ForEach(rows) { entry in
                        let index = entry.index
                        let item = entry.song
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
        .animation(.smooth, value: rows.map(\.id))
        .task { await player.refreshQueue() }
    }

    /// A row keeps its identity when it moves, so it slides to its new place
    /// instead of its text changing where it sits. The count tells apart a
    /// song that is queued twice.
    private var rows: [QueueRow] {
        var seen: [String: Int] = [:]
        return player.upNext.enumerated().map { index, song in
            seen[song.id, default: 0] += 1
            return QueueRow(id: "\(song.id)#\(seen[song.id] ?? 1)", index: index, song: song)
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Playing Next")
                    .font(.title3.bold())
                if let index = player.currentQueueIndex, player.queue.count > 1 {
                    Text("Song \(index + 1) of \(player.queue.count)")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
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
                .foregroundStyle(on ? Accent.onFill : .white)
        }
        .buttonStyle(.plain)
        .glassCircle(tint: on ? Color.accentColor.opacity(0.85) : nil)
    }

    private func row(_ item: AMResource) -> some View {
        HStack(spacing: 12) {
            ArtworkView(artwork: item.attributes?.artwork, pixelSize: 120, cornerRadius: 6)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(item.title).lineLimit(1)
                    if AIPicks.shared.contains(item) { DJBadge() }
                }
                Text(item.attributes?.artistName ?? "")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
        }
        .listRowBackground(Color.clear)
    }
}
