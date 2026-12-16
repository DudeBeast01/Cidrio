import SwiftUI
import PlasmaKit

struct RootView: View {
    @State private var showNowPlaying = false
    @Namespace private var playerSpace
    @State private var selection: RootTab = .home
    /// True while the tab bar has shrunk around the mini player.
    @State private var collapsed = false
    @Bindable private var settings = AppSettings.shared

    enum RootTab: Hashable { case home, new, radio, library, search }

    var body: some View {
        // Apple's own tab bar and bottom accessory, so the glass and the
        // collapse on scroll are the system's. Search is a normal tab inside
        // the bar while it is full size. When the bar collapses it takes the
        // search role, which the system draws as its own circle beside the
        // mini player (like the Library circle on the left).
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
            Tab("Search", systemImage: "magnifyingglass", value: RootTab.search,
                role: collapsed ? .search : nil) {
                SearchView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory {
            MiniPlayer(space: playerSpace, collapsed: $collapsed) { showNowPlaying = true }
        }
        // On its own anchor so it can't clash with the player's cover.
        .background {
            Color.clear.fullScreenCover(isPresented: Binding(
                get: { !settings.hasOnboarded },
                set: { if !$0 { settings.hasOnboarded = true } }
            )) {
                OnboardingView { settings.hasOnboarded = true }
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
    /// Reported upward so the Search tab can change role with the bar.
    @Binding var collapsed: Bool
    @State private var pending: Task<Void, Never>?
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
            .disabled(!player.canControl)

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
                .disabled(!player.canControl)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .onChange(of: placement == .inline, initial: true) { _, inline in
            // The role changes just after the system finishes moving the bar
            // and without its own animation, so the two never fight.
            pending?.cancel()
            pending = Task {
                if inline { try? await Task.sleep(for: .milliseconds(300)) }
                guard !Task.isCancelled else { return }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { collapsed = inline }
            }
        }
    }
}

/// Shown on screens that need a connection.
struct NotConnectedView: View {
    @Environment(PlayerStore.self) private var player

    var body: some View {
        ContentUnavailableView {
            Label(
                player.isCiderPublicConnection ? "Playback Only" : "Not Connected",
                systemImage: player.isCiderPublicConnection ? "eye" : "desktopcomputer"
            )
        } description: {
            if player.isCiderPublicConnection {
                Text("Cider's Public API shares playback details only. Connect to a computer to browse or control music.")
            } else if case .failed(let message) = player.link {
                Text(message)
            } else if player.link == .connecting {
                Text("Connecting to your computer…")
            } else {
                Text("Tap the computer icon at the top left to pair with Cider on your computer.")
            }
        }
    }
}
