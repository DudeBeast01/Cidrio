import SwiftUI
import PlasmaKit

enum AppTab: Hashable {
    case home, new, radio, library, search
}

struct RootView: View {
    @State private var showNowPlaying = false
    @State private var selection: AppTab = .home
    @Namespace private var playerSpace

    var body: some View {
        TabView(selection: $selection) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                HomeView()
            }
            Tab("New", systemImage: "square.grid.2x2.fill", value: AppTab.new) {
                NewView()
            }
            Tab("Radio", systemImage: "dot.radiowaves.left.and.right", value: AppTab.radio) {
                RadioView()
            }
            Tab("Library", systemImage: "music.note.square.stack.fill", value: AppTab.library) {
                LibraryView()
            }
            // A normal tab, so Search sits in the bar with the others.
            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search) {
                SearchView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory {
            MiniPlayer(space: playerSpace, openSearch: { selection = .search }) {
                showNowPlaying = true
            }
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
    /// Inline when the tab bar has collapsed around the player, expanded when
    /// it sits above the bar.
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    let space: Namespace.ID
    /// Shown only while the bar is collapsed, when the Search tab is hidden.
    var openSearch: () -> Void
    var onTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(artwork: player.nowPlaying?.artwork, pixelSize: 120, cornerRadius: 8)
                .frame(width: 36, height: 36)
                .matchedTransitionSource(id: "nowPlaying", in: space)

            // Title over artist, both in full strength, as in Apple Music.
            // With little room, a long line shows its start and scrolls
            // instead of ending in "\u{2026}".
            VStack(alignment: .leading, spacing: 0) {
                MarqueeText(
                    text: player.nowPlaying?.displayName ?? "Not Playing",
                    font: .system(size: 16, weight: .semibold)
                )
                MarqueeText(
                    text: player.nowPlaying?.artistName ?? "",
                    font: .system(size: 16)
                )
            }

            Button {
                player.togglePlay()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 22))
                    .frame(width: 40, height: 40)
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")

            // Collapsed, the bar shows only the open tab, so Search gets its
            // own button here, and there is no room for next.
            if placement == .inline {
                Button(action: openSearch) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 20, weight: .semibold))
                        .frame(width: 40, height: 40)
                }
                .accessibilityLabel("Search")
            } else {
                Button {
                    player.next()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 22))
                        .frame(width: 40, height: 40)
                }
                .accessibilityLabel("Next")
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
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
