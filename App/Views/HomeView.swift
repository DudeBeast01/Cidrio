import SwiftUI
import CidrioKit

struct HomeView: View {
    @Environment(PlayerStore.self) private var player
    @State private var shelves: [Shelf] = []
    @State private var isLoading = false
    @State private var loadedKey: UUID?

    var body: some View {
        NavigationStack {
            Group {
                if !player.isConnected {
                    NotConnectedView()
                } else if shelves.isEmpty {
                    if isLoading {
                        ProgressView()
                    } else {
                        ScrollView {
                            ContentUnavailableView(
                                "Nothing Here Yet",
                                systemImage: "music.note.house",
                                description: Text("Pull down to refresh.")
                            )
                            .containerRelativeFrame(.vertical)
                        }
                    }
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 28) {
                            DJCard()
                            ForEach(Array(shelves.enumerated()), id: \.element.id) { index, shelf in
                                ShelfView(shelf: shelf, featured: index == 0 && shelf.id.hasPrefix("rec-"))
                            }
                        }
                        .padding(.vertical)
                    }
                }
            }
            .themedBackdrop()
            .navigationTitle("Home")
            .devicesToolbar()
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            .navigationDestination(for: Shelf.self) { ShelfPage(shelf: $0) }
            .task(id: player.browseKey) { await load(force: false) }
            .refreshable { await load(force: true) }
        }
    }

    /// Loads once per computer. Coming back to the tab keeps what is there;
    /// pull to refresh forces a reload, and a failed reload keeps old shelves.
    private func load(force: Bool) async {
        guard player.isConnected, let music = player.music else { return }
        let key = player.browseKey
        if !force, key == loadedKey, !shelves.isEmpty { return }
        // Show the saved copy at once, then replace it with the fresh one.
        if shelves.isEmpty {
            let saved = await music.homeShelves(cacheOnly: true)
            if !Task.isCancelled, !saved.isEmpty { shelves = saved }
        }
        isLoading = shelves.isEmpty
        defer { isLoading = false }
        let result = await music.homeShelves()
        guard !Task.isCancelled else { return }
        if !result.isEmpty || shelves.isEmpty || key != loadedKey { shelves = result }
        if !result.isEmpty { loadedKey = key }
    }
}

/// A titled row of tiles. The first personal recommendation is shown large,
/// like Apple Music's Top Picks.
struct ShelfView: View {
    let shelf: Shelf
    var featured = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink(value: shelf) {
                HStack(spacing: 4) {
                    Text(shelf.title)
                        .font(.title2.bold())
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(Array(shelf.items.enumerated()), id: \.offset) { _, item in
                        ResourceTile(resource: item, width: featured ? 290 : 160)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }
}

/// "See All" for a shelf.
struct ShelfPage: View {
    let shelf: Shelf

    var body: some View {
        ScrollView {
            LazyVGrid(columns: ResourceGrid.columns, spacing: 20) {
                ForEach(Array(shelf.items.enumerated()), id: \.offset) { _, item in
                    ResourceTile(resource: item, width: nil)
                }
            }
            .padding()
        }
        .navigationTitle(shelf.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
