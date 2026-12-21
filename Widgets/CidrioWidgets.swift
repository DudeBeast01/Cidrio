import SwiftUI
import WidgetKit
import AppIntents

@main
struct CidrioWidgets: WidgetBundle {
    var body: some Widget {
        NowPlayingWidget()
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
                Text("Open Cidrio to connect").font(.caption).foregroundStyle(.white.opacity(0.6))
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
