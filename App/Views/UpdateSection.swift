import SwiftUI

/// "Updates" in Settings: check for a newer release and install it.
struct UpdateSection: View {
    @Bindable var settings: AppSettings
    private let updates = UpdateChecker.shared
    @State private var showNotes = false

    var body: some View {
        Section {
            switch updates.state {
            case .available(let release):
                Button { showNotes = true } label: {
                    HStack {
                        Label("Cidrio \(release.version) Is Available", systemImage: "arrow.down.circle.fill")
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .foregroundStyle(.primary)
            case .checking:
                HStack {
                    Text("Checking\u{2026}")
                    Spacer()
                    ProgressView()
                }
            default:
                Button {
                    Task { await updates.check() }
                } label: {
                    Label("Check for Updates", systemImage: "arrow.triangle.2.circlepath")
                }
                if case .upToDate = updates.state {
                    Label("Cidrio is up to date", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                }
                if case .failed(let message) = updates.state {
                    Text(message).foregroundStyle(.orange)
                }
            }
            Toggle("Check Automatically", isOn: $settings.autoUpdateCheck)
                .tint(Accent.switchTint)
        } header: {
            Text("Updates")
        } footer: {
            Text("An iPhone app can't replace itself. When a new version is out, Cidrio fetches the file and hands it to AltStore or SideStore, or saves it for Sideloadly, the same way you installed it.")
        }
        .sheet(isPresented: $showNotes) {
            if let release = updates.available { UpdateSheet(release: release) }
        }
    }
}

private struct UpdateSheet: View {
    let release: AppRelease
    @Environment(\.dismiss) private var dismiss
    private let updates = UpdateChecker.shared

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Installed", value: updates.current)
                    LabeledContent("New", value: release.version)
                }
                if let notes = release.body, !notes.isEmpty {
                    Section("What\u{2019}s New") {
                        Text(notes).font(.callout)
                    }
                }
                Section {
                    Button {
                        updates.install(release, with: "altstore")
                    } label: {
                        Label("Install with AltStore", systemImage: "arrow.down.app")
                    }
                    Button {
                        updates.install(release, with: "sidestore")
                    } label: {
                        Label("Install with SideStore", systemImage: "arrow.down.app")
                    }
                    Button {
                        updates.download(release)
                    } label: {
                        Label(release.ipa == nil ? "Open Release Page" : "Download the .ipa",
                              systemImage: "square.and.arrow.down")
                    }
                } footer: {
                    if release.ipa == nil {
                        Text("This release has no installable file attached yet, so the buttons open its page on GitHub.")
                    }
                }
            }
            .navigationTitle("Update")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
