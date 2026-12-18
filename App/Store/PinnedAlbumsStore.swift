import Foundation
import Observation
import PlasmaKit

/// A pinned album, saved as a small snapshot of the resource so the pinned
/// shelf can draw without reloading the library.
struct PinnedAlbum: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var artist: String
    var artworkURL: String?
    var type: String?
    var href: String?
    /// What Cider needs to play a pinned song (older pins don't have these).
    var playID: String?
    var playKind: String?

    init(_ resource: AMResource) {
        playID = resource.attributes?.playParams?.id
        playKind = resource.attributes?.playParams?.kind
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
                artwork: Artwork(url: artworkURL),
                playParams: playID == nil ? nil : PlayParams(id: playID, kind: playKind)
            )
        )
    }
}

/// Albums the person pinned, shown at the top of the Library tab. Pins are
/// kept in UserDefaults so they survive relaunches.
@Observable
@MainActor
final class PinnedAlbumsStore {
    private static let key = "plasma.pinnedAlbums"

    private(set) var albums: [PinnedAlbum]

    init() {
        let data = UserDefaults.standard.data(forKey: Self.key)
        albums = data.flatMap { try? JSONDecoder().decode([PinnedAlbum].self, from: $0) } ?? []
    }

    func isPinned(_ resource: AMResource) -> Bool {
        albums.contains { $0.id == resource.id }
    }

    /// Puts a pin first in the list.
    func moveToFront(_ resource: AMResource) {
        guard let index = albums.firstIndex(where: { $0.id == resource.id }), index > 0 else { return }
        albums.insert(albums.remove(at: index), at: 0)
        save()
    }

    /// Pins the item (newest first) or unpins it.
    func toggle(_ resource: AMResource) {
        AppSettings.shared.tap()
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
