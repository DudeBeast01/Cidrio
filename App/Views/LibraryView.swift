import SwiftUI
import PlasmaKit

/// Apple Music's Library tab: the category list, then Recently Added as a
/// two-column grid that keeps loading as you scroll.
struct LibraryView: View {
    @Environment(PlayerStore.self) private var player
    @State private var recent = PagedList()

    private let sections: [LibrarySection] = [.playlists, .artists, .albums, .songs]

    var body: some View {
        NavigationStack {
            Group {
                if player.isConnected {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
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
                    .refreshable { reset() }
                } else {
                    NotConnectedView()
                }
            }
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { AccountButton() }
            }
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            .navigationDestination(for: LibrarySection.self) { LibrarySectionView(section: $0) }
            .task(id: player.browseKey) { reset() }
        }
    }

    private func reset() {
        guard player.isConnected, let music = player.music else { return }
        recent.reset(path: AppleMusicService.recentlyAddedPath, music: music)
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
                    .foregroundStyle(Color.accentColor)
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

/// Playlists, artists, albums or songs, loaded a page at a time.
struct LibrarySectionView: View {
    @Environment(PlayerStore.self) private var player
    let section: LibrarySection
    @State private var list = PagedList()

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if section == .albums {
                    LazyVGrid(columns: ResourceGrid.columns, spacing: 20) {
                        ForEach(Array(list.items.enumerated()), id: \.offset) { _, item in
                            ResourceTile(resource: item, width: nil)
                        }
                    }
                    .padding(.horizontal)
                } else {
                    ForEach(Array(list.items.enumerated()), id: \.offset) { _, item in
                        ResourceRow(resource: item)
                            .padding(.horizontal)
                            .padding(.vertical, 6)
                        Divider()
                            .padding(.leading, 80)
                    }
                }

                if list.hasLoaded, list.items.isEmpty, list.failure == nil {
                    Text("Nothing in your library here.")
                        .foregroundStyle(.secondary)
                        .padding()
                }
                PagedFooter(list: list)
            }
        }
        .navigationTitle(section.title)
        .refreshable { reset() }
        .task(id: player.browseKey) { reset() }
    }

    private func reset() {
        guard player.isConnected, let music = player.music else { return }
        list.reset(path: section.path, music: music)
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
