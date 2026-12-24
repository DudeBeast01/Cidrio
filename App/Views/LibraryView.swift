import SwiftUI
import CidrioKit

/// Apple Music's Library tab: the category list, then Recently Added as a
/// two-column grid that keeps loading as you scroll.
struct LibraryView: View {
    @Environment(PlayerStore.self) private var player
    @Environment(PinnedAlbumsStore.self) private var pinned
    @State private var recent = PagedList()
    @State private var loadedKey: UUID?

    private let sections: [LibrarySection] = [.playlists, .artists, .albums, .songs]

    var body: some View {
        NavigationStack {
            Group {
                if player.isConnected {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            if !pinned.albums.isEmpty {
                                PinnedShelf(albums: pinned.albums)
                            }

                            ForEach(sections) { section in
                                NavigationLink(value: section) {
                                    CategoryRow(section: section)
                                }
                                .buttonStyle(.plain)
                            }

                            Text("Recently Added")
                                .font(.title2.bold())
                                .padding(.horizontal)
                                .padding(.top, 24)
                                .padding(.bottom, 12)

                            LazyVGrid(columns: ResourceGrid.columns, spacing: 20) {
                                ForEach(Array(recent.items.enumerated()), id: \.offset) { _, item in
                                    ResourceTile(resource: item, width: nil)
                                }
                            }
                            .padding(.horizontal)

                            if recent.hasLoaded, recent.items.isEmpty, recent.failure == nil {
                                Text("Nothing has been added to your library yet.")
                                    .foregroundStyle(.secondary)
                                    .padding()
                            }
                            PagedFooter(list: recent)
                        }
                    }
                    .refreshable { await refresh() }
                } else {
                    NotConnectedView()
                }
            }
            .themedBackdrop()
            .navigationTitle("Library")
            .devicesToolbar()
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            .navigationDestination(for: LibrarySection.self) { LibrarySectionView(section: $0) }
            .task(id: player.browseKey) { reset(force: false) }
        }
    }

    private func refresh() async { reset(force: true) }

    /// Starts Recently Added over. Without `force` it only does so for a new
    /// computer, so coming back from an album keeps your place in the list.
    private func reset(force: Bool) {
        guard player.isConnected, let music = player.music else { return }
        if !force, loadedKey == player.browseKey { return }
        loadedKey = player.browseKey
        Task { await pinned.loadApplePins(from: music) }
        recent.reset(path: AppleMusicService.recentlyAddedPath, music: music, fresh: force)
    }
}

/// Things pinned from the context menu (albums and songs), three to a row
/// with the title underneath, as in Apple Music's Library.
private struct PinnedShelf: View {
    let albums: [PinnedAlbum]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 18) {
            ForEach(albums) { pin in
                PinnedTile(resource: pin.resource)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
    }
}

private struct PinnedTile: View {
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
        VStack(spacing: 6) {
            ArtworkView(
                artwork: resource.attributes?.artwork,
                pixelSize: 360,
                cornerRadius: resource.kind == .artist ? 500 : 12
            )
            Text(resource.title)
                .font(.subheadline)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
        }
    }
}

private struct CategoryRow: View {
    let section: LibrarySection

    private var symbol: String {
        switch section {
        case .playlists: return "music.note.list"
        case .artists: return "music.mic"
        case .albums: return "square.stack"
        case .songs: return "music.note"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.title3)
                    // White on the dark themes; black on light ones so it stays visible.
                    .foregroundStyle(.primary)
                    .frame(width: 32)
                Text(section.title)
                    .font(.title3)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 12)
            .padding(.horizontal)
            Divider()
                .padding(.leading, 62)
        }
        .contentShape(Rectangle())
    }
}

/// Playlists, artists, albums or songs, loaded a page at a time, with search
/// and sorting over everything in the section.
struct LibrarySectionView: View {
    @Environment(PlayerStore.self) private var player
    let section: LibrarySection
    @State private var list = PagedList()
    @State private var sort: LibrarySort = .library
    @State private var term = ""
    @State private var loadedKey: UUID?

    /// Sorting and searching need the whole section, so while either is on the
    /// list keeps fetching pages without waiting for the scroll.
    private var needsEverything: Bool {
        sort != .library || !term.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var visible: [AMResource] {
        var result = list.items
        let query = term.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            result = result.filter {
                $0.title.localizedCaseInsensitiveContains(query)
                    || $0.subtitle.localizedCaseInsensitiveContains(query)
            }
        }
        switch sort {
        case .library:
            return result
        case .title:
            return result.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .artist:
            return result.sorted {
                let left = $0.attributes?.artistName ?? $0.subtitle
                let right = $1.attributes?.artistName ?? $1.subtitle
                if left != right { return left.localizedStandardCompare(right) == .orderedAscending }
                return $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
        }
    }

    var body: some View {
        let items = visible
        ScrollView {
            LazyVStack(spacing: 0) {
                if section == .songs, !items.isEmpty {
                    SongsPlayRow(songs: items)
                }
                if section == .albums {
                    LazyVGrid(columns: ResourceGrid.columns, spacing: 20) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            ResourceTile(resource: item, width: nil)
                        }
                    }
                    .padding(.horizontal)
                } else {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        ResourceRow(resource: item)
                            .padding(.horizontal)
                            .padding(.vertical, 6)
                        Divider()
                            .padding(.leading, 80)
                    }
                }

                if list.hasLoaded, !list.hasMore, items.isEmpty, list.failure == nil {
                    Text(term.isEmpty ? "Nothing in your library here." : "No results for \u{201C}\(term)\u{201D}.")
                        .foregroundStyle(.secondary)
                        .padding()
                }
                PagedFooter(list: list)
            }
        }
        .navigationTitle(section.title)
        .searchable(text: $term, prompt: "Search \(section.title)")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort", selection: $sort) {
                        ForEach(LibrarySort.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down")
                }
            }
        }
        .refreshable { await refresh() }
        .task(id: player.browseKey) { reset(force: false) }
        .task(id: list.loadKey + [needsEverything ? 1 : 0]) {
            if needsEverything { list.loadMore() }
        }
    }

    private func refresh() async { reset(force: true) }

    private func reset(force: Bool) {
        guard player.isConnected, let music = player.music else { return }
        if !force, loadedKey == player.browseKey { return }
        loadedKey = player.browseKey
        list.reset(path: section.path, music: music, fresh: force)
    }
}

private enum LibrarySort: String, CaseIterable, Identifiable {
    case library, title, artist

    var id: String { rawValue }

    var title: String {
        switch self {
        case .library: return "Library Order"
        case .title: return "Title"
        case .artist: return "Artist"
        }
    }
}

/// The spinner at the end of a paged list. While it is on screen it asks for
/// the next page, and asks again each time a page arrives.
struct PagedFooter: View {
    let list: PagedList

    var body: some View {
        Group {
            if let failure = list.failure {
                VStack(spacing: 8) {
                    Text(failure)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Try Again") { list.retry() }
                        .buttonStyle(.bordered)
                }
            } else if list.hasMore {
                ProgressView()
                    .task(id: list.loadKey) { list.loadMore() }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }
}

/// Play and Shuffle at the top of the Songs list, as in Apple Music. They
/// start from the songs loaded so far (respecting the search and sort).
private struct SongsPlayRow: View {
    @Environment(PlayerStore.self) private var player
    let songs: [AMResource]

    var body: some View {
        HStack(spacing: 12) {
            button("Play", "play.fill") { player.playList(songs, shuffled: false) }
            button("Shuffle", "shuffle") { player.playList(songs, shuffled: true) }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
    }

    private func button(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.headline)
                // Solid black in light mode, solid white in dark.
                .foregroundStyle(Color(.systemBackground))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(Color.primary, in: .capsule)
        }
        .buttonStyle(.plain)
    }
}
