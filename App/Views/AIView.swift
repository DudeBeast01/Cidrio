import SwiftUI
import CidrioKit

/// The AI DJ: say what you want, get a mix from Apple Music, play it in Cider.
struct AIView: View {
    @Environment(PlayerStore.self) private var player
    @Environment(\.dismiss) private var dismiss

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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    hero
                    request
                    options
                    action
                    if let problem = session.problem {
                        Label(problem, systemImage: "exclamationmark.triangle")
                            .font(.subheadline)
                            .foregroundStyle(.red)
                    }
                    if !session.songs.isEmpty { mix }
                    Text(footnote)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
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
            .sheet(isPresented: $showSettings, onDismiss: refresh) {
                NavigationStack { AISettingsView(showsDone: true) }
            }
            .onAppear(perform: refresh)
            .onChange(of: sourceName) { refresh() }
        }
    }

    private var hero: some View {
        VStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 76, height: 76)
                .background(DJStyle.gradient, in: .circle)
                .symbolEffect(.pulse, isActive: session.isWorking)
            Text("What should we play?")
                .font(.title2.bold())
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var request: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("A mood, a moment, an artist…", text: $session.prompt, axis: .vertical)
                .lineLimit(2...4)
                .focused($typing)
                .padding(14)
                .background(.fill.tertiary, in: .rect(cornerRadius: 16))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Self.moods, id: \.self) { mood in
                        Button(mood) { session.prompt = mood }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                    }
                }
            }
        }
    }

    private var options: some View {
        VStack(spacing: 0) {
            optionRow("DJ") {
                Picker("DJ", selection: $sourceName) {
                    ForEach(DJSource.choices) { Text($0.title).tag($0.rawValue) }
                }
            }
            if let provider = source.provider {
                Divider()
                optionRow("Model") {
                    ModelMenu(provider: provider, selection: $model)
                }
            }
            Divider()
            optionRow("Length") {
                Picker("Length", selection: $count) {
                    ForEach([5, 10, 15, 20, 25, 30], id: \.self) { Text("\($0) songs").tag($0) }
                }
            }
        }
        .padding(.horizontal, 14)
        .background(.fill.tertiary, in: .rect(cornerRadius: 16))
    }

    private func optionRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(title)
            Spacer()
            content()
                .pickerStyle(.menu)
                .labelsHidden()
        }
        .frame(minHeight: 48)
    }

    @ViewBuilder
    private var action: some View {
        if let progress = session.progress {
            VStack(spacing: 10) {
                ProgressView()
                Text(progress).foregroundStyle(.secondary)
                Button("Stop", role: .cancel) { session.stop() }
                    .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity)
        } else {
            Button {
                if !hasKey {
                    showSettings = true
                } else if let music = player.music {
                    typing = false
                    session.make(count: count, source: source, music: music)
                }
            } label: {
                Label(hasKey ? "Make My Mix" : "Add Your \(source.title) Key",
                      systemImage: hasKey ? "sparkles" : "key.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(hasKey && !canMake)
        }
    }

    private var mix: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Your Mix").font(.title3.bold())
                Text("\(session.title) · \(session.songs.count) songs")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if !session.isWorking {
                HStack(spacing: 12) {
                    Button {
                        player.playList(session.songs, shuffled: false, fromDJ: true)
                        player.showToast("Playing Your Mix")
                    } label: {
                        Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    Button {
                        player.queueSongs(session.songs, fromDJ: true)
                    } label: {
                        Label("Add to Queue", systemImage: "text.append").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
            LazyVStack(spacing: 12) {
                ForEach(session.songs) { song in row(song) }
            }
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
                Spacer()
                Image(systemName: "play.circle")
                    .foregroundStyle(.secondary)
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
