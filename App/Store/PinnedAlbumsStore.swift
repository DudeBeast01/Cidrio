import Foundation
import Observation
import CidrioKit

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
    private static let key = "cidrio.pinnedAlbums"

    /// Pinned in Cidrio, on this phone.
    private(set) var local: [PinnedAlbum]
    /// Pinned in Apple Music itself, in Apple's order (read-only here).
    private(set) var remote: [PinnedAlbum] = []
    @ObservationIgnored private var remoteIDs = Set<String>()

    /// What the Library shows: Apple Music's pins first, then Cidrio's own.
    var albums: [PinnedAlbum] {
        remote + local.filter { !remoteIDs.contains($0.id) }
    }

    init() {
        let data = UserDefaults.standard.data(forKey: Self.key)
        local = data.flatMap { try? JSONDecoder().decode([PinnedAlbum].self, from: $0) } ?? []
    }

    func isPinned(_ resource: AMResource) -> Bool {
        isApplePin(resource) || local.contains { $0.id == resource.id }
    }

    /// Pinned in Apple Music, so it can only be unpinned there.
    func isApplePin(_ resource: AMResource) -> Bool {
        if remoteIDs.contains(resource.id) { return true }
        if let catalogID = resource.attributes?.playParams?.catalogId, remoteIDs.contains(catalogID) {
            return true
        }
        return false
    }

    /// Loads the account's own pins: the saved copy at once, then the latest.
    func loadApplePins(from music: AppleMusicService) async {
        if remote.isEmpty { apply(await music.pins(cacheOnly: true)) }
        let latest = await music.pins()
        if !Task.isCancelled, !latest.isEmpty || !remote.isEmpty { apply(latest) }
    }

    private func apply(_ pins: [AMResource]) {
        guard !pins.isEmpty || !remote.isEmpty else { return }
        remote = pins.map { PinnedAlbum($0) }
        var ids = Set<String>()
        for pin in pins {
            ids.insert(pin.id)
            if let catalogID = pin.attributes?.playParams?.catalogId { ids.insert(catalogID) }
            for item in pin.catalog ?? [] { ids.insert(item.id) }
        }
        remoteIDs = ids
    }

    /// Puts a pin first in the list.
    func moveToFront(_ resource: AMResource) {
        guard let index = local.firstIndex(where: { $0.id == resource.id }), index > 0 else { return }
        local.insert(local.remove(at: index), at: 0)
        save()
    }

    /// Pins the item (newest first) or unpins it.
    func toggle(_ resource: AMResource) {
        AppSettings.shared.tap()
        guard !isApplePin(resource) else { return }
        if local.contains(where: { $0.id == resource.id }) {
            local.removeAll { $0.id == resource.id }
        } else {
            local.insert(PinnedAlbum(resource), at: 0)
        }
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(local) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }
}
