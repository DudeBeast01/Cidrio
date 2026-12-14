import SwiftUI

@main
struct PlasmaApp: App {
    @State private var player = PlayerStore()
    @State private var devices = DeviceStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(player)
                .environment(devices)
                .task { player.autoConnect(using: devices) }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { player.resumeIfNeeded() }
                }
        }
    }
}
