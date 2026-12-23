import SwiftUI
import CidrioKit

/// Ask an AI for music: it names the songs, Cidrio finds them in Apple Music,
/// and Cider plays them.
struct AIView: View {
    @Environment(PlayerStore.self) private var player
    @Environment(\.dismiss) private var dismiss

    /// One suggestion, with the Apple Music song it turned out to be.
    private struct Pick: Identifiable {
        let id = UUID()
        let idea: SongIdea
        var song: AMResource?
    }

    @AppStorage("cidrio.ai.provider") private var sourceName = DJSource.current.rawValue
    @AppStorage("cidrio.ai.count") private var count = 15
    @State private var prompt = ""
    @State private var picks: [Pick] = []
    @State private var progress: String?
    @State private var problem: String?
    @State private var task: Task<Void, Never>?
    @State private var showSettings = false
    @State private var hasKey = false
    @FocusState private var typing: Bool

    private var source: DJSource {
        let saved = DJSource(rawValue: sourceName) ?? .claude
        return DJSource.choices.contains(saved) ? saved : DJSource.current
    }
    private var found: [AMResource] { picks.compactMap(\.song) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("AI", selection: $sourceName) {
                        ForEach(DJSource.choices) { Text($0.title).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    TextField("Rainy day 80s, songs like Billie Jean…", text: $prompt, axis: .vertical)
                        .lineLimit(2...5)
                        .focused($typing)
                    Stepper("\(count) songs", value: $count, in: 5...30, step: 5)
                    if !hasKey {
                        Button("Add your \(source.title) API key") { showSettings = true }
                    } else if progress != nil {
                        Button("Stop", role: .cancel) { stop() }
                    } else {
                        Button {
                            ask()
                        } label: {
                            Label("Choose Songs", systemImage: "sparkles")
                        }
                        .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || player.music == nil)
                    }
                } footer: {
                    if player.music == nil {
                        Text("Connect to a computer first.")
                    } else if source == .apple {
                        Text("Free, using Apple Intelligence on this iPhone. No key needed. It knows less music than the other choices.")
                    } else {
                        Text("Your request is sent to \(source.title) using your own API key, which may cost money.")
                    }
                }

                if let progress {
                    HStack {
                        ProgressView()
                        Text(progress).foregroundStyle(.secondary)
                    }
                }
                if let problem {
                    Text(problem).foregroundStyle(.red)
                }

                if !found.isEmpty, progress == nil {
                    Section {
                        Button {
                            player.playList(found, shuffled: false)
                            player.showToast("Playing \(found.count) Songs")
                        } label: {
                            Label("Play All", systemImage: "play.fill")
                        }
                        Button {
                            player.queueSongs(found)
                        } label: {
                            Label("Add All to Queue", systemImage: "text.line.last.and.arrowtriangle.forward")
                        }
                    }
                }

                if !picks.isEmpty {
                    Section("Picks") {
                        ForEach(picks) { pick in row(pick) }
                    }
                }
            }
            .navigationTitle("AI DJ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "key.fill")
                    }
                    .accessibilityLabel("AI Settings")
                }
            }
            .sheet(isPresented: $showSettings, onDismiss: checkKey) {
                NavigationStack { AISettingsView(showsDone: true) }
            }
            .onAppear(perform: checkKey)
            .onChange(of: sourceName) { checkKey() }
            .onDisappear { task?.cancel() }
        }
    }

    @ViewBuilder
    private func row(_ pick: Pick) -> some View {
        Button {
            if let song = pick.song { player.play(song) }
        } label: {
            HStack(spacing: 12) {
                ArtworkView(artwork: pick.song?.attributes?.artwork, pixelSize: 120, cornerRadius: 6)
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading) {
                    Text(pick.song?.attributes?.name ?? pick.idea.title).lineLimit(1)
                    Text(pick.song == nil && progress == nil
                         ? "Not found in Apple Music"
                         : pick.song?.attributes?.artistName ?? pick.idea.artist)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(pick.song == nil)
    }

    private func checkKey() {
        sourceName = source.rawValue
        hasKey = source.isReady
    }

    private func stop() {
        task?.cancel()
        progress = nil
    }

    private func ask() {
        guard source.isReady, let music = player.music else { return }
        let chosen = source
        let request = prompt
        let wanted = count
        typing = false
        problem = nil
        picks = []
        progress = chosen == .apple ? "Choosing…" : "Asking \(chosen.title)…"
        task = Task {
            do {
                let ideas = try await DJ.ideas(for: request, count: wanted, from: chosen)
                try Task.checkCancellation()
                picks = ideas.songs.map { Pick(idea: $0) }
                for index in picks.indices {
                    try Task.checkCancellation()
                    progress = "Finding song \(index + 1) of \(picks.count)…"
                    let idea = picks[index].idea
                    let results = try await music.search("\(idea.title) \(idea.artist)")
                    try Task.checkCancellation()
                    picks[index].song = SongMatcher.best(for: idea, in: results.songs)
                }
                // Drop made-up songs from the on-device model and fill the gap.
                if chosen == .apple {
                    picks.removeAll { $0.song == nil }
                    let extra = await DJ.topUp(found, with: ideas.searches, to: wanted, music: music)
                    for song in extra.dropFirst(found.count) {
                        let idea = SongIdea(
                            title: song.attributes?.displayName ?? "",
                            artist: song.attributes?.artistName ?? ""
                        )
                        picks.append(Pick(idea: idea, song: song))
                    }
                }
                if found.isEmpty { problem = "None of those songs were found in Apple Music." }
            } catch {
                if Task.isCancelled { return }
                problem = error.localizedDescription
                DiagnosticLog.shared.add("AI: \(error.localizedDescription)")
            }
            progress = nil
        }
    }
}
