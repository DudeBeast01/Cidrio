import SwiftUI

struct ChangelogEntry: Identifiable {
    let version: String
    let title: String
    let changes: [String]
    var id: String { version }
}

enum Changelog {
    /// Newest first. Add an entry here for each release.
    static let entries: [ChangelogEntry] = [
        ChangelogEntry(
            version: "0.1.0",
            title: "First release",
            changes: [
                "Remote control for Cider: play, pause, skip, seek, volume and queue.",
                "Nearby pairing: Plasma finds Cider on your network and asks it for access.",
                "Word-by-word lyrics that follow the song, like Apple Music.",
                "Apple Music-style player with a full-screen view and a zoom-open transition.",
                "Mini player that collapses with the tab bar.",
                "Home, New, Radio, Library and Search tabs, with pinned albums and infinite scrolling.",
                "Album pages coloured from the artwork.",
                "Album art is cached on your phone for faster loading.",
                "Settings, a changelog and a welcome tour.",
            ]
        ),
    ]
}

struct ChangelogView: View {
    var body: some View {
        List(Changelog.entries) { entry in
            Section {
                ForEach(entry.changes, id: \.self) { change in
                    Text(change)
                }
            } header: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Version \(entry.version)")
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .textCase(nil)
                    Text(entry.title)
                        .textCase(nil)
                }
            }
        }
        .navigationTitle("Changelog")
        .navigationBarTitleDisplayMode(.inline)
    }
}
