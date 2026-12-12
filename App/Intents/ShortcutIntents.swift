import AppIntents
import Foundation
import JackdawKit

/// Controls the last-used computer without opening the app, so the actions
/// work from Shortcuts, Spotlight and Siri.
enum RemoteError: Error, CustomLocalizedStringResourceConvertible {
    case noDevice

    var localizedStringResource: LocalizedStringResource {
        "Set up a computer in Jackdaw first."
    }
}

enum RemoteControl {
    static func client() throws -> CiderClient {
        guard
            let id = DeviceVault.activeID,
            let endpoint = DeviceVault.loadDevices().first(where: { $0.id == id })
        else { throw RemoteError.noDevice }
        return CiderClient(endpoint: endpoint, token: DeviceVault.token(for: id))
    }
}

struct PlayPauseIntent: AppIntent {
    static var title: LocalizedStringResource = "Play or Pause"
    static var description = IntentDescription("Toggles playback on your computer.")

    func perform() async throws -> some IntentResult {
        try await RemoteControl.client().playPause()
        return .result()
    }
}

struct NextTrackIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Track"

    func perform() async throws -> some IntentResult {
        try await RemoteControl.client().next()
        return .result()
    }
}

struct PreviousTrackIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous Track"

    func perform() async throws -> some IntentResult {
        try await RemoteControl.client().previous()
        return .result()
    }
}

struct JackdawShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PlayPauseIntent(),
            phrases: ["Play or pause with \(.applicationName)"],
            shortTitle: "Play / Pause",
            systemImageName: "playpause.fill"
        )
        AppShortcut(
            intent: NextTrackIntent(),
            phrases: ["Next track with \(.applicationName)"],
            shortTitle: "Next Track",
            systemImageName: "forward.fill"
        )
        AppShortcut(
            intent: PreviousTrackIntent(),
            phrases: ["Previous track with \(.applicationName)"],
            shortTitle: "Previous Track",
            systemImageName: "backward.fill"
        )
    }
}
