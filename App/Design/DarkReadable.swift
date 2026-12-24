import SwiftUI

/// In dark mode, blue text on a dark grey card is hard to read, so a list
/// row or chip uses white instead. Light mode is left as it was.
private struct DarkReadable: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        if scheme == .dark {
            content.tint(.white)
        } else {
            content
        }
    }
}

extension View {
    func darkReadable() -> some View {
        modifier(DarkReadable())
    }
}
