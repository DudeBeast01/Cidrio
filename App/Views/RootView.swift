import SwiftUI
import PlasmaKit

/// Whether the bottom bar has split apart because the page is scrolling down.
@Observable
@MainActor
final class BottomBarState {
    var collapsed = false
}

extension View {
    /// Scroll down to split the bottom bar, scroll up (or reach the top) to
    /// join it again. Put it on the content that holds the page's scroll view.
    func collapsesBottomBar() -> some View {
        modifier(CollapsesBottomBar())
    }
}

private struct CollapsesBottomBar: ViewModifier {
    @Environment(BottomBarState.self) private var bar

    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { old, new in
            if new <= 4 {
                if bar.collapsed { bar.collapsed = false }
            } else if new > old + 6 {
                if !bar.collapsed { bar.collapsed = true }
            } else if new < old - 6 {
                if bar.collapsed { bar.collapsed = false }
            }
        }
    }
}

struct RootView: View {
    @State private var showNowPlaying = false
    @Namespace private var playerSpace
    @Namespace private var glassSpace
    @State private var selection: RootTab = .home
    @State private var bar = BottomBarState()
    @Bindable private var settings = AppSettings.shared

    enum RootTab: Hashable, CaseIterable {
        case home, new, radio, library, search

        var title: String {
            switch self {
            case .home: "Home"
            case .new: "New"
            case .radio: "Radio"
            case .library: "Library"
            case .search: "Search"
            }
        }

        var icon: String {
            switch self {
            case .home: "house.fill"
            case .new: "square.grid.2x2.fill"
            case .radio: "dot.radiowaves.left.and.right"
            case .library: "music.note.square.stack.fill"
            case .search: "magnifyingglass"
            }
        }
    }

    var body: some View {
        // The system tab bar is hidden; the bar below replaces it so Search can
        // sit inside it and then split off, which the system bar can't do.
        TabView(selection: $selection) {
            Tab(RootTab.home.title, systemImage: RootTab.home.icon, value: RootTab.home) {
                HomeView().toolbarVisibility(.hidden, for: .tabBar)
            }
            Tab(RootTab.new.title, systemImage: RootTab.new.icon, value: RootTab.new) {
                NewView().toolbarVisibility(.hidden, for: .tabBar)
            }
            Tab(RootTab.radio.title, systemImage: RootTab.radio.icon, value: RootTab.radio) {
                RadioView().toolbarVisibility(.hidden, for: .tabBar)
            }
            Tab(RootTab.library.title, systemImage: RootTab.library.icon, value: RootTab.library) {
                LibraryView().toolbarVisibility(.hidden, for: .tabBar)
            }
            Tab(RootTab.search.title, systemImage: RootTab.search.icon, value: RootTab.search) {
                SearchView().toolbarVisibility(.hidden, for: .tabBar)
            }
        }
        .toolbarVisibility(.hidden, for: .tabBar)
        .environment(bar)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .onChange(of: selection) { _, _ in bar.collapsed = false }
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

    // MARK: - Bottom bar

    private var bottomBar: some View {
        GlassEffectContainer(spacing: 14) {
            if bar.collapsed {
                collapsedBar
            } else {
                expandedBar
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
        .animation(.smooth(duration: 0.4), value: bar.collapsed)
    }

    /// The mini player above one bar holding every tab, Search included.
    private var expandedBar: some View {
        VStack(spacing: 8) {
            MiniPlayer(space: playerSpace, compact: false) { showNowPlaying = true }
                .frame(height: 56)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("mini", in: glassSpace)

            HStack(spacing: 0) {
                ForEach(RootTab.allCases, id: \.self) { tab in
                    Button {
                        selection = tab
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: tab.icon).font(.system(size: 22))
                            Text(tab.title).font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(selection == tab ? Color.accentColor : .primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background {
                            if selection == tab {
                                Capsule().fill(Color.accentColor.opacity(0.14))
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tab.title)
                }
            }
            .padding(5)
            .glassEffect(.regular, in: .capsule)
            .glassEffectID("tabs", in: glassSpace)
        }
    }

    /// Split into the current tab, the mini player and Search.
    private var collapsedBar: some View {
        HStack(spacing: 10) {
            Button {
                bar.collapsed = false
            } label: {
                Image(systemName: selection.icon)
                    .font(.system(size: 22))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 56, height: 56)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .glassEffectID("tabs", in: glassSpace)
            .accessibilityLabel(selection.title)

            MiniPlayer(space: playerSpace, compact: true) { showNowPlaying = true }
                .frame(height: 56)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("mini", in: glassSpace)

            Button {
                selection = .search
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 22))
                    .foregroundStyle(selection == .search ? Color.accentColor : .primary)
                    .frame(width: 56, height: 56)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .glassEffectID("search", in: glassSpace)
            .accessibilityLabel("Search")
        }
    }
}

struct MiniPlayer: View {
    @Environment(PlayerStore.self) private var player
    let space: Namespace.ID
    /// True when the bar has split and only play and pause fit.
    var compact = false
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
            if !compact {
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
