import SwiftUI
import CidrioKit

/// The New tab: new releases and charts, like Apple Music's New.
struct NewView: View {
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
                                "Nothing New",
                                systemImage: "square.grid.2x2",
                                description: Text("Cider didn't return new releases or charts. Pull down to refresh.")
                            )
                            .containerRelativeFrame(.vertical)
                        }
                    }
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 28) {
                            ForEach(Array(shelves.enumerated()), id: \.element.id) { index, shelf in
                                ShelfView(shelf: shelf, featured: index == 0)
                            }
                        }
                        .padding(.vertical)
                    }
                }
            }
            .themedBackdrop()
            .navigationTitle("New")
            .devicesToolbar()
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            .navigationDestination(for: Shelf.self) { ShelfPage(shelf: $0) }
            .task(id: player.browseKey) { await load(force: false) }
            .refreshable { await load(force: true) }
        }
    }

    private func load(force: Bool) async {
        guard player.isConnected, let music = player.music else { return }
        let key = player.browseKey
        if !force, key == loadedKey, !shelves.isEmpty { return }
        // Show the saved copy at once, then replace it with the fresh one.
        if shelves.isEmpty {
            let saved = await music.newShelves(cacheOnly: true)
            if !Task.isCancelled, !saved.isEmpty { shelves = saved }
        }
        isLoading = shelves.isEmpty
        defer { isLoading = false }
        let result = await music.newShelves()
        guard !Task.isCancelled else { return }
        if !result.isEmpty || shelves.isEmpty || key != loadedKey { shelves = result }
        if !result.isEmpty { loadedKey = key }
    }
}
