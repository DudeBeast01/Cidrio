import SwiftUI
import PlasmaKit

/// Details of the song that is playing, as a small sheet.
struct SongInfoView: View {
    let info: MediaAttributes
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        ArtworkView(artwork: info.artwork, pixelSize: 240, cornerRadius: 10)
                            .frame(width: 80, height: 80)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(info.displayName).font(.headline)
                            if let artist = info.artistName { Text(artist).foregroundStyle(.secondary) }
                        }
                    }
                }
                Section {
                    row("Album", info.albumName)
                    row("Genre", info.genreNames?.first(where: { $0 != "Music" }) ?? info.genreNames?.first)
                    row("Released", released)
                    row("Track", info.trackNumber.map(String.init))
                    row("Length", info.duration.map(Self.format))
                    row("Quality", info.qualityBadge)
                    row("Lyrics", info.hasLyrics.map { $0 ? "Available" : "None" })
                }
                if let copyright = info.copyright, !copyright.isEmpty {
                    Section { Text(copyright).font(.footnote).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Song Info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private func row(_ title: String, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            LabeledContent(title, value: value)
        }
    }

    private var released: String? {
        guard let raw = info.releaseDate, raw.count >= 10 else { return info.releaseDate }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: String(raw.prefix(10))) else { return raw }
        return date.formatted(date: .long, time: .omitted)
    }

    private static func format(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
