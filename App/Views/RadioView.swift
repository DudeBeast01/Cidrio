import SwiftUI
import CidrioKit

/// The Radio tab: Apple Music radio stations from the catalog.
struct RadioView: View {
    @Environment(PlayerStore.self) private var player
    @State private var stations: [AMResource] = []
    @State private var isLoading = false
    @State private var loadedKey: UUID?

    var body: some View {
        NavigationStack {
            Group {
                if !player.isConnected {
                    NotConnectedView()
                } else if stations.isEmpty {
                    if isLoading {
                        ProgressView()
                    } else {
                        ScrollView {
                            ContentUnavailableView(
                                "No Stations",
                                systemImage: "dot.radiowaves.left.and.right",
                                description: Text("Cider didn't return any radio stations. Pull down to refresh.")
                            )
                            .containerRelativeFrame(.vertical)
                        }
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: ResourceGrid.columns, spacing: 20) {
                            ForEach(Array(stations.enumerated()), id: \.offset) { _, station in
                                ResourceTile(resource: station, width: nil)
                            }
                        }
                        .padding()
                    }
                }
            }
            .themedBackdrop()
            .navigationTitle("Radio")
            .devicesToolbar()
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            .task(id: player.browseKey) { await load(force: false) }
            .refreshable { await load(force: true) }
        }
    }

    private func load(force: Bool) async {
        guard player.isConnected, let music = player.music else { return }
        let key = player.browseKey
        if !force, key == loadedKey, !stations.isEmpty { return }
        // Show the saved copy at once, then replace it with the fresh one.
        if stations.isEmpty {
            let saved = await music.radioStations(cacheOnly: true)
            if !Task.isCancelled, !saved.isEmpty { stations = saved }
        }
        isLoading = stations.isEmpty
        defer { isLoading = false }
        let result = await music.radioStations()
        guard !Task.isCancelled else { return }
        if !result.isEmpty || stations.isEmpty || key != loadedKey { stations = result }
        if !result.isEmpty { loadedKey = key }
    }
}
