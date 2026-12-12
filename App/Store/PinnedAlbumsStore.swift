import Foundation
import Observation
import JackdawKit

/// A pinned album, saved as a small snapshot of the resource so the pinned
/// shelf can draw without reloading the library.
struct PinnedAlbum: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var artist: String
    var artworkURL: String?
    var type: String?
    var href: String?

    init(_ resource: AMResource) {
        id = resource.id
        title = resource.title
        artist = resource.attributes?.artistName ?? ""
        artworkURL = resource.attributes?.artwork?.url
        type = resource.type
        href = resource.href
    }

    /// The album as a resource again, for tiles and the detail screen.
    var resource: AMResource {
        AMResource(
            id: id,
            type: type,
            href: href,
            attributes: MediaAttributes(
                name: title,
                artistName: artist,
                artwork: Artwork(url: artworkURL)
            )
        )
    }
}

/// Albums the person pinned, shown at the top of the Library tab. Pins are
/// kept in UserDefaults so they survive relaunches.
@Observable
@MainActor
final class PinnedAlbumsStore {
    private static let key = "jackdaw.pinnedAlbums"

    private(set) var albums: [PinnedAlbum]

    init() {
        let data = UserDefaults.standard.data(forKey: Self.key)
        albums = data.flatMap { try? JSONDecoder().decode([PinnedAlbum].self, from: $0) } ?? []
    }

    func isPinned(_ resource: AMResource) -> Bool {
        albums.contains { $0.id == resource.id }
    }

    /// Pins the album (newest first) or unpins it.
    func toggle(_ resource: AMResource) {
        if isPinned(resource) {
            albums.removeAll { $0.id == resource.id }
        } else {
            albums.insert(PinnedAlbum(resource), at: 0)
        }
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(albums) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }
}
