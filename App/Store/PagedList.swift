import Foundation
import Observation
import PlasmaKit

/// A list that loads one page at a time as the user scrolls toward the end.
///
/// The footer view (`PagedFooter`) calls `loadMore()` when it comes on screen,
/// and again after each page lands while it is still on screen.
@Observable
@MainActor
final class PagedList {
    private(set) var items: [AMResource] = []
    private(set) var isLoading = false
    private(set) var failure: String?
    private(set) var hasMore = true
    private(set) var hasLoaded = false
    /// Changes whenever a page lands or the list is reset, so the footer re-checks.
    private(set) var loadKey = [0, 0]

    @ObservationIgnored private var nextPath: String?
    @ObservationIgnored private var music: AppleMusicService?
    @ObservationIgnored private var seen = Set<String>()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var pages = 0
    /// Pull to refresh: the first page comes from Cider, not the saved copy.
    @ObservationIgnored private var freshFirstPage = false

    /// Starts over at `path`.
    func reset(path: String, music: AppleMusicService, fresh: Bool = false) {
        freshFirstPage = fresh
        task?.cancel()
        generation += 1
        pages = 0
        items = []
        seen = []
        failure = nil
        hasMore = true
        hasLoaded = false
        isLoading = false
        nextPath = path
        self.music = music
        loadKey = [generation, pages]
    }

    func loadMore() {
        guard !isLoading, hasMore, failure == nil, let path = nextPath, let music else { return }
        isLoading = true
        let token = generation
        let fresh = freshFirstPage && pages == 0
        // Unstructured on purpose: the footer's own task is cancelled whenever
        // it scrolls away, and that must not abort a request already running.
        task = Task { [weak self] in
            do {
                let page = try await music.page(path: path, fresh: fresh)
                self?.finish(page, token: token)
            } catch {
                self?.fail(error, token: token)
            }
        }
    }

    func retry() {
        failure = nil
        loadMore()
    }

    private func finish(_ page: ResourcePage, token: Int) {
        guard token == generation else { return }
        var added = 0
        for item in page.items where seen.insert("\(item.type ?? "")/\(item.id)").inserted {
            items.append(item)
            added += 1
        }
        nextPath = page.next
        // A page that adds nothing new ends the list, so a `next` link that
        // never advances cannot loop forever.
        hasMore = page.next != nil && added > 0
        hasLoaded = true
        isLoading = false
        pages += 1
        loadKey = [generation, pages]
    }

    private func fail(_ error: Error, token: Int) {
        guard token == generation else { return }
        failure = error.localizedDescription
        hasLoaded = true
        isLoading = false
    }
}
