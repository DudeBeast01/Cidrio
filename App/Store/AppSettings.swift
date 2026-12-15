import SwiftUI
import UIKit
import Observation

/// The app's own switches, kept in UserDefaults.
@MainActor
@Observable
final class AppSettings {
    static let shared = AppSettings()

    var hapticsEnabled: Bool { didSet { save(hapticsEnabled, "settings.haptics") } }
    var autoReconnect: Bool { didSet { save(autoReconnect, "settings.autoReconnect") } }
    var showQualityBadge: Bool { didSet { save(showQualityBadge, "settings.qualityBadge") } }
    /// Plays a silent track while music plays so the Lock Screen card works
    /// and Plasma isn't suspended in the background.
    var lockScreenControls: Bool {
        didSet { save(lockScreenControls, "settings.lockScreen"); NowPlayingCoordinator.shared.refresh() }
    }
    var liveActivity: Bool {
        didSet { save(liveActivity, "settings.liveActivity"); NowPlayingCoordinator.shared.refresh() }
    }
    var hasOnboarded: Bool { didSet { save(hasOnboarded, "settings.hasOnboarded") } }

    private init() {
        let d = UserDefaults.standard
        hapticsEnabled = d.object(forKey: "settings.haptics") as? Bool ?? true
        autoReconnect = d.object(forKey: "settings.autoReconnect") as? Bool ?? true
        showQualityBadge = d.object(forKey: "settings.qualityBadge") as? Bool ?? true
        lockScreenControls = d.object(forKey: "settings.lockScreen") as? Bool ?? true
        liveActivity = d.object(forKey: "settings.liveActivity") as? Bool ?? true
        hasOnboarded = d.bool(forKey: "settings.hasOnboarded")
    }

    private func save(_ value: Bool, _ key: String) {
        UserDefaults.standard.set(value, forKey: key)
    }

    /// A light tap, when haptics are on.
    func tap(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        guard hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
}
