import SwiftUI
import JackdawKit

// MARK: - Home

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
                            ForEach(shelves) { shelf in
                                ShelfView(shelf: shelf)
                            }
                        }
                        .padding(.vertical)
                    }
                }
            }
            .navigationTitle("Home")
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            .task(id: player.isConnected) { await load() }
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

struct ShelfView: View {
    let shelf: Shelf

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(shelf.title)
                .font(.title3.bold())
                .padding(.horizontal)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(Array(shelf.items.enumerated()), id: \.offset) { _, item in
                        ResourceTile(resource: item)
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

// MARK: - Library

struct LibraryView: View {
    @Environment(PlayerStore.self) private var player
    @State private var section: LibrarySection = .playlists
    @State private var items: [AMResource] = []
    @State private var isLoading = false
    @State private var failure: String?

    private struct Request: Equatable {
        var section: LibrarySection
        var connected: Bool
    }

    var body: some View {
        NavigationStack {
            Group {
                if !player.isConnected {
                    NotConnectedView()
                } else {
                    List {
                        Section {
                            Picker("Section", selection: $section) {
                                ForEach(LibrarySection.allCases) { Text($0.title).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            .listRowBackground(Color.clear)
                        }
                        Section {
                            if isLoading {
                                ProgressView().frame(maxWidth: .infinity)
                            } else if let failure {
                                Text(failure).foregroundStyle(.secondary)
                            } else if items.isEmpty {
                                Text("Nothing in your library here.").foregroundStyle(.secondary)
                            } else {
                                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                                    ResourceRow(resource: item)
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Library")
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            .task(id: Request(section: section, connected: player.isConnected)) { await load() }
            .refreshable { await load() }
        }
    }

    private func load() async {
        guard player.isConnected, let music = player.music else { return }
        isLoading = true
        failure = nil
        do {
            items = try await music.library(section)
        } catch {
            items = []
            failure = error.localizedDescription
        }
        isLoading = false
    }
}

// MARK: - Search

struct SearchView: View {
    @Environment(PlayerStore.self) private var player
    @State private var term = ""
    @State private var results: AMSearchResults?
    @State private var isSearching = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Group {
                if !player.isConnected {
                    NotConnectedView()
                } else if let results, !results.isEmpty {
                    List {
                        group("Songs", results.songs)
                        group("Albums", results.albums)
                        group("Artists", results.artists)
                        group("Playlists", results.playlists)
                    }
                    .listStyle(.plain)
                } else if isSearching {
                    ProgressView()
                } else if let failure {
                    ContentUnavailableView("Search Failed", systemImage: "exclamationmark.triangle.fill", description: Text(failure))
                } else if term.isEmpty {
                    ContentUnavailableView("Search Apple Music", systemImage: "magnifyingglass", description: Text("Songs, albums, artists and playlists."))
                } else {
                    ContentUnavailableView.search(text: term)
                }
            }
            .navigationTitle("Search")
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            .searchable(text: $term, prompt: "Songs, Albums, Artists")
            .task(id: term) { await search() }
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ items: [AMResource]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    ResourceRow(resource: item)
                }
            }
        }
    }

    private func search() async {
        let query = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, let music = player.music else {
            results = nil
            failure = nil
            return
        }
        // Debounce typing: `.task(id:)` cancels this when the text changes.
        try? await Task.sleep(nanoseconds: 350_000_000)
        guard !Task.isCancelled else { return }
        isSearching = true
        failure = nil
        do {
            results = try await music.search(query)
        } catch {
            results = nil
            failure = error.localizedDescription
        }
        isSearching = false
    }
}
