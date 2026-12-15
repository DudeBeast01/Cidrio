import SwiftUI
import PlasmaKit

struct RootView: View {
    @State private var showNowPlaying = false
    @Namespace private var playerSpace
    @State private var selection: RootTab = .home
    /// True while the tab bar has shrunk around the mini player.
    @State private var collapsed = false

    enum RootTab: Hashable { case home, new, radio, library, search }

    var body: some View {
        TabView(selection: $selection) {
            Tab("Home", systemImage: "house.fill", value: RootTab.home) {
                HomeView()
            }
            Tab("New", systemImage: "square.grid.2x2.fill", value: RootTab.new) {
                NewView()
            }
            Tab("Radio", systemImage: "dot.radiowaves.left.and.right", value: RootTab.radio) {
                RadioView()
            }
            Tab("Library", systemImage: "music.note.square.stack.fill", value: RootTab.library) {
                LibraryView()
            }
            // A normal tab, so Search sits inside the bar like Apple Music.
            Tab("Search", systemImage: "magnifyingglass", value: RootTab.search) {
                SearchView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory {
            MiniPlayer(space: playerSpace, collapsed: $collapsed) { showNowPlaying = true }
        }
        .overlay(alignment: .bottomTrailing) {
            // When the bar shrinks, Search steps out as its own circle.
            if collapsed && selection != .search {
                Button { selection = .search } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 20, weight: .medium))
                        .frame(width: 52, height: 52)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .padding(.trailing, 20)
                .padding(.bottom, 8)
                .accessibilityLabel("Search")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.smooth, value: collapsed)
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
    @Binding var collapsed: Bool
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

            // The collapsed bar only has room for play and pause.
            if placement != .inline {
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
        // Leave room for the separate Search circle when collapsed.
        .padding(.trailing, placement == .inline ? 56 : 0)
        .onChange(of: placement == .inline, initial: true) { _, inline in collapsed = inline }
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
