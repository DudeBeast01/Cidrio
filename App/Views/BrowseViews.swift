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
            .devicesToolbar()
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

// MARK: - New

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
                            ForEach(shelves) { shelf in
                                ShelfView(shelf: shelf)
                            }
                        }
                        .padding(.vertical)
                    }
                }
            }
            .navigationTitle("New")
            .devicesToolbar()
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            .task(id: player.isConnected) { await load() }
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

// MARK: - Radio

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
                        ShelfView(shelf: Shelf(id: "stations", title: "Stations", items: stations))
                            .padding(.vertical)
                    }
                }
            }
            .navigationTitle("Radio")
            .devicesToolbar()
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            .task(id: player.isConnected) { await load() }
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

// MARK: - Library

/// The Library tab, organised like Apple Music's: Pinned and Recently Added
/// shelves followed by one row per category, each opening its own list.
struct LibraryView: View {
    @Environment(PlayerStore.self) private var player
    @Environment(PinnedAlbumsStore.self) private var pinned
    @State private var recentlyAdded: [AMResource] = []

    var body: some View {
        NavigationStack {
            Group {
                if !player.isConnected {
                    NotConnectedView()
                } else {
                    List {
                        if !pinned.albums.isEmpty {
                            Section("Pinned") {
                                shelf(pinned.albums.map(\.resource))
                            }
                        }
                        if !recentlyAdded.isEmpty {
                            Section("Recently Added") {
                                shelf(recentlyAdded)
                            }
                        }
                        Section {
                            ForEach(LibrarySection.allCases) { section in
                                NavigationLink(value: section) {
                                    LibrarySectionLabel(section: section)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Library")
            .devicesToolbar()
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            .navigationDestination(for: LibrarySection.self) { LibrarySectionView(section: $0) }
            .task(id: player.isConnected) { await loadRecentlyAdded() }
            .refreshable { await loadRecentlyAdded() }
        }
    }

    private func loadRecentlyAdded() async {
        guard player.isConnected, let music = player.music else { return }
        recentlyAdded = await music.recentlyAdded()
    }

    /// A horizontal row of artwork tiles, used by the Pinned and Recently
    /// Added shelves.
    private func shelf(_ items: [AMResource]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 14) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    ResourceTile(resource: item, width: 130)
                }
            }
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 0))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

/// One category row: a tinted glyph and the section name.
struct LibrarySectionLabel: View {
    let section: LibrarySection

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: section.symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.magenta)
                .frame(width: 26)
            Text(section.title)
        }
    }
}

/// Everything in one library category, with search and sorting.
struct LibrarySectionView: View {
    @Environment(PlayerStore.self) private var player
    let section: LibrarySection

    @State private var items: [AMResource] = []
    @State private var isLoading = false
    @State private var failure: String?
    @State private var sort: Sort = .title
    @State private var term = ""

    enum Sort: String, CaseIterable, Identifiable {
        case title, artist

        var id: String { rawValue }

        var title: String {
            switch self {
            case .title: return "Title"
            case .artist: return "Artist"
            }
        }
    }

    var body: some View {
        List {
            if isLoading && items.isEmpty {
                ProgressView().frame(maxWidth: .infinity)
            } else if let failure {
                Text(failure).foregroundStyle(.secondary)
            } else if items.isEmpty {
                Text("Nothing in your library here.").foregroundStyle(.secondary)
            } else {
                ForEach(Array(sorted.enumerated()), id: \.offset) { _, item in
                    ResourceRow(resource: item)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(section.title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $term, prompt: "Search \(section.title)")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort", selection: $sort) {
                        ForEach(Sort.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down")
                }
            }
        }
        .task { await load() }
        .refreshable { await load() }
    }

    private var sorted: [AMResource] {
        var result = items
        if !term.isEmpty {
            result = result.filter {
                $0.title.localizedCaseInsensitiveContains(term)
                    || $0.subtitle.localizedCaseInsensitiveContains(term)
            }
        }
        switch sort {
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

extension LibrarySection {
    /// The glyph Apple Music uses for this category in its Library list.
    var symbol: String {
        switch self {
        case .playlists: return "music.note.list"
        case .artists: return "music.mic"
        case .albums: return "square.stack"
        case .songs: return "music.note"
        }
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
