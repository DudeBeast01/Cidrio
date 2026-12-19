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

extension AMResource {
    /// "Song", "Album" and so on, for the pin menu.
    var pinNoun: String {
        switch kind {
        case .song: return "Song"
        case .playlist: return "Playlist"
        case .artist: return "Artist"
        default: return "Album"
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
        if resource.kind == .album || resource.kind == .song
            || resource.kind == .playlist || resource.kind == .artist {
            let isPinned = pinned.isPinned(resource)
            let noun = resource.pinNoun
            if pinned.isApplePin(resource) {
                Button {} label: {
                    Label("Pinned in Apple Music", systemImage: "pin.fill")
                }
                .disabled(true)
            } else {
                Button { pinned.toggle(resource) } label: {
                    Label(isPinned ? "Unpin \(noun)" : "Pin \(noun)",
                          systemImage: isPinned ? "pin.slash" : "pin")
                }
            }
            if isPinned, !pinned.isApplePin(resource) {
                Button { pinned.moveToFront(resource) } label: {
                    Label("Move Pin to Front", systemImage: "arrow.up.left")
                }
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
    /// On album pages the artist is only shown when it differs from this.
    var albumArtist: String?

    private var showsArtist: Bool {
        guard number != nil else { return true }
        let artist = track.attributes?.artistName ?? ""
        return !artist.isEmpty && artist != albumArtist
    }

    var body: some View {
        HStack(spacing: 4) {
            Button {
                player.play(track)
            } label: {
                HStack(spacing: number == nil ? 12 : 0) {
                    leading
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(number == nil ? .body : .system(size: 20))
                            .lineLimit(1)
                            .foregroundStyle(player.isCurrent(track) ? Color.accentColor : .primary)
                        if showsArtist {
                            Text(track.attributes?.artistName ?? "")
                                .font(number == nil ? .subheadline : .system(size: 18))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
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
        .padding(.horizontal, number == nil ? 16 : 20)
        .padding(.vertical, number == nil ? 6 : 10)
    }

    @ViewBuilder
    private var leading: some View {
        if player.isCurrent(track) {
            Image(systemName: "waveform")
                .foregroundStyle(Color.accentColor)
                .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                .padding(.leading, number == nil ? 0 : 7)
                .frame(width: number == nil ? 48 : 33, alignment: number == nil ? .center : .leading)
        } else if let number {
            Text("\(number)")
                .font(.system(size: 20).monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.leading, 7)
                .frame(width: 33, alignment: .leading)
        } else {
            ArtworkView(artwork: track.attributes?.artwork, pixelSize: 120, cornerRadius: 6)
                .frame(width: 48, height: 48)
        }
    }
}

/// An album, playlist or artist, laid out like Apple Music's pages.
struct ResourceDetailView: View {
    @Environment(PlayerStore.self) private var player
    @Environment(\.colorScheme) private var colorScheme
    let resource: AMResource

    @State private var children: [AMResource] = []
    @State private var isLoading = true
    @State private var failure: String?
    /// The artwork's colour. Library albums don't come with one, so it is
    /// worked out from the image.
    @State private var computedHex: String?
    /// The request made for the songs, shown if nothing comes back.
    @State private var askedFor: String?

    private var isArtist: Bool { resource.kind == .artist }

    /// The page takes the artwork's own background colour, as in Apple Music,
    /// whatever the system appearance. Without a colour it follows the system.
    private var bgHex: String? {
        computedHex ?? ArtworkColor.cachedHex(for: resource.attributes?.artwork)
    }

    private var tint: Color {
        bgHex.map { Color(hex: $0) } ?? Color(.systemBackground)
    }

    /// Light artwork colours get dark text, everything else white text.
    private var pageScheme: ColorScheme {
        guard let bgHex else { return colorScheme }
        return Color.brightness(hex: bgHex) > 0.7 ? .light : .dark
    }

    private var inLibrary: Bool {
        resource.id.hasPrefix("l.") || resource.id.hasPrefix("p.") || (resource.type?.hasPrefix("library-") ?? false)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                if isLoading {
                    placeholder
                } else if let failure {
                    VStack(spacing: 12) {
                        Text(failure).foregroundStyle(.secondary)
                        Button("Try Again") { Task { await load(force: true) } }
                    }
                    .padding()
                } else if children.isEmpty {
                    VStack(spacing: 12) {
                        Text("No songs came back.").foregroundStyle(.secondary)
                        if let askedFor {
                            Text(askedFor)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .multilineTextAlignment(.center)
                        }
                        Button("Try Again") { Task { await load(force: true) } }
                    }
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
        .background {
            LinearGradient(
                colors: [tint.mix(with: .white, by: 0.06), tint],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()
        }
        .environment(\.colorScheme, pageScheme)
        .toolbarColorScheme(pageScheme, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isArtist {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    ShareLink(item: shareText) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    Menu {
                        ResourceMenu(resource: resource)
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                }
            }
        }
        .task { await load() }
        .task {
            let hex = await ArtworkColor.hex(for: resource.attributes?.artwork)
            withAnimation(.easeInOut(duration: 0.35)) { computedHex = hex }
        }
        .animation(.easeOut(duration: 0.25), value: isLoading)
    }

    /// The page's shape while the songs load: the header and colour are
    /// already there, and the rows fill in behind it.
    @ViewBuilder
    private var placeholder: some View {
        if isArtist {
            LazyVGrid(columns: ResourceGrid.columns, spacing: 20) {
                ForEach(0..<4, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.primary.opacity(0.1))
                        .aspectRatio(1, contentMode: .fit)
                }
            }
            .padding()
        } else {
            VStack(spacing: 0) {
                Divider().padding(.horizontal, 20)
                ForEach(0..<8, id: \.self) { _ in
                    HStack(spacing: 14) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(.primary.opacity(0.12))
                            .frame(width: 20, height: 14)
                        VStack(alignment: .leading, spacing: 6) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(.primary.opacity(0.14))
                                .frame(width: 170, height: 14)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(.primary.opacity(0.09))
                                .frame(width: 100, height: 11)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    Divider().padding(.horizontal, 20)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private var shareText: String {
        resource.subtitle.isEmpty ? resource.title : "\(resource.title) by \(resource.subtitle)"
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 0) {
            ArtworkView(
                artwork: resource.attributes?.artwork,
                pixelSize: 900,
                cornerRadius: isArtist ? 500 : 12
            )
            .frame(width: 272, height: 272)
            .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
            .padding(.top, 20)
            .padding(.bottom, 22)

            Text(resource.title)
                .font(.system(size: 24, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
            if !isArtist, !resource.subtitle.isEmpty {
                Text(resource.subtitle)
                    .font(.system(size: 24))
                    .padding(.top, 2)
            }
            captionLine
                .padding(.top, 8)

            if !isArtist {
                actionRow
                    .padding(.top, 22)
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 22)
    }

    /// Shuffle, Play and the library tick, as in Apple Music's album page.
    private var actionRow: some View {
        HStack(spacing: 14) {
            Button { player.playShuffled(resource) } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 52, height: 52)
                    .background(.primary.opacity(0.14), in: .circle)
            }
            .accessibilityLabel("Shuffle")

            Button { player.play(resource) } label: {
                Label("Play", systemImage: "play.fill")
                    .font(.system(size: 22, weight: .semibold))
                    // White Play button with the album colour on dark pages.
                    .foregroundStyle(pageScheme == .dark ? tint : Color(.systemBackground))
                    .frame(width: 160, height: 52)
                    .background(Color.primary, in: .capsule)
            }

            // Shows that the album is in the library. It stays out of the way
            // (but keeps the row balanced) for albums that are not.
            Image(systemName: "checkmark")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 52, height: 52)
                .background(.primary.opacity(0.14), in: .circle)
                .opacity(inLibrary ? 1 : 0)
                .accessibilityHidden(!inLibrary)
        }
        .buttonStyle(.plain)
    }

    /// "Genre \u{00B7} Year \u{00B7} Lossless" for an album.
    @ViewBuilder
    private var captionLine: some View {
        if resource.kind == .album {
            let attributes = resource.attributes
            let year = attributes?.releaseDate.map { String($0.prefix(4)) }
            let text = [attributes?.genreNames?.first, year]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: " \u{00B7} ")
            HStack(spacing: 4) {
                if !text.isEmpty { Text(text) }
                if AppSettings.shared.showQualityBadge, let badge = attributes?.qualityBadge {
                    if !text.isEmpty { Text("\u{00B7}") }
                    Image(systemName: "waveform")
                    Text(badge)
                }
            }
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - Tracks

    private var tracks: some View {
        LazyVStack(spacing: 0) {
            Divider().padding(.horizontal, 20)
            ForEach(Array(children.enumerated()), id: \.offset) { index, track in
                TrackRow(
                    track: track,
                    number: resource.kind == .album ? (track.attributes?.trackNumber ?? index + 1) : nil,
                    albumArtist: resource.kind == .album ? resource.subtitle : nil
                )
                Divider().padding(.horizontal, 20)
            }
            if let footer {
                Text(footer)
                    .font(.system(size: 18))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 18)
            }
            if let complete = completeAlbum {
                Divider().padding(.horizontal, 20)
                NavigationLink(value: complete) {
                    Text("Show Complete Album")
                        .font(.system(size: 22))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// A library album usually holds only some of the songs. When it points at
    /// the catalog album, this opens that one.
    private var completeAlbum: AMResource? {
        guard resource.kind == .album, inLibrary,
              let catalogID = resource.attributes?.playParams?.catalogId, !catalogID.isEmpty
        else { return nil }
        return AMResource(id: catalogID, type: "albums", attributes: resource.attributes)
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
        if let copyright = resource.attributes?.copyright, !copyright.isEmpty { lines.append(copyright) }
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

    private func load(force: Bool = false) async {
        guard force || children.isEmpty, let music = player.music else { return }
        if force {
            children = []
            isLoading = true
        }
        failure = nil
        askedFor = await music.href(for: resource)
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
