import SwiftUI
import CidrioKit

struct SearchView: View {
    @Environment(PlayerStore.self) private var player
    @State private var term = ""
    @State private var results: AMSearchResults?
    @State private var isSearching = false
    @State private var searchedQuery: String?
    @State private var failure: String?
    @State private var recents = RecentSearches.load()

    var body: some View {
        NavigationStack {
            Group {
                if !player.isConnected {
                    NotConnectedView()
                } else if let results, !results.isEmpty {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            group("Songs", results.songs)
                            group("Albums", results.albums)
                            group("Artists", results.artists)
                            group("Playlists", results.playlists)
                        }
                    }
                } else if isSearching {
                    ProgressView()
                } else if let failure {
                    ContentUnavailableView(
                        "Search Failed",
                        systemImage: "exclamationmark.triangle.fill",
                        description: Text(failure)
                    )
                } else if term.isEmpty, !recents.isEmpty {
                    List {
                        Section {
                            ForEach(recents, id: \.self) { item in
                                Button { term = item } label: {
                                    Label(item, systemImage: "clock")
                                        .foregroundStyle(.primary)
                                }
                                .darkReadable()
                            }
                        } header: {
                            HStack {
                                Text("Recent Searches")
                                Spacer()
                                Button("Clear") {
                                    recents = []
                                    RecentSearches.save([])
                                }
                                .font(.subheadline)
                            }
                            .textCase(nil)
                        }
                    }
                    .scrollContentBackground(.hidden)
                } else if term.isEmpty {
                    ContentUnavailableView(
                        "Search Apple Music",
                        systemImage: "magnifyingglass",
                        description: Text("Songs, albums, artists and playlists.")
                    )
                } else {
                    ContentUnavailableView.search(text: term)
                }
            }
            .themedBackdrop()
            .navigationTitle("Search")
            .devicesToolbar()
            .navigationDestination(for: AMResource.self) { ResourceDetailView(resource: $0) }
            // The field stays in the navigation bar, as in Apple Music. With the default
            // placement the system moves it to the bottom and draws the Search tab as its
            // own circle even when the tab bar is full size.
            .searchable(text: $term, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Songs, Albums, Artists")
            .task(id: term) { await search() }
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ items: [AMResource]) -> some View {
        if !items.isEmpty {
            Text(title)
                .font(.title2.bold())
                .padding(.horizontal)
                .padding(.top, 20)
                .padding(.bottom, 6)
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                ResourceRow(resource: item)
                    .padding(.horizontal)
                    .padding(.vertical, 6)
                Divider()
                    .padding(.leading, 84)
            }
        }
    }

    private func search() async {
        let query = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, let music = player.music else {
            results = nil
            failure = nil
            searchedQuery = nil
            isSearching = false
            return
        }
        // Coming back from a result keeps the results already on screen.
        if query == searchedQuery { return }
        // Debounce typing: `.task(id:)` cancels this when the text changes.
        try? await Task.sleep(nanoseconds: 350_000_000)
        guard !Task.isCancelled else { return }
        isSearching = true
        failure = nil
        do {
            let found = try await music.search(query)
            guard !Task.isCancelled else { return }
            results = found
            searchedQuery = query
            if !found.isEmpty {
                recents = RecentSearches.adding(query, to: recents)
                RecentSearches.save(recents)
            }
        } catch {
            // Typing another letter cancels the request in flight; that is
            // not a failure.
            if Task.isCancelled { return }
            results = nil
            failure = error.localizedDescription
        }
        isSearching = false
    }
}


/// The last few things searched for, kept on this phone.
enum RecentSearches {
    private static let key = "settings.recentSearches"

    static func load() -> [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    static func save(_ items: [String]) {
        UserDefaults.standard.set(items, forKey: key)
    }

    static func adding(_ query: String, to items: [String]) -> [String] {
        var list = items.filter { $0.caseInsensitiveCompare(query) != .orderedSame }
        list.insert(query, at: 0)
        return Array(list.prefix(8))
    }
}
