import SwiftUI
import JackdawKit

struct RootView: View {
    @State private var showNowPlaying = false
    @State private var showDevices = false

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
            Tab("Library", systemImage: "music.note.list") {
                LibraryView()
            }
            Tab("Search", systemImage: "magnifyingglass", role: .search) {
                SearchView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory {
            HStack(spacing: 6) {
                MiniPlayer { showNowPlaying = true }
                Button {
                    showDevices = true
                } label: {
                    Image(systemName: "desktopcomputer")
                        .font(.headline)
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)
                .glassCircle(interactive: true)
                .padding(.trailing, 12)
                .accessibilityLabel("Devices")
            }
        }
        .sheet(isPresented: $showNowPlaying) {
            NowPlayingView()
        }
        .sheet(isPresented: $showDevices) {
            DevicesView()
        }
    }
}

struct MiniPlayer: View {
    @Environment(PlayerStore.self) private var player
    var onTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(artwork: player.nowPlaying?.artwork, pixelSize: 120, cornerRadius: 8)
                .frame(width: 34, height: 34)

            Text(player.nowPlaying?.displayName ?? "Not Playing")
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)

            Spacer(minLength: 8)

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
                Text("Open Devices, next to the mini player, to pair with Cider on your computer.")
            }
        }
    }
}
