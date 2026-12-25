import SwiftUI
import Observation

/// The menus opened from the top left. They are presented from the root of the
/// app, not from the button, so they stay open when the screen underneath
/// rebuilds (reconnecting, changing theme, switching the Cider API).
@MainActor
@Observable
final class AppSheets {
    static let shared = AppSheets()

    enum Sheet: String, Identifiable {
        case devices, settings, sid
        var id: String { rawValue }
    }

    var open: Sheet?
}

struct AppSheetHost: ViewModifier {
    @Bindable private var sheets = AppSheets.shared

    func body(content: Content) -> some View {
        content.background {
            // Its own anchor, so it can't clash with the player's cover.
            Color.clear.sheet(item: $sheets.open) { sheet in
                switch sheet {
                case .devices: DevicesView()
                case .settings: SettingsView()
                case .sid: SidView()
                }
            }
        }
    }
}
