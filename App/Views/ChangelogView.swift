import SwiftUI

struct ChangelogChange: Identifiable {
    let icon: String
    let text: String
    var id: String { text }
}

struct ChangelogEntry: Identifiable {
    let version: String
    let title: String
    let summary: String
    let date: String
    let icon: String
    let changes: [ChangelogChange]
    var id: String { version }
}

enum Changelog {
    /// Newest first. Add an entry at the top for each release; the first one
    /// gets the banner.
    static let entries: [ChangelogEntry] = [
        ChangelogEntry(
            version: "0.2.0",
            title: "Lock Screen & Widgets",
            summary: "See what's playing without opening the app.",
            date: "16 December 2026",
            icon: "lock.iphone",
            changes: [
                ChangelogChange(icon: "platter.filled.top.iphone", text: "Live Activity on the Lock Screen and in the Dynamic Island, with artwork, progress, play and skip."),
                ChangelogChange(icon: "play.rectangle", text: "Lock Screen Now Playing card with the system's own controls and scrubber."),
                ChangelogChange(icon: "square.grid.2x2", text: "Home Screen widget in small and medium sizes."),
                ChangelogChange(icon: "gearshape", text: "Settings: haptics, lock screen options, image cache, changelog and a welcome tour."),
                ChangelogChange(icon: "paintpalette", text: "Album pages take the colour of the artwork."),
                ChangelogChange(icon: "photo.stack", text: "Album art is cached on your phone for faster loading."),
                ChangelogChange(icon: "magnifyingglass.circle", text: "Search now collapses beside the mini player without flickering."),
                ChangelogChange(icon: "ellipsis", text: "Instrumental dots only appear during the break."),
            ]
        ),
        ChangelogEntry(
            version: "0.1.0",
            title: "First release",
            summary: "A remote for Cider that feels like Apple Music.",
            date: "December 2026",
            icon: "sparkles",
            changes: [
                ChangelogChange(icon: "play.circle", text: "Play, pause, skip, seek, volume and queue."),
                ChangelogChange(icon: "wifi", text: "Nearby pairing: Plasma finds Cider and asks it for access."),
                ChangelogChange(icon: "text.quote", text: "Word-by-word lyrics that follow the song."),
                ChangelogChange(icon: "rectangle.expand.vertical", text: "Full-screen player with a zoom-open transition."),
                ChangelogChange(icon: "rectangle.bottomthird.inset.filled", text: "Mini player that collapses with the tab bar."),
                ChangelogChange(icon: "books.vertical", text: "Home, New, Radio, Library and Search, with pinned albums."),
            ]
        ),
    ]
}

struct ChangelogView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                if let latest = Changelog.entries.first {
                    LatestBanner(entry: latest)
                }
                let older = Array(Changelog.entries.dropFirst())
                if !older.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Earlier")
                            .font(.title3.bold())
                            .padding(.horizontal, 4)
                        ForEach(older) { entry in
                            EarlierCard(entry: entry)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Changelog")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The newest release: a large banner with every change listed beneath it.
private struct LatestBanner: View {
    let entry: ChangelogEntry

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                LinearGradient(
                    colors: [Color.accentColor, Color.accentColor.mix(with: .purple, by: 0.55)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                Image(systemName: entry.icon)
                    .font(.system(size: 120, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.16))
                    .rotationEffect(.degrees(-12))
                    .offset(x: 150, y: -10)

                VStack(alignment: .leading, spacing: 8) {
                    Text("LATEST")
                        .font(.caption.weight(.heavy))
                        .tracking(1.2)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.22), in: .capsule)
                    Text(entry.title)
                        .font(.system(size: 30, weight: .bold))
                    Text(entry.summary)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                    Text("Version \(entry.version) \u{00B7} \(entry.date)")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.top, 2)
                }
                .foregroundStyle(.white)
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 210)
            .clipped()

            VStack(alignment: .leading, spacing: 16) {
                ForEach(entry.changes) { change in
                    ChangeRow(change: change, large: true)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground))
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

/// Older releases are smaller and fold away.
private struct EarlierCard: View {
    let entry: ChangelogEntry
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.smooth) { open.toggle() }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: entry.icon)
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 34, height: 34)
                        .background(Color.accentColor.opacity(0.12), in: .rect(cornerRadius: 9))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.title).font(.headline)
                        Text("Version \(entry.version) \u{00B7} \(entry.date)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if open {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(entry.changes) { change in
                        ChangeRow(change: change, large: false)
                    }
                }
                .padding(.top, 14)
                .transition(.opacity)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 20, style: .continuous))
    }
}

private struct ChangeRow: View {
    let change: ChangelogChange
    let large: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: change.icon)
                .font(.system(size: large ? 18 : 15, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: large ? 30 : 24)
            Text(change.text)
                .font(large ? .body : .subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
