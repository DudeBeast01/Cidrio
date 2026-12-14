import SwiftUI
import PlasmaKit

/// The Radio tab: Apple Music radio stations from the catalog.
struct RadioView: View {
    @Environment(PlayerStore.self) private var player
    @State private var stations: [AMResource] = []
    @State private var isLoading = false

    var body: some View {
        NavigationStack {
            Group {
                if !player.isConnected {
                    NotConnectedView()
                } else if stations.isEmpty {
                    if isLoading {
                        ProgressView()
                    } else {
                        ContentUnavailableView(
                            "No Stations",
                            systemImage: "dot.radiowaves.left.and.right",
                            description: Text("Cider didn't return any radio stations. Pull down to refresh.")
                        )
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
            .navigationTitle("Radio")
            .devicesToolbar()
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            .task(id: player.browseKey) { await load() }
            .refreshable { await load() }
        }
    }

    private func load() async {
        guard player.isConnected, let music = player.music else { return }
        isLoading = true
        stations = await music.radioStations()
        isLoading = false
    }
}
