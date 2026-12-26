import SwiftUI
import CidrioKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(DeviceStore.self) private var devices
    @Environment(PlayerStore.self) private var player
    @AppStorage(APIVersion.storageKey) private var apiVersion = APIVersion.auto.rawValue
    @Bindable private var settings = AppSettings.shared

    @State private var showWelcome = false
    @State private var confirmClear = false
    @State private var cacheSize = ""

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0.0"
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
                    NavigationLink {
                        AppIconsView()
                    } label: {
                        Label("App Icon", systemImage: "app.badge")
                    }
                }

                Section("Playback") {
                    Toggle("Haptics", isOn: $settings.hapticsEnabled)
                        .tint(Accent.switchTint)
                    Toggle("Keep Screen On in Player", isOn: $settings.keepScreenAwake)
                        .tint(Accent.switchTint)
                    Toggle("Show Lossless Badge", isOn: $settings.showQualityBadge)
                        .tint(Accent.switchTint)
                }

                Section {
                    Picker("Text Size", selection: $settings.lyricsSize) {
                        ForEach(LyricsSize.allCases) { size in
                            Text(size.title).tag(size)
                        }
                    }
                } header: {
                    Text("Lyrics")
                } footer: {
                    Text("How big the words are on the player. Long lines wrap onto more rows at the larger sizes.")
                }

                Section {
                    Toggle("Lock Screen Controls", isOn: $settings.lockScreenControls)
                        .tint(Accent.switchTint)
                } header: {
                    Text("Lock Screen")
                } footer: {
                    Text("Shows the song on the Lock Screen with play, skip and a progress bar. To stay running in the background, Cidrio plays a silent track while music is playing, which uses a little battery. Turn it off to stop it.")
                }

                Section {
                    Toggle("Reconnect Automatically", isOn: $settings.autoReconnect)
                        .tint(Accent.switchTint)
                    Picker("Cider API", selection: $apiVersion) {
                        ForEach(APIVersion.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                } header: {
                    Text("Connection")
                } footer: {
                    Text("Connects to the last computer you used when Cidrio opens. \(devices.devices.count) saved. Keep Cider API on Auto unless something isn't working. V1 has no audio settings; V2 needs Cider 4.1.")
                }

                Section {
                    LabeledContent("Image Cache", value: cacheSize)
                    Button("Clear Image Cache", role: .destructive) { confirmClear = true }
                } header: {
                    Text("Storage")
                } footer: {
                    Text("Album art is kept on this phone so it loads faster. Clearing it only means it downloads again.")
                }

                Section {
                    NavigationLink {
                        AudioSettingsView()
                    } label: {
                        Label("Cider Audio", systemImage: "slider.horizontal.3")
                    }
                } footer: {
                    Text("Crossfade, Automix, Dolby Atmos and the Smart Queue Optimizer on your computer. Needs Cider 4.1.")
                }

                Section {
                    NavigationLink {
                        AISettingsView()
                    } label: {
                        Label("AI DJ Keys", systemImage: "sparkles")
                    }
                } footer: {
                    Text(DJSource.onDeviceAvailable
                         ? "The AI DJ is free with Apple Intelligence. Keys are only needed for Claude, ChatGPT or Gemini."
                         : "Let Claude, ChatGPT or Gemini choose songs, with your own API key.")
                }

                CiderSyncSection()

                if #available(iOS 27.0, *), DJSource.onDeviceAvailable {
                    Section {
                        Label("Play something chill on Cidrio", systemImage: "waveform")
                        Label("Play Blinding Lights on Cidrio", systemImage: "waveform")
                    } header: {
                        Text("Siri AI")
                    } footer: {
                        Text("Ask Siri for a song, an artist or a mood.")
                    }
                }

                UpdateSection(settings: settings)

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
                    NavigationLink {
                        DiagnosticsView()
                    } label: {
                        Label("Diagnostics", systemImage: "stethoscope")
                    }
                    LabeledContent("Version", value: version)
                    Link(destination: URL(string: "https://github.com/DudeBeast01/Plasma")!) {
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
                    ResponseCache.shared.clear()
                    cacheSize = ArtworkLoader.shared.diskUsageText
                }
            }
            .onChange(of: apiVersion) {
                // Reconnect so everything is read again through the chosen API.
                if let device = player.device { player.connect(to: device) }
            }
            .fullScreenCover(isPresented: $showWelcome) {
                OnboardingView { showWelcome = false }
            }
            .onAppear { cacheSize = ArtworkLoader.shared.diskUsageText }
        }
    }
}

/// Pick a theme. Each card shows the real scenery.
struct ThemesView: View {
    @Bindable private var settings = AppSettings.shared

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 18) {
                ForEach(AppTheme.allCases) { theme in
                    ThemeCard(theme: theme, selected: settings.theme == theme) {
                        guard theme.isAvailable() else { return }
                        settings.tap()
                        withAnimation(.easeInOut(duration: 0.25)) { settings.theme = theme }
                    }
                }
                Text("Themes change the colours and the scenery behind Home, New, Radio, Library and Search. Moving parts stop when Reduce Motion is on.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding()
        }
        .navigationTitle("Themes")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ThemeCard: View {
    let theme: AppTheme
    let selected: Bool
    var action: () -> Void

    private var available: Bool { theme.isAvailable() }

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                ThemeScene(theme: theme)
                LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Image(systemName: theme.symbol)
                            Text(theme.title).font(.title3.bold())
                            if theme.isLimitedTime {
                                Text("LIMITED TIME")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(.white.opacity(0.25), in: .capsule)
                            }
                        }
                        Text(available ? theme.tagline : "Back on 1 December.")
                            .font(.footnote)
                            .opacity(0.9)
                        if available, let note = theme.availabilityNote {
                            Text(note).font(.caption2).opacity(0.75)
                        }
                    }
                    Spacer()
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.white)
                    }
                }
                .foregroundStyle(.white)
                .padding(14)
            }
            .frame(height: 170)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(selected ? theme.accent : .clear, lineWidth: 3)
            )
            .saturation(available ? 1 : 0)
            .opacity(available ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .accessibilityLabel("\(theme.title) theme\(selected ? ", selected" : "")")
        .accessibilityHint(theme.tagline)
    }
}

private struct LicenseView: View {
    var body: some View {
        ScrollView {
            Text("""
            Cidrio Remote is free software, licensed under the Apache License 2.0.

            It is an independent app and is not made by or affiliated with Apple or the Cider project. Apple Music is a trademark of Apple Inc.

            No code from Cider Remote or Squirkle Connect is used. Cidrio was written from the public behaviour of Cider's API.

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
    var body: some View {
        Button {
            AppSheets.shared.open = .settings
        } label: {
            Image(systemName: "gearshape")
        }
        .accessibilityLabel("Settings")
    }
}

/// Shares the AI DJ's marks with the Cidrio DJ plugin in Cider.
struct CiderSyncSection: View {
    @Bindable private var picks = AIPicks.shared

    var body: some View {
        Section {
            TextField("Six-digit code", text: $picks.syncCode)
                .keyboardType(.numberPad)
        } header: {
            Text("AI DJ in Cider")
        } footer: {
            Text(message)
        }
    }

    private var message: String {
        switch picks.syncState {
        case .off: "Enter the code from the Cidrio helper to share AI DJ marks with Cider, and to let Cider use Apple's AI on this iPhone."
        case .unreachable: "Can't reach the helper on your computer. Is it running?"
        case .wrongCode: "That code didn't work."
        case .noPlugin: "The helper is running. Now enter the code in Cidrio DJ, inside Cider."
        case .connected: "Connected to Cider."
        }
    }
}
