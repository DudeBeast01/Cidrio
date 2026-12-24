import SwiftUI

/// The accent is black in light mode and white in dark mode, as in Apple
/// Music. Themes with their own colour keep it.
@MainActor
enum Accent {
    private static var isPlain: Bool { AppSettings.shared.activeTheme.tintOverride == nil }

    /// Text and symbols drawn on top of an accent-filled shape.
    static var onFill: Color { isPlain ? Color(.systemBackground) : .white }

    /// Switches stay green, so on and off are easy to tell apart.
    static var switchTint: Color? { isPlain ? .green : AppSettings.shared.activeTheme.tintOverride }
}
