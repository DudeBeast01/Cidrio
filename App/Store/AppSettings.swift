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
    /// and Cidrio isn't suspended in the background.
    var lockScreenControls: Bool {
        didSet { save(lockScreenControls, "settings.lockScreen"); NowPlayingCoordinator.shared.refresh() }
    }
    /// How big the lyrics are on the player.
    var lyricsSize: LyricsSize {
        didSet { UserDefaults.standard.set(lyricsSize.rawValue, forKey: "settings.lyricsSize") }
    }
    /// Stops the screen dimming while the full player is open.
    /// Looks for a newer Cidrio release when the app opens.
    var autoUpdateCheck: Bool { didSet { save(autoUpdateCheck, "settings.autoUpdateCheck") } }
    var keepScreenAwake: Bool { didSet { save(keepScreenAwake, "settings.keepAwake") } }
    var hasOnboarded: Bool { didSet { save(hasOnboarded, "settings.hasOnboarded") } }

    /// The theme the person picked.
    var theme: AppTheme {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "settings.theme") }
    }
    /// The theme actually in use: a limited-time theme that has ended
    /// quietly falls back to Cidrio (the choice is kept for next year).
    var activeTheme: AppTheme { theme.isAvailable() ? theme : .cidrio }

    private init() {
        let d = UserDefaults.standard
        hapticsEnabled = d.object(forKey: "settings.haptics") as? Bool ?? true
        autoReconnect = d.object(forKey: "settings.autoReconnect") as? Bool ?? true
        showQualityBadge = d.object(forKey: "settings.qualityBadge") as? Bool ?? true
        lockScreenControls = d.object(forKey: "settings.lockScreen") as? Bool ?? true
        lyricsSize = LyricsSize(rawValue: d.string(forKey: "settings.lyricsSize") ?? "") ?? .standard
        autoUpdateCheck = d.object(forKey: "settings.autoUpdateCheck") as? Bool ?? true
        keepScreenAwake = d.object(forKey: "settings.keepAwake") as? Bool ?? false
        hasOnboarded = d.bool(forKey: "settings.hasOnboarded")
        theme = AppTheme(rawValue: d.string(forKey: "settings.theme") ?? "") ?? .cidrio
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

/// Lyrics text size, chosen in Settings.
enum LyricsSize: String, CaseIterable, Identifiable {
    case small, standard, large, extraLarge

    var id: String { rawValue }

    var title: String {
        switch self {
        case .small: "Small"
        case .standard: "Standard"
        case .large: "Large"
        case .extraLarge: "Extra Large"
        }
    }

    /// Multiplies the standard lyrics size.
    var scale: CGFloat {
        switch self {
        case .small: 0.82
        case .standard: 1
        case .large: 1.18
        case .extraLarge: 1.36
        }
    }
}
