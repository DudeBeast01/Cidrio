import SwiftUI
import UIKit

/// The home screen icons Cidrio can wear. `cidrio` is the standard one from
/// the asset catalogue; the rest are alternate icon sets named
/// `AppIcon-<Name>` and listed in `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`
/// in `project.yml`. The pictures are drawn by `Tools/icons/make_icons.py`.
enum AppIconChoice: String, CaseIterable, Identifiable {
    case cidrio
    case christmas
    case beach
    case future
    case graphite
    case sunset

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cidrio: "Cidrio"
        case .christmas: "Christmas"
        case .beach: "Beach"
        case .future: "2099"
        case .graphite: "Graphite"
        case .sunset: "Sunset"
        }
    }

    /// What `UIApplication.setAlternateIconName` takes. `nil` is the standard icon.
    var alternateName: String? {
        self == .cidrio ? nil : "AppIcon-\(rawValue.capitalized)"
    }

    /// The small picture shown in Settings.
    var previewName: String { "IconPreview-\(rawValue.capitalized)" }

    static func current() -> AppIconChoice {
        let name = UIApplication.shared.alternateIconName
        return allCases.first { $0.alternateName == name } ?? .cidrio
    }
}

/// Pick the icon on the Home Screen. iOS shows its own "You have changed the
/// icon" notice when it changes; apps can't turn that off.
struct AppIconsView: View {
    @Bindable private var settings = AppSettings.shared
    @State private var selected = AppIconChoice.current()
    @State private var failure: String?

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 18)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 22) {
                ForEach(AppIconChoice.allCases) { icon in
                    Button { choose(icon) } label: { tile(icon) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(icon.title) icon\(icon == selected ? ", selected" : "")")
                }
            }
            .padding()

            VStack(alignment: .leading, spacing: 8) {
                if !UIApplication.shared.supportsAlternateIcons {
                    Text("This copy of the app can't change its icon.")
                        .foregroundStyle(.red)
                }
                if let failure {
                    Text(failure).foregroundStyle(.red)
                }
                Text("Tap an icon to put it on your Home Screen. iOS will tell you the icon changed.")
                    .foregroundStyle(.secondary)
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
        }
        .navigationTitle("App Icon")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { selected = AppIconChoice.current() }
    }

    private func tile(_ icon: AppIconChoice) -> some View {
        VStack(spacing: 8) {
            Image(icon.previewName)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(icon == selected ? Color.accentColor : Color.primary.opacity(0.12),
                                      lineWidth: icon == selected ? 3 : 1)
                )
                .overlay(alignment: .bottomTrailing) {
                    if icon == selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Accent.onFill, Color.accentColor)
                            .padding(6)
                    }
                }
            Text(icon.title)
                .font(.subheadline.weight(icon == selected ? .semibold : .regular))
        }
    }

    private func choose(_ icon: AppIconChoice) {
        guard icon != selected else { return }
        settings.tap()
        failure = nil
        Task { @MainActor in
            do {
                try await UIApplication.shared.setAlternateIconName(icon.alternateName)
                selected = icon
            } catch {
                failure = "Couldn't change the icon: \(error.localizedDescription)"
            }
        }
    }
}
