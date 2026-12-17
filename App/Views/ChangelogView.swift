import SwiftUI

/// One release. Newest first in `Changelog.entries`.
struct ChangelogEntry: Identifiable, Hashable {
    let version: String
    /// A short headline shown on the banner.
    var title: String = ""
    let authors: [String]
    var note: String? = nil
    var added: [String] = []
    var changed: [String] = []
    var removed: [String] = []
    var link: URL? = nil

    var id: String { version }
}

enum Changelog {
    private static let repo = "https://github.com/DudeBeast01/Project-Switchboard"

    /// Add each release at the top; the first gets the banner.
    static let entries: [ChangelogEntry] = [
        ChangelogEntry(
            version: "1.0.0",
            title: "Hello, Plasma",
            authors: ["DudeBeast01", "Claude"],
            note: "Plasma 1.0.0 is the first release: a remote for Cider that looks and feels like Apple Music, with your music on the Lock Screen and Home Screen too.",
            added: [
                "Play, pause, skip, seek, volume and the queue for Cider on your computer",
                "Nearby pairing: Plasma finds Cider on your network and asks it for access",
                "Word-by-word lyrics that follow the song, with a lift on long held notes and dots for instrumental breaks",
                "A full-screen player that opens out of the mini player",
                "Apple's own Liquid Glass tab bar with a mini player that tucks into it, and a Search button that splits off when the bar collapses",
                "Home, New, Radio, Library and Search tabs, with pinned albums and infinite scrolling",
                "Album pages that take the colour of the artwork",
                "Album art cached on your phone for faster loading",
                "A Live Activity on the Lock Screen and in the Dynamic Island, with artwork, progress, previous, play/pause and next",
                "The system's Now Playing card on the Lock Screen, with its own controls and scrubber",
                "A Home Screen widget in small and medium sizes",
                "Settings: haptics, Lock Screen options and image cache",
                "Themes: Christmas (limited time), Beach and 2099, with their own colours, scenery and moving details",
                "App icons: Christmas, Beach, 2099, Graphite and Sunset, chosen in Settings",
                "A welcome tour the first time the app opens, which you can replay from Settings",
                "This changelog",
            ],
            link: URL(string: repo + "/commits/initial-app")
        ),
    ]
}

struct ChangelogView: View {
    @State private var selected: ChangelogEntry?

    var body: some View {
        List {
            if let first = Changelog.entries.first {
                Button { selected = first } label: { banner(first) }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets())
            }

            let older = Array(Changelog.entries.dropFirst())
            if !older.isEmpty {
                Section("Older changelogs") {
                    ForEach(older) { entry in
                        Button { selected = entry } label: {
                            HStack {
                                Text("Plasma \(entry.version)")
                                Spacer()
                                Image(systemName: "chevron.forward")
                                    .foregroundStyle(.secondary)
                                    .opacity(0.6)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .navigationTitle("What's New")
        .navigationBarTitleDisplayMode(.large)
        .sheet(item: $selected) { entry in
            ChangelogDetail(entry: entry)
        }
    }

    private func banner(_ entry: ChangelogEntry) -> some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [Color.accentColor, Color.accentColor.mix(with: .indigo, by: 0.6)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            Image(systemName: "waveform")
                .font(.system(size: 150, weight: .bold))
                .foregroundStyle(.white.opacity(0.13))
                .offset(x: 170, y: -30)

            VStack(alignment: .leading, spacing: 6) {
                Text("LATEST RELEASE")
                    .font(.caption2.weight(.heavy))
                    .tracking(1.4)
                    .foregroundStyle(.white.opacity(0.75))
                Text(entry.version)
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                Text(entry.title.isEmpty ? "Plasma \(entry.version)" : entry.title)
                    .font(.title3.weight(.semibold))
                HStack(spacing: 6) {
                    if !entry.added.isEmpty { CountPill(count: entry.added.count, label: "new", colour: .white) }
                    if !entry.changed.isEmpty { CountPill(count: entry.changed.count, label: "improved", colour: .white) }
                    if !entry.removed.isEmpty { CountPill(count: entry.removed.count, label: "retired", colour: .white) }
                }
                .padding(.top, 4)
            }
            .foregroundStyle(.white)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.forward")
                .font(.headline)
                .foregroundStyle(.white.opacity(0.8))
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        .frame(height: 230)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(Rectangle())
        .padding(12)
    }
}

private struct CountPill: View {
    let count: Int
    let label: String
    let colour: Color

    var body: some View {
        Text("\(count) \(label)")
            .font(.caption.weight(.semibold))
            .foregroundStyle(colour)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(colour.opacity(0.22), in: .capsule)
    }
}

/// A release's full notes, in a sheet: what was added, changed and removed.
private struct ChangelogDetail: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let entry: ChangelogEntry

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Made by", systemImage: "person.2.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        HStack {
                            ForEach(entry.authors, id: \.self) { author in
                                Text(author)
                                    .font(.callout.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.accentColor.opacity(0.14), in: .capsule)
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                    .padding(.bottom, 8)

                    if let note = entry.note {
                        Text(note)
                            .font(.callout)
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.accentColor.opacity(0.10), in: .rect(cornerRadius: 16, style: .continuous))
                            .padding(.bottom, 8)
                    }

                    group("What's new", items: entry.added, symbol: "plus.circle.fill", colour: .green)
                    group("Improved", items: entry.changed, symbol: "arrow.up.circle.fill", colour: .orange)
                    group("Retired", items: entry.removed, symbol: "minus.circle.fill", colour: .red)

                    if let link = entry.link {
                        Button {
                            openURL(link)
                        } label: {
                            Label("See the code changes", systemImage: "arrow.up.right.square")
                                .bold()
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .padding(.top, 12)
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Plasma v\(entry.version)")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Label("Close", systemImage: "xmark") }
                }
            }
        }
    }

    /// Each kind of change sits in its own rounded card with a count.
    @ViewBuilder
    private func group(_ title: String, items: [String], symbol: String, colour: Color) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(title).font(.title3.bold())
                    Spacer()
                    Text("\(items.count)")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(colour)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(colour.opacity(0.14), in: .capsule)
                }
                ForEach(items, id: \.self) { item in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: symbol)
                            .imageScale(.small)
                            .foregroundStyle(.white, colour)
                            .padding(.top, 3)
                        Text(item).font(.callout)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18, style: .continuous))
            .padding(.vertical, 6)
        }
    }
}
