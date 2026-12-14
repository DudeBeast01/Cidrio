import SwiftUI
import PlasmaKit

extension AMResource {
    /// Albums, playlists and artists open a detail screen; everything else plays.
    var opensDetail: Bool {
        switch kind {
        case .album, .playlist, .artist: return true
        default: return false
        }
    }
}

enum ResourceGrid {
    /// Two columns, as in Apple Music's Library.
    static let columns = [
        GridItem(.flexible(), spacing: 16, alignment: .top),
        GridItem(.flexible(), spacing: 16, alignment: .top),
    ]
}

/// Play / Play Next / Play Later and pinning, shared by tiles, rows and tracks.
struct ResourceMenu: View {
    @Environment(PlayerStore.self) private var player
    @Environment(PinnedAlbumsStore.self) private var pinned
    let resource: AMResource

    var body: some View {
        Button { player.play(resource) } label: {
            Label("Play", systemImage: "play.fill")
        }
        if resource.kind != .artist {
            Button { player.playNext(resource) } label: {
                Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
            }
            Button { player.playLater(resource) } label: {
                Label("Play Later", systemImage: "text.line.last.and.arrowtriangle.forward")
            }
        }
        if resource.kind == .album {
            let isPinned = pinned.isPinned(resource)
            Button { pinned.toggle(resource) } label: {
                Label(isPinned ? "Unpin Album" : "Pin Album",
                      systemImage: isPinned ? "pin.slash" : "pin")
            }
        }
    }
}

/// Artwork with a title and subtitle under it. A fixed `width` is for
/// horizontal shelves; nil fills a grid column.
struct ResourceTile: View {
    @Environment(PlayerStore.self) private var player
    let resource: AMResource
    var width: CGFloat? = 160

    var body: some View {
        Group {
            if resource.opensDetail {
                NavigationLink(value: resource) { content }
            } else {
                Button { player.play(resource) } label: { content }
            }
        }
        .buttonStyle(.plain)
        .contextMenu { ResourceMenu(resource: resource) }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            ArtworkView(
                artwork: resource.attributes?.artwork,
                pixelSize: Int((width ?? 180) * 3),
                cornerRadius: resource.kind == .artist ? 500 : 10
            )
            .padding(.bottom, 2)
            Text(resource.title)
                .font(.subheadline)
                .lineLimit(1)
            Text(resource.subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: width, alignment: .leading)
    }
}

/// A list row with artwork.
struct ResourceRow: View {
    @Environment(PlayerStore.self) private var player
    let resource: AMResource

    var body: some View {
        Group {
            if resource.opensDetail {
                NavigationLink(value: resource) { content }
            } else {
                Button { player.play(resource) } label: { content }
            }
        }
        .buttonStyle(.plain)
        .contextMenu { ResourceMenu(resource: resource) }
    }

    private var content: some View {
        HStack(spacing: 12) {
            ArtworkView(
                artwork: resource.attributes?.artwork,
                pixelSize: 160,
                cornerRadius: resource.kind == .artist ? 500 : 6
            )
            .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(resource.title)
                    .lineLimit(1)
                if !resource.subtitle.isEmpty {
                    Text(resource.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if resource.opensDetail {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
    }
}

/// One song in an album or playlist: its number (or artwork), title, and a
/// waveform while it is the song playing.
private struct TrackRow: View {
    @Environment(PlayerStore.self) private var player
    let track: AMResource
    /// Shown instead of artwork, as on album pages.
    var number: Int?

    var body: some View {
        HStack(spacing: 4) {
            Button {
                player.play(track)
            } label: {
                HStack(spacing: 12) {
                    leading
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .lineLimit(1)
                            .foregroundStyle(player.isCurrent(track) ? Color.accentColor : .primary)
                        if number == nil {
                            Text(track.attributes?.artistName ?? "")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                ResourceMenu(resource: track)
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(.secondary)
                    .frame(width: 40, height: 40)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var leading: some View {
        if player.isCurrent(track) {
            Image(systemName: "waveform")
                .foregroundStyle(Color.accentColor)
                .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                .frame(width: number == nil ? 48 : 28)
        } else if let number {
            Text("\(number)")
                .font(.body.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 28)
        } else {
            ArtworkView(artwork: track.attributes?.artwork, pixelSize: 120, cornerRadius: 6)
                .frame(width: 48, height: 48)
        }
    }
}

/// An album, playlist or artist, laid out like Apple Music's pages.
struct ResourceDetailView: View {
    @Environment(PlayerStore.self) private var player
    let resource: AMResource

    @State private var children: [AMResource] = []
    @State private var isLoading = true
    @State private var failure: String?

    private var isArtist: Bool { resource.kind == .artist }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                if isLoading {
                    ProgressView().padding(.top, 40)
                } else if let failure {
                    Text(failure)
                        .foregroundStyle(.secondary)
                        .padding()
                } else if isArtist {
                    LazyVGrid(columns: ResourceGrid.columns, spacing: 20) {
                        ForEach(Array(children.enumerated()), id: \.offset) { _, album in
                            ResourceTile(resource: album, width: nil)
                        }
                    }
                    .padding()
                } else {
                    tracks
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 4) {
            ArtworkView(
                artwork: resource.attributes?.artwork,
                pixelSize: 900,
                cornerRadius: isArtist ? 500 : 12
            )
            .frame(width: 270, height: 270)
            .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
            .padding(.top, 8)
            .padding(.bottom, 14)

            Text(resource.title)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .lineLimit(2)
            if !isArtist, !resource.subtitle.isEmpty {
                Text(resource.subtitle)
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
            }
            if !caption.isEmpty {
                Text(caption)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            if !isArtist {
                HStack(spacing: 12) {
                    actionButton("Play", symbol: "play.fill") { player.play(resource) }
                    actionButton("Shuffle", symbol: "shuffle") { player.playShuffled(resource) }
                }
                .padding(.top, 14)
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 16)
    }

    private func actionButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(Color.accentColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color(.secondarySystemFill), in: .rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    /// "Genre · Year" for an album.
    private var caption: String {
        guard resource.kind == .album else { return "" }
        let attributes = resource.attributes
        let year = attributes?.releaseDate.map { String($0.prefix(4)) }
        return [attributes?.genreNames?.first, year]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    // MARK: - Tracks

    private var tracks: some View {
        LazyVStack(spacing: 0) {
            Divider()
            ForEach(Array(children.enumerated()), id: \.offset) { index, track in
                TrackRow(
                    track: track,
                    number: resource.kind == .album ? (track.attributes?.trackNumber ?? index + 1) : nil
                )
                Divider()
                    .padding(.leading, resource.kind == .album ? 56 : 76)
            }
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
        }
    }

    /// Release date, then song count and length, as at the foot of an Apple Music album.
    private var footer: String? {
        guard !children.isEmpty else { return nil }
        var lines: [String] = []
        if let release = releaseDate { lines.append(release) }
        let count = children.count
        var summary = "\(count) \(count == 1 ? "song" : "songs")"
        let minutes = Int((children.compactMap { $0.attributes?.duration }.reduce(0, +) / 60).rounded())
        if minutes > 0 { summary += ", \(minutes) \(minutes == 1 ? "minute" : "minutes")" }
        lines.append(summary)
        return lines.joined(separator: "\n")
    }

    private var releaseDate: String? {
        guard resource.kind == .album, let raw = resource.attributes?.releaseDate else { return nil }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: String(raw.prefix(10))) else { return nil }
        return date.formatted(date: .long, time: .omitted)
    }

    // MARK: - Loading

    private func load() async {
        guard children.isEmpty, let music = player.music else { return }
        failure = nil
        if let inline = resource.tracks, !inline.isEmpty {
            children = inline
            isLoading = false
            return
        }
        do {
            children = try await music.children(of: resource)
        } catch {
            // Leaving the screen cancels the request; that is not a failure.
            if Task.isCancelled { return }
            failure = error.localizedDescription
        }
        isLoading = false
    }
}
