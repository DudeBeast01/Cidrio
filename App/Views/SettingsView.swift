import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(DeviceStore.self) private var devices
    @Bindable private var settings = AppSettings.shared

    @State private var showWelcome = false
    @State private var confirmClear = false
    @State private var cacheSize = ""

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Appearance") {
                    NavigationLink {
                        ThemesView()
                    } label: {
                        Label("Themes", systemImage: "paintpalette")
                    }
                }

                Section("Playback") {
                    Toggle("Haptics", isOn: $settings.hapticsEnabled)
                    Toggle("Show Lossless Badge", isOn: $settings.showQualityBadge)
                }

                Section {
                    Toggle("Lock Screen Controls", isOn: $settings.lockScreenControls)
                    Toggle("Live Activity", isOn: $settings.liveActivity)
                } header: {
                    Text("Lock Screen")
                } footer: {
                    Text("Shows the song on the Lock Screen and in the Dynamic Island, with play, skip and a progress bar. To stay running in the background, Plasma plays a silent track while music is playing, which uses a little battery. Turn both off to stop it.")
                }

                Section {
                    Toggle("Reconnect Automatically", isOn: $settings.autoReconnect)
                } header: {
                    Text("Connection")
                } footer: {
                    Text("Connects to the last computer you used when Plasma opens. \(devices.devices.count) saved.")
                }

                Section {
                    LabeledContent("Image Cache", value: cacheSize)
                    Button("Clear Image Cache", role: .destructive) { confirmClear = true }
                } header: {
                    Text("Storage")
                } footer: {
                    Text("Album art is kept on this phone so it loads faster. Clearing it only means it downloads again.")
                }

                Section("About") {
                    NavigationLink {
                        ChangelogView()
                    } label: {
                        Label("Changelog", systemImage: "list.bullet.rectangle")
                    }
                    Button {
                        showWelcome = true
                    } label: {
                        Label("Show Welcome Tour", systemImage: "sparkles")
                    }
                    LabeledContent("Version", value: version)
                    Link(destination: URL(string: "https://github.com/DudeBeast01/Project-Switchboard")!) {
                        Label("Source Code", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    NavigationLink {
                        LicenseView()
                    } label: {
                        Label("Licence", systemImage: "doc.text")
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Clear the image cache?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear Cache", role: .destructive) {
                    ArtworkLoader.shared.clear()
                    cacheSize = ArtworkLoader.shared.diskUsageText
                }
            }
            .fullScreenCover(isPresented: $showWelcome) {
                OnboardingView { showWelcome = false }
            }
            .onAppear { cacheSize = ArtworkLoader.shared.diskUsageText }
        }
    }
}

/// Themes come next; the section is here so there is somewhere to put them.
struct ThemesView: View {
    var body: some View {
        List {
            Section {
                EmptyView()
            } footer: {
                Text("Themes are coming soon.")
            }
        }
        .navigationTitle("Themes")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LicenseView: View {
    var body: some View {
        ScrollView {
            Text("""
            Plasma Remote is free software, licensed under the Apache License 2.0.

            It is an independent app and is not made by or affiliated with Apple or the Cider project. Apple Music is a trademark of Apple Inc.

            No code from Cider Remote or Squirkle Connect is used. Plasma was written from the public behaviour of Cider's API.

            The full licence and attributions are in the LICENSE and NOTICE files of the source repository.
            """)
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Licence")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The gear at the top left, beside Devices.
struct SettingsButton: View {
    @State private var show = false

    var body: some View {
        Button {
            show = true
        } label: {
            Image(systemName: "gearshape")
        }
        .accessibilityLabel("Settings")
        .sheet(isPresented: $show) {
            SettingsView()
        }
    }
}
