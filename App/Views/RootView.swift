import SwiftUI
import CidrioKit

struct RootView: View {
    @Environment(PlayerStore.self) private var player
    @State private var showNowPlaying = false
    @Namespace private var playerSpace
    @State private var selection: RootTab = .home
    @Bindable private var settings = AppSettings.shared

    private var contentTint: Color { settings.activeTheme.tintOverride ?? Color.accentColor }

    enum RootTab: Hashable { case home, new, radio, library, search }

    var body: some View {
        // Apple's own tab bar and bottom accessory, so the glass and the
        // collapse on scroll are the system's. Search always has the search
        // role, so the system draws it as its own circle and moves it itself
        // when the bar collapses. Changing the role while the app runs made
        // the tab rebuild in the middle of the bar's animation.
        TabView(selection: $selection) {
            Tab("Home", systemImage: "house.fill", value: RootTab.home) {
                HomeView().tint(contentTint)
            }
            Tab("New", systemImage: "square.grid.2x2.fill", value: RootTab.new) {
                NewView().tint(contentTint)
            }
            Tab("Radio", systemImage: "dot.radiowaves.left.and.right", value: RootTab.radio) {
                RadioView().tint(contentTint)
            }
            Tab("Library", systemImage: "music.note.square.stack.fill", value: RootTab.library) {
                LibraryView().tint(contentTint)
            }
            Tab("Search", systemImage: "magnifyingglass", value: RootTab.search, role: .search) {
                SearchView().tint(contentTint)
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        // The selected tab stays blue. Each screen above sets its own tint, so
        // the blue doesn't spread to them.
        .tint(settings.activeTheme.tintOverride ?? Color.blue)
        .overlay(alignment: .top) {
            if let toast = player.toast {
                Text(toast)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .animation(.smooth, value: player.toast)
        .tabViewBottomAccessory {
            MiniPlayer(space: playerSpace) { showNowPlaying = true }
        }
        .modifier(AppSheetHost())
        .task { await AIPicks.shared.keepInSync() }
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
                HStack(spacing: 5) {
                    MarqueeText(
                        text: player.nowPlaying?.displayName ?? "Not Playing",
                        font: .system(size: 16, weight: .semibold),
                        hugs: true
                    )
                    if AIPicks.shared.contains(player.nowPlaying) { DJBadge() }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(.smooth, value: AIPicks.shared.contains(player.nowPlaying))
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
        // Swipe the mini player sideways to change song.
        .gesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    let dx = value.translation.width, dy = value.translation.height
                    guard abs(dx) > 50, abs(dx) > abs(dy) * 1.5 else { return }
                    if dx < 0 { player.next() } else { player.previous() }
                }
        )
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
