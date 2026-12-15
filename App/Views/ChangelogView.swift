import SwiftUI

/// One release. Newest first in `Changelog.entries`.
struct ChangelogEntry: Identifiable, Hashable {
    let version: String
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
            version: "0.2.0",
            authors: ["DudeBeast01", "Claude"],
            note: "Plasma 0.2.0 puts what's playing on your Lock Screen, in the Dynamic Island and on your Home Screen.",
            added: [
                "A Live Activity on the Lock Screen and in the Dynamic Island, with artwork, a progress bar, previous, play/pause and next",
                "The system's Now Playing card on the Lock Screen, with its own controls and scrubber",
                "A Home Screen widget in small and medium sizes",
                "Settings, with haptics, Lock Screen options, an image cache and a Themes section that is coming soon",
                "A welcome tour the first time the app opens, which you can replay from Settings",
                "This changelog",
                "Album pages take the colour of the album's artwork",
                "Album art is cached on your phone for faster loading",
                "A bottom bar with Search inside it, which splits into a tab button, the mini player and Search when you scroll down",
            ],
            changed: [
                "Instrumental dots only appear during the break itself",
                "Library albums now get a page colour from their artwork",
                "Fix: Search no longer flickers when the bar collapses",
            ],
            removed: [
                "The system tab bar, replaced by Plasma's own bar",
            ],
            link: URL(string: repo + "/commits/initial-app")
        ),
        ChangelogEntry(
            version: "0.1.0",
            authors: ["DudeBeast01", "Claude"],
            note: "The first release of Plasma, a remote for Cider that feels like Apple Music.",
            added: [
                "Play, pause, skip, seek, volume and the queue",
                "Nearby pairing: Plasma finds Cider and asks it for access",
                "Word-by-word lyrics that follow the song",
                "A full-screen player that opens out of the mini player",
                "A mini player that collapses with the tab bar",
                "Home, New, Radio, Library and Search tabs, with pinned albums and infinite scrolling",
            ]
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
        .navigationTitle("Changelogs")
        .navigationBarTitleDisplayMode(.large)
        .sheet(item: $selected) { entry in
            ChangelogDetail(entry: entry)
        }
    }

    private func banner(_ entry: ChangelogEntry) -> some View {
        VStack(spacing: 0) {
            Text(entry.version)
                .textCase(.uppercase)
                .font(.system(size: 56, weight: .black).width(.expanded))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, minHeight: 110)
                .foregroundStyle(.white)
                .background(Color.accentColor.gradient)

            Divider()

            HStack(spacing: 8) {
                Text("Plasma \(entry.version)")
                Image(systemName: "chevron.forward").foregroundStyle(.secondary)
            }
            .font(.title2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
        .contentShape(Rectangle())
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
                    if let note = entry.note {
                        Text(note)
                            .font(.subheadline.bold())
                            .padding(.horizontal, 15)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemFill), in: .rect(cornerRadius: 8))
                    }

                    group("Added:", items: entry.added, symbol: "plus.circle.fill", colour: .green)
                    group("Changed:", items: entry.changed, symbol: "pencil.circle.fill", colour: .yellow)
                    group("Removed:", items: entry.removed, symbol: "minus.circle.fill", colour: .red)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Contributors for \(entry.version):")
                            .font(.title2.bold())
                        HStack {
                            ForEach(entry.authors, id: \.self) { author in
                                Text(author)
                                    .font(.callout.width(.expanded))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color(.secondarySystemFill), in: .capsule)
                            }
                        }
                    }
                    .padding(.vertical)

                    if let link = entry.link {
                        Button {
                            openURL(link)
                        } label: {
                            Label("View changes", systemImage: "arrow.up.right.square")
                                .bold()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding()
            }
            .navigationTitle("Plasma v\(entry.version)")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Label("Close", systemImage: "xmark") }
                }
            }
        }
    }

    @ViewBuilder
    private func group(_ title: String, items: [String], symbol: String, colour: Color) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.title2.bold())
                ForEach(items, id: \.self) { item in
                    HStack(alignment: .top) {
                        Image(systemName: symbol)
                            .imageScale(.small)
                            .foregroundStyle(.white, colour)
                            .padding(.top, 3)
                        Text(item).font(.callout)
                    }
                }
            }
            .padding(.vertical)
        }
    }
}
