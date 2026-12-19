import SwiftUI

@main
struct PlasmaApp: App {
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
                .tint(AppSettings.shared.activeTheme.tintOverride)
                .preferredColorScheme(AppSettings.shared.activeTheme.scheme)
                .task {
                    NowPlayingCoordinator.shared.attach(player)
                    if AppSettings.shared.autoReconnect { player.autoConnect(using: devices) }
                    if AppSettings.shared.autoUpdateCheck {
                        await UpdateChecker.shared.checkIfDue()
                        if let release = UpdateChecker.shared.available {
                            player.showToast("Plasma \(release.version) is available")
                        }
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        player.resumeIfNeeded()
                        NowPlayingCoordinator.shared.refresh()
                    }
                }
        }
    }
}
