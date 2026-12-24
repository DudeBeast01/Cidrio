import SwiftUI
import CidrioKit

/// Cider's sound settings (crossfade, Automix, Dolby Atmos, Listening Mode)
/// and the Smart Queue Optimizer, changed from the phone. Needs Cider 4.1 and
/// a token with the `audio` permission.
struct AudioSettingsView: View {
    @Environment(PlayerStore.self) private var player

    private enum Phase {
        case loading
        case ready
        case failed(String)
    }

    @State private var phase: Phase = .loading
    @State private var settings = AudioSettings()

    var body: some View {
        List {
            switch phase {
            case .loading:
                HStack {
                    ProgressView()
                    Text("Asking Cider…").foregroundStyle(.secondary)
                }
            case .failed(let message):
                Section {
                    Text(message)
                    Button("Try Again") { Task { await load() } }
                } footer: {
                    Text("This needs Cider 4.1 or newer. If you paired Cidrio before audio controls existed, remove the computer on the Devices screen and pair again so Cider asks for that permission.")
                }
            case .ready:
                content
            }
        }
        .navigationTitle("Cider Audio")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    @ViewBuilder
    private var content: some View {
        if settings.crossfade != nil {
            Section {
                Toggle("Crossfade", isOn: flag(\.crossfade) { try await $0.setCrossfade(enabled: $1) })
                    .tint(Accent.switchTint)
                if settings.crossfade == true, let seconds = settings.crossfadeSeconds {
                    Stepper(value: secondsBinding(seconds), in: 1...12, step: 1) {
                        LabeledContent("Length", value: "\(Int(seconds)) s")
                    }
                }
            } footer: {
                Text("Blends the end of one song into the start of the next.")
            }
        }

        if settings.automix != nil {
            Section {
                Toggle("Automix", isOn: flag(\.automix) { try await $0.setAutomix(enabled: $1) })
                    .tint(Accent.switchTint)
            } footer: {
                Text("DJ-style transitions between songs.")
            }
        }

        if settings.atmos != nil {
            Section {
                Toggle("Dolby Atmos", isOn: flag(\.atmos) { try await $0.setAtmos(enabled: $1) })
                    .tint(Accent.switchTint)
            }
        }

        if settings.listeningMode != nil {
            Section {
                Picker("Listening Mode", selection: modeBinding) {
                    Text("Off").tag("off")
                    Text("Game").tag("game")
                    Text("Anti-Fatigue").tag("antifatigue")
                }
                .disabled(!settings.listeningModeAvailable)
            } footer: {
                if !settings.listeningModeAvailable {
                    Text("Not available while Dolby Atmos passthrough is on.")
                }
            }
        }

        if settings.smartQueue != nil {
            Section {
                Toggle("Smart Queue Optimizer", isOn: flag(\.smartQueue) { client, _ in
                    try await client.toggleSmartQueue()
                })
                    .tint(Accent.switchTint)
            } footer: {
                Text("Reorders upcoming songs for smoother transitions. Needs Automix on.")
            }
        }
    }

    // MARK: - Bindings

    private func flag(
        _ path: WritableKeyPath<AudioSettings, Bool?>,
        send: @escaping (CiderClient, Bool) async throws -> Void
    ) -> Binding<Bool> {
        Binding(
            get: { settings[keyPath: path] ?? false },
            set: { value in
                settings[keyPath: path] = value
                apply { try await send($0, value) }
            }
        )
    }

    private func secondsBinding(_ current: Double) -> Binding<Double> {
        Binding(
            get: { current },
            set: { value in
                settings.crossfadeSeconds = value
                apply { try await $0.setCrossfade(seconds: value) }
            }
        )
    }

    private var modeBinding: Binding<String> {
        Binding(
            get: { settings.listeningMode ?? "off" },
            set: { value in
                settings.listeningMode = value
                apply { try await $0.setListeningMode(value) }
            }
        )
    }

    // MARK: - Talking to Cider

    private func load() async {
        guard let client = player.diagnosticClient else {
            phase = .failed("Connect to a computer first.")
            return
        }
        phase = .loading
        do {
            settings = try await client.audioSettings()
            phase = .ready
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Sends a change, then reads everything back so the screen shows what
    /// Cider really did (it can refuse, or change something else with it).
    private func apply(_ change: @escaping (CiderClient) async throws -> Void) {
        guard let client = player.diagnosticClient else { return }
        Task {
            do {
                try await change(client)
            } catch {
                player.lastError = error.localizedDescription
            }
            if let fresh = try? await client.audioSettings() { settings = fresh }
        }
    }
}
