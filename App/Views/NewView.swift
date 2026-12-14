import SwiftUI
import PlasmaKit

/// The New tab: new releases and charts, like Apple Music's New.
struct NewView: View {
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
                            "Nothing New",
                            systemImage: "square.grid.2x2",
                            description: Text("Cider didn't return new releases or charts. Pull down to refresh.")
                        )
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
            .navigationTitle("New")
            .devicesToolbar()
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            .navigationDestination(for: Shelf.self) { ShelfPage(shelf: $0) }
            .task(id: player.browseKey) { await load() }
            .refreshable { await load() }
        }
    }

    private func load() async {
        guard player.isConnected, let music = player.music else { return }
        isLoading = true
        shelves = await music.newShelves()
        isLoading = false
    }
}
