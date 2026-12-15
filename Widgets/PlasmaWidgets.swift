import SwiftUI
import WidgetKit
import ActivityKit
import AppIntents

@main
struct PlasmaWidgets: WidgetBundle {
    var body: some Widget {
        NowPlayingWidget()
        NowPlayingLiveActivity()
    }
}

// MARK: - Home Screen widget

struct NowPlayingEntry: TimelineEntry {
    let date: Date
    let snapshot: NowPlayingSnapshot?
    let artwork: UIImage?
}

struct NowPlayingProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowPlayingEntry {
        NowPlayingEntry(
            date: .now,
            snapshot: NowPlayingSnapshot(title: "Song Title", artist: "Artist", album: "Album",
                                         isPlaying: true, duration: 200, position: 60, updated: .now),
            artwork: nil
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (NowPlayingEntry) -> Void) {
        completion(load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowPlayingEntry>) -> Void) {
        completion(Timeline(entries: [load()], policy: .after(.now.addingTimeInterval(15 * 60))))
    }

    private func load() -> NowPlayingEntry {
        NowPlayingEntry(
            date: .now,
            snapshot: SharedStore.read(),
            artwork: SharedStore.readArtwork().flatMap { UIImage(data: $0) }
        )
    }
}

struct NowPlayingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NowPlayingWidget", provider: NowPlayingProvider()) { entry in
            NowPlayingWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    ZStack {
                        if let art = entry.artwork {
                            Image(uiImage: art).resizable().scaledToFill().blur(radius: 30)
                            Color.black.opacity(0.35)
                        } else {
                            Color(red: 0.08, green: 0.12, blue: 0.2)
                        }
                    }
                }
        }
        .configurationDisplayName("Now Playing")
        .description("What's playing on your computer.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct NowPlayingWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NowPlayingEntry

    var body: some View {
        if let song = entry.snapshot {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top) {
                        ArtworkTile(image: entry.artwork, size: 56)
                        Spacer()
                        StateIcon(playing: song.isPlaying)
                    }
                    Spacer(minLength: 0)
                    Text(song.title).font(.headline).lineLimit(2)
                    Text(song.artist).font(.subheadline).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                }
                .foregroundStyle(.white)
            } else {
                HStack(spacing: 14) {
                    ArtworkTile(image: entry.artwork, size: 110)
                    VStack(alignment: .leading, spacing: 4) {
                        StateIcon(playing: song.isPlaying)
                        Spacer(minLength: 0)
                        Text(song.title).font(.title3.weight(.semibold)).lineLimit(2)
                        Text(song.artist).font(.subheadline).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                        Text(song.album).font(.caption).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.white)
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "music.note").font(.largeTitle)
                Text("Nothing Playing").font(.headline)
                Text("Open Plasma to connect").font(.caption).foregroundStyle(.white.opacity(0.6))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct StateIcon: View {
    let playing: Bool
    var body: some View {
        Image(systemName: playing ? "waveform" : "pause.fill")
            .font(.system(size: 16, weight: .semibold))
            .symbolEffect(.variableColor.iterative, isActive: playing)
    }
}

private struct ArtworkTile: View {
    let image: UIImage?
    let size: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Color.white.opacity(0.15)
                    Image(systemName: "music.note").foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.14, style: .continuous))
    }
}

// MARK: - Live Activity

struct NowPlayingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PlasmaActivityAttributes.self) { context in
            LockScreenView(state: context.state)
                .padding(16)
                .activityBackgroundTint(Color.black.opacity(0.45))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ArtworkTile(image: artwork(), size: 52)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.title).font(.headline).lineLimit(1)
                        Text(context.state.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 10) {
                        ActivityProgress(state: context.state)
                        ActivityControls(state: context.state)
                    }
                }
            } compactLeading: {
                ArtworkTile(image: artwork(), size: 22)
            } compactTrailing: {
                Image(systemName: context.state.isPlaying ? "waveform" : "pause.fill")
                    .foregroundStyle(.tint)
            } minimal: {
                ArtworkTile(image: artwork(), size: 22)
            }
        }
    }

    private func artwork() -> UIImage? {
        SharedStore.readArtwork().flatMap { UIImage(data: $0) }
    }
}

private struct LockScreenView: View {
    let state: PlasmaActivityAttributes.ContentState

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                ArtworkTile(
                    image: SharedStore.readArtwork().flatMap { UIImage(data: $0) },
                    size: 58
                )
                .id(state.artworkVersion)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.title).font(.headline).lineLimit(1)
                    Text(state.artist).font(.subheadline).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: state.isPlaying ? "waveform" : "pause.fill")
                    .symbolEffect(.variableColor.iterative, isActive: state.isPlaying)
            }
            ActivityProgress(state: state)
            ActivityControls(state: state)
        }
        .foregroundStyle(.white)
    }
}

private struct ActivityProgress: View {
    let state: PlasmaActivityAttributes.ContentState

    var body: some View {
        if state.isPlaying, state.duration > 0 {
            let start = state.updated.addingTimeInterval(-state.position)
            let end = start.addingTimeInterval(state.duration)
            ProgressView(timerInterval: start ... end, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .tint(.white)
        } else {
            ProgressView(value: min(state.position, max(state.duration, 1)), total: max(state.duration, 1))
                .tint(.white.opacity(0.7))
        }
    }
}

private struct ActivityControls: View {
    let state: PlasmaActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 40) {
            Button(intent: PreviousTrackActivityIntent()) {
                Image(systemName: "backward.fill").font(.title3)
            }
            Button(intent: TogglePlaybackActivityIntent()) {
                Image(systemName: state.isPlaying ? "pause.fill" : "play.fill").font(.title2)
            }
            Button(intent: NextTrackActivityIntent()) {
                Image(systemName: "forward.fill").font(.title3)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }
}
