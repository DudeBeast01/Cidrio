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
    private static let repo = "https://github.com/DudeBeast01/Plasma"

    /// Add each release at the top; the first gets the banner.
    static let entries: [ChangelogEntry] = [
        ChangelogEntry(
            version: "1.0.0",
            title: "Hello, Cidrio",
            authors: ["DudeBeast01", "Claude"],
            note: "Cidrio 1.0.0 is the first public release: a remote for Cider that looks and feels like Apple Music. It is an independent app and isn't affiliated with Apple or Cider.",
            added: [
                "Play, pause, skip, seek, volume and the queue for Cider on your computer",
                "Connect by finding Cider on your network, scanning a QR code or typing an address",
                "My Computers: pick which computer to control, with its system icon and an on or off light",
                "Word-by-word lyrics that follow the song, with dots for instrumental breaks and a text size you can change",
                "A full-screen player that opens out of the mini player and takes the colours of the artwork",
                "Apple's Liquid Glass tab bar with a mini player you can swipe to skip",
                "Home, New, Radio, Library and Search, with Play and Shuffle at the top of your Songs",
                "Pin albums, songs, playlists and artists to the top of Library",
                "Pages saved on your phone so they open instantly, then refresh behind the scenes",
                "A sleep timer, Share Song and Keep Screen On, in the player and Settings",
                "Play Next and Play Later confirm with a banner, and queue whole albums and playlists on Cider 4.1 and later",
                "Recent searches under the Search field",
                "Updates: Cidrio checks GitHub for a newer release and hands it to AltStore or SideStore, from Settings",
                "Siri and Shortcuts: ask what's playing, play or queue music, ask the AI DJ, shuffle, favourite and set the volume",
                "A redesigned AI DJ, with sparkles beside the songs it picked",
                "AI DJ: free on iPhones with Apple Intelligence, or use Claude, ChatGPT or Gemini with your own key",
                "Test build: the AI DJ inside Cider too, with its marks shared between Cider and your iPhone",
                "Choose the Cider API: Auto, V1 or V2",
                "Black and white in place of blue, like Apple Music, with round Play and Shuffle buttons",
                "Easier to read in dark mode",
                "Menus stay open when you change a setting, and queue rows slide smoothly",
                "A smoother Find on Network screen that shows computers as soon as they answer",
                "Name a computer as soon as you add it",
                "Fixed songs jumping back after you reorder the queue",
                "Siri AI on iOS 27: ask for a song, artist or mood in one sentence",
                "Song Info, Go to Album and Go to Artist in the player menu",
                "The Now Playing card on the Lock Screen and a Home Screen widget in small and medium sizes",
                "Themes: Christmas (limited time), Beach and 2099",
                "App icons: Christmas, Beach, 2099, Graphite and Sunset",
                "A welcome tour the first time Cidrio opens, which you can replay from Settings",
            ],
            link: URL(string: repo + "/commits")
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
            }

            let older = Array(Changelog.entries.dropFirst())
            if !older.isEmpty {
                Section("Older changelogs") {
                    ForEach(older) { entry in
                        Button { selected = entry } label: {
                            HStack {
                                Text("Cidrio \(entry.version)")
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

    /// A plain row in the system's own style: the version, large, with the
    /// app icon, like the rows in Apple's Settings.
    private func banner(_ entry: ChangelogEntry) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Version")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(entry.version)
                    .font(.system(size: 52, weight: .black))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Image("IconPreview-Cidrio")
                .resizable()
                .scaledToFit()
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 13.5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13.5, style: .continuous)
                    .strokeBorder(.primary.opacity(0.1), lineWidth: 0.5))
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 8)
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
                                .foregroundStyle(Accent.onFill)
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
            .navigationTitle("Cidrio v\(entry.version)")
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
