import SwiftUI
import UIKit
import PlasmaKit

/// Fetches album art straight from Apple's image servers on the phone (the
/// artwork links already point there, so Cider is not involved) and keeps it
/// for next time: decoded images in memory, raw files on disk. Scrolling back
/// over a grid, reopening a page or relaunching the app no longer re-downloads.
@MainActor
final class ArtworkLoader {
    static let shared = ArtworkLoader()

    private let memory = NSCache<NSURL, UIImage>()
    private var inFlight: [URL: Task<UIImage?, Never>] = [:]
    private let session: URLSession

    private init() {
        memory.countLimit = 400
        let config = URLSessionConfiguration.default
        urlCache = URLCache(
            memoryCapacity: 50 * 1024 * 1024,
            diskCapacity: 400 * 1024 * 1024
        )
        config.urlCache = urlCache
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.httpMaximumConnectionsPerHost = 8
        session = URLSession(configuration: config)
    }

    private let urlCache: URLCache

    /// Forgets every saved image.
    func clear() {
        memory.removeAllObjects()
        urlCache.removeAllCachedResponses()
    }

    var diskUsageText: String {
        ByteCountFormatter.string(fromByteCount: Int64(urlCache.currentDiskUsage), countStyle: .file)
    }

    func cached(_ url: URL) -> UIImage? { memory.object(forKey: url as NSURL) }

    func image(for url: URL) async -> UIImage? {
        if let hit = cached(url) { return hit }
        if let running = inFlight[url] { return await running.value }
        let session = session
        let task = Task<UIImage?, Never> {
            guard let (data, response) = try? await session.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode ?? 200 < 400,
                  let image = UIImage(data: data) else { return nil }
            // Decode now rather than on first draw, which stutters scrolling.
            return await image.byPreparingForDisplay() ?? image
        }
        inFlight[url] = task
        let result = await task.value
        inFlight[url] = nil
        if let result { memory.setObject(result, forKey: url as NSURL) }
        return result
    }

    /// Starts loading art that is about to come on screen.
    func prefetch(_ artworks: [Artwork?], pixelSize: Int) {
        for artwork in artworks {
            guard let url = artwork?.imageURL(size: pixelSize), cached(url) == nil else { continue }
            Task { _ = await image(for: url) }
        }
    }
}
