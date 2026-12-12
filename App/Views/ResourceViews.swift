import SwiftUI
import JackdawKit

extension AMResource {
    /// Albums, playlists and artists open a detail screen; everything else plays.
    var opensDetail: Bool {
        switch kind {
        case .album, .playlist, .artist: return true
        default: return false
        }
    }
}

/// Play / Play Next / Play Later and pinning, shared by tiles and rows.
struct ResourceMenu: View {
    @Environment(PlayerStore.self) private var player
    @Environment(PinnedAlbumsStore.self) private var pinned
    let resource: AMResource

    var body: some View {
        Button { player.play(resource) } label: {
            Label("Play", systemImage: "play.fill")
        }
        if resource.kind != .artist {
            Button { player.playNext(resource) } label: {
                Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
            }
            Button { player.playLater(resource) } label: {
                Label("Play Later", systemImage: "text.line.last.and.arrowtriangle.forward")
            }
        }
        if resource.kind == .album {
            let isPinned = pinned.isPinned(resource)
            Button { pinned.toggle(resource) } label: {
                Label(isPinned ? "Unpin Album" : "Pin Album",
                      systemImage: isPinned ? "pin.slash" : "pin")
            }
        }
    }
}

/// A square artwork card for horizontal shelves.
struct ResourceTile: View {
    @Environment(PlayerStore.self) private var player
    let resource: AMResource
    var width: CGFloat = 150

    var body: some View {
        Group {
            if resource.opensDetail {
                NavigationLink(value: resource) { content }
            } else {
                Button { player.play(resource) } label: { content }
            }
        }
        .buttonStyle(.plain)
        .contextMenu { ResourceMenu(resource: resource) }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            ArtworkView(
                artwork: resource.attributes?.artwork,
                pixelSize: Int(width * 3),
                cornerRadius: resource.kind == .artist ? width / 2 : 10
            )
            .frame(width: width, height: width)
            Text(resource.title)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            Text(resource.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: width, alignment: .leading)
    }
}

/// A list row.
struct ResourceRow: View {
    @Environment(PlayerStore.self) private var player
    let resource: AMResource
    var showsArtwork = true

    var body: some View {
        Group {
            if resource.opensDetail {
                NavigationLink(value: resource) { content }
            } else {
                Button { player.play(resource) } label: { content }
                    .buttonStyle(.plain)
            }
        }
        .contextMenu { ResourceMenu(resource: resource) }
    }

    private var content: some View {
        HStack(spacing: 12) {
            if showsArtwork {
                ArtworkView(
                    artwork: resource.attributes?.artwork,
                    pixelSize: 160,
                    cornerRadius: resource.kind == .artist ? 26 : 6
                )
                .frame(width: 52, height: 52)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(resource.title)
                    .font(.body)
                    .lineLimit(1)
                if !resource.subtitle.isEmpty {
                    Text(resource.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

/// Album, playlist or artist: header, Play / Shuffle, and the contents.
struct ResourceDetailView: View {
    @Environment(PlayerStore.self) private var player
    let resource: AMResource

    @State private var children: [AMResource] = []
    @State private var isLoading = true
    @State private var failure: String?

    var body: some View {
        List {
            Section {
                VStack(spacing: 14) {
                    ArtworkView(
                        artwork: resource.attributes?.artwork,
                        pixelSize: 900,
                        cornerRadius: resource.kind == .artist ? 120 : 16
                    )
                    .frame(width: 240, height: 240)
                    .shadow(color: .black.opacity(0.25), radius: 18, y: 10)

                    VStack(spacing: 2) {
                        Text(resource.title)
                            .font(.title2.bold())
                            .multilineTextAlignment(.center)
                        Text(resource.subtitle)
                            .foregroundStyle(.secondary)
                    }

                    if resource.kind != .artist {
                        GlassEffectContainer(spacing: 12) {
                            HStack(spacing: 12) {
                                Button { player.play(resource) } label: {
                                    Label("Play", systemImage: "play.fill")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.glassProminent)
                                Button { player.playShuffled(resource) } label: {
                                    Label("Shuffle", systemImage: "shuffle")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.glass)
                            }
                            .controlSize(.large)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }

            Section {
                if isLoading {
                    ProgressView().frame(maxWidth: .infinity)
                } else if let failure {
                    Text(failure).foregroundStyle(.secondary)
                } else {
                    ForEach(Array(children.enumerated()), id: \.offset) { _, child in
                        ResourceRow(resource: child, showsArtwork: resource.kind == .artist)
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(resource.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard let music = player.music else { return }
            if let inline = resource.tracks, !inline.isEmpty {
                children = inline
                isLoading = false
                return
            }
            do {
                children = try await music.children(of: resource)
            } catch {
                failure = error.localizedDescription
            }
            isLoading = false
        }
    }
}
