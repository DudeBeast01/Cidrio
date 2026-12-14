import SwiftUI
import PlasmaKit

struct HomeView: View {
    @Environment(PlayerStore.self) private var player
    @State private var shelves: [Shelf] = []
    @State private var isLoading = false

    var body: some View {
        NavigationStack {
            Group {
                if !player.isConnected {
                    NotConnectedView()
                } else if shelves.isEmpty {
                    if isLoading {
                        ProgressView()
                    } else {
                        ContentUnavailableView(
                            "Nothing Here Yet",
                            systemImage: "music.note.house",
                            description: Text("Pull down to refresh.")
                        )
                    }
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 28) {
                            ForEach(Array(shelves.enumerated()), id: \.element.id) { index, shelf in
                                ShelfView(shelf: shelf, featured: index == 0 && shelf.id.hasPrefix("rec-"))
                            }
                        }
                        .padding(.vertical)
                    }
                }
            }
            .navigationTitle("Home")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { AccountButton() }
            }
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            .navigationDestination(for: Shelf.self) { ShelfPage(shelf: $0) }
            .task(id: player.browseKey) { await load() }
            .refreshable { await load() }
        }
    }

    private func load() async {
        guard player.isConnected, let music = player.music else { return }
        isLoading = true
        shelves = await music.homeShelves()
        isLoading = false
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
