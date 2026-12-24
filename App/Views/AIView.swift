import SwiftUI
import CidrioKit

/// The AI DJ: say what you want, get a mix from Apple Music, play it in Cider.
struct AIView: View {
    @Environment(PlayerStore.self) private var player
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @AppStorage("cidrio.ai.provider") private var sourceName = DJSource.current.rawValue
    @AppStorage("cidrio.ai.count") private var count = 15
    @State private var session = DJSession.shared
    @State private var model = ""
    @State private var showSettings = false
    @State private var hasKey = false
    @FocusState private var typing: Bool

    private static let moods = [
        "Chill evening", "Road trip", "Deep focus", "Party starters",
        "2000s throwbacks", "Rainy day", "Workout energy", "Sunday morning",
    ]

    private var source: DJSource {
        let saved = DJSource(rawValue: sourceName) ?? .claude
        return DJSource.choices.contains(saved) ? saved : DJSource.current
    }

    private var canMake: Bool {
        hasKey && player.music != nil
            && !session.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        // Plain system parts (grouped list, large title, glass bars), so the
        // page looks and behaves like the rest of iOS.
        NavigationStack {
            List {
                requestSection
                optionsSection
                if let problem = session.problem {
                    Section {
                        Label(problem, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }
                }
                if let progress = session.progress {
                    Section {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text(progress).foregroundStyle(.secondary)
                        }
                    }
                }
                if !session.songs.isEmpty { mixSection }
            }
            .scrollDismissesKeyboard(.interactively)
            .animation(.smooth, value: session.songs)
            .animation(.smooth, value: session.isWorking)
            .animation(.smooth, value: session.problem)
            .animation(.smooth, value: sourceName)
            .navigationTitle("AI DJ")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("AI Keys", systemImage: "key") { showSettings = true }
                }
            }
            .safeAreaBar(edge: .bottom) { actionBar }
            .sheet(isPresented: $showSettings, onDismiss: refresh) {
                NavigationStack { AISettingsView(showsDone: true) }
            }
            .onAppear(perform: refresh)
            .onChange(of: sourceName) { refresh() }
        }
    }

    private var requestSection: some View {
        Section {
            TextField(
                "What should we play?",
                text: $session.prompt,
                // Brighter than the usual placeholder in dark mode.
                prompt: scheme == .dark
                    ? Text("A mood, a moment, an artist…").foregroundStyle(Color.white.opacity(0.6))
                    : Text("A mood, a moment, an artist…"),
                axis: .vertical
            )
                .lineLimit(2...4)
                .focused($typing)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Self.moods, id: \.self) { mood in
                        Button(mood) { session.prompt = mood }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                    }
                }
                .darkReadable()
            }
            .scrollIndicators(.hidden)
        } header: {
            Text("What should we play?")
                .foregroundStyle(scheme == .dark ? Color.white : Color.secondary)
        }
    }

    private var optionsSection: some View {
        Section {
            Picker("DJ", selection: $sourceName) {
                ForEach(DJSource.choices) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.menu)
            if let provider = source.provider {
                LabeledContent("Model") {
                    ModelMenu(provider: provider, selection: $model)
                        .labelsHidden()
                }
            }
            Picker("Length", selection: $count) {
                ForEach([5, 10, 15, 20, 25, 30], id: \.self) { Text("\($0) songs").tag($0) }
            }
            .pickerStyle(.menu)
        } footer: {
            Text(footnote)
                .foregroundStyle(scheme == .dark ? Color.white.opacity(0.7) : Color.secondary)
        }
    }

    private var actionBar: some View {
        Button {
            if session.isWorking {
                session.stop()
            } else if !hasKey {
                showSettings = true
            } else if player.music == nil {
                AppSheets.shared.open = .devices
            } else if session.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                typing = true
            } else if let music = player.music {
                typing = false
                session.make(count: count, source: source, music: music)
            }
        } label: {
            Label(actionTitle, systemImage: actionSymbol)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .disabled(scheme != .dark && !session.isWorking && hasKey && !canMake)
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private var actionTitle: String {
        if session.isWorking { return "Stop" }
        return hasKey ? "Make My Mix" : "Add Your \(source.title) Key"
    }

    private var actionSymbol: String {
        if session.isWorking { return "stop.fill" }
        return hasKey ? "sparkles" : "key.fill"
    }

    private var mixSection: some View {
        Section {
            if !session.isWorking {
                Button("Play Mix", systemImage: "play.fill") {
                    player.playList(session.songs, shuffled: false, fromDJ: true)
                    player.showToast("Playing Your Mix")
                }
                Button("Add to Queue", systemImage: "text.append") {
                    player.queueSongs(session.songs, fromDJ: true)
                }
            }
            ForEach(session.songs) { song in row(song) }
        } header: {
            Text("Your Mix · \(session.songs.count) songs")
        }
    }

    private func row(_ song: AMResource) -> some View {
        Button {
            player.play(song, fromDJ: true)
        } label: {
            HStack(spacing: 12) {
                ArtworkView(artwork: song.attributes?.artwork, pixelSize: 120, cornerRadius: 8)
                    .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 1) {
                    Text(song.attributes?.displayName ?? "").lineLimit(1)
                    Text(song.attributes?.artistName ?? "")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var footnote: String {
        if player.music == nil { return "Connect to a computer to make a mix." }
        if source == .apple { return "Free, with Apple Intelligence on this iPhone. AI can make mistakes." }
        return "Your request is sent to \(source.title) with your own API key, which may cost money. AI can make mistakes."
    }

    private func refresh() {
        sourceName = source.rawValue
        hasKey = source.isReady
        if let provider = source.provider { model = AIVault.model(for: provider) }
    }
}
