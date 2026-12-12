import SwiftUI

@main
struct JackdawApp: App {
    @State private var player = PlayerStore()
    @State private var devices = DeviceStore()
    @State private var pinnedAlbums = PinnedAlbumsStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(player)
                .environment(devices)
                .environment(pinnedAlbums)
                .tint(Theme.magenta)
                .task { player.autoConnect(using: devices) }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { player.resumeIfNeeded() }
                }
        }
    }
}
