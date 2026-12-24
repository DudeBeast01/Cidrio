import Foundation

/// Which of Cider's REST APIs to use.
public enum APIVersion: String, CaseIterable, Identifiable, Sendable {
    /// V1 for playback, V2 where it does more (queue edits, falling back to
    /// V1, and the audio settings).
    case auto
    case v1
    /// Everything through V2. Needs Cider 4.1.
    case v2

    public static let storageKey = "cidrio.apiVersion"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .auto: return "Auto"
        case .v1: return "V1"
        case .v2: return "V2"
        }
    }

    /// The saved choice, Auto until the person picks.
    public static var current: APIVersion {
        APIVersion(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .auto
    }
}
