import SwiftUI
import PlasmaKit

struct RootView: View {
    @State private var showNowPlaying = false
    @Namespace private var playerSpace

    var body: some View {
        TabView {
            Tab("Home", systemImage: "house.fill") {
                HomeView()
            }
            Tab("New", systemImage: "square.grid.2x2.fill") {
                NewView()
            }
            Tab("Radio", systemImage: "dot.radiowaves.left.and.right") {
                RadioView()
            }
            Tab("Library", systemImage: "music.note.square.stack.fill") {
                LibraryView()
            }
            Tab("Search", systemImage: "magnifyingglass") {
                SearchView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory {
            MiniPlayer(space: playerSpace) { showNowPlaying = true }
        }
        .fullScreenCover(isPresented: $showNowPlaying) {
            // Opens out of the mini player's artwork, as in Apple Music.
            NowPlayingView()
                .navigationTransition(.zoom(sourceID: "nowPlaying", in: playerSpace))
        }
    }
}

struct MiniPlayer: View {
    @Environment(PlayerStore.self) private var player
    let space: Namespace.ID
    var onTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(artwork: player.nowPlaying?.artwork, pixelSize: 120, cornerRadius: 8)
                .frame(width: 34, height: 34)
                .matchedTransitionSource(id: "nowPlaying", in: space)

            // When the bar collapses there is little room, so a long title
            // shows its start and scrolls instead of ending in "…".
            MarqueeText(
                text: player.nowPlaying?.displayName ?? "Not Playing",
                font: .subheadline.weight(.semibold)
            )

            Button {
                player.togglePlay()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .frame(width: 36, height: 36)
            }
            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.title3)
                    .frame(width: 36, height: 36)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

/// Shown on screens that need a connection.
struct NotConnectedView: View {
    @Environment(PlayerStore.self) private var player

    var body: some View {
        ContentUnavailableView {
            Label("Not Connected", systemImage: "desktopcomputer")
        } description: {
            if case .failed(let message) = player.link {
                Text(message)
            } else if player.link == .connecting {
                Text("Connecting to your computer…")
            } else {
                Text("Tap the computer icon at the top left to pair with Cider on your computer.")
            }
        }
    }
}
