import SwiftUI

/// The tour shown the first time Cidrio opens (and from Settings).
struct OnboardingView: View {
    var onFinish: () -> Void
    @State private var page = 0

    private struct Page: Identifiable {
        let id = UUID()
        let icon: String
        let title: String
        let text: String
        let points: [(String, String)]
    }

    private let pages: [Page] = [
        Page(
            icon: "waveform.circle.fill",
            title: "Welcome to Cidrio",
            text: "A remote for Cider that looks and feels like Apple Music, right on your iPhone.",
            points: [
                ("play.circle", "Control what's playing on your computer"),
                ("music.note.list", "Browse and search Apple Music"),
                ("text.quote", "Lyrics that follow every word"),
            ]
        ),
        Page(
            icon: "desktopcomputer",
            title: "Connect in a Tap",
            text: "Cidrio finds Cider on your network. Tap it, then press Allow on your computer.",
            points: [
                ("wifi", "Nearby computers appear automatically"),
                ("lock.shield", "You approve every phone on the computer itself"),
                ("qrcode.viewfinder", "Or scan a QR code, or type an address"),
            ]
        ),
        Page(
            icon: "quote.bubble.fill",
            title: "Lyrics, Word by Word",
            text: "Lines light up as they are sung, with a gentle lift on long held notes.",
            points: [
                ("textformat", "Big, easy-to-read type"),
                ("ellipsis", "Dots mark instrumental breaks"),
                ("hand.tap", "Tap a line to jump to it"),
            ]
        ),
        Page(
            icon: "rectangle.stack.fill",
            title: "Your Music, Your Way",
            text: "Everything you expect from Apple Music, with a few extras.",
            points: [
                ("square.grid.2x2", "New and Radio tabs to discover music"),
                ("pin", "Pin albums, songs, playlists and artists to the top of Library"),
                ("bolt", "Pages are saved on your phone, so they open instantly"),
            ]
        ),
        Page(
            icon: "sparkles",
            title: "A Player Built for Glass",
            text: "A full-screen player, a mini player that tucks into the tab bar, and Liquid Glass throughout.",
            points: [
                ("arrow.up.left.and.arrow.down.right", "The player opens out of the mini player"),
                ("text.line.first.and.arrowtriangle.forward", "Long titles scroll instead of cutting off"),
                ("moon.zzz", "A sleep timer, Share Song and more in the player menu"),
            ]
        ),
    ]

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(Array(pages.enumerated()), id: \.element.id) { index, item in
                    pageView(item).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if page < pages.count - 1 {
                    withAnimation { page += 1 }
                } else {
                    onFinish()
                }
            } label: {
                Text(page < pages.count - 1 ? "Continue" : "Get Started")
                    .font(.headline)
                    .foregroundStyle(Accent.onFill)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)

            Button("Skip", action: onFinish)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .opacity(page < pages.count - 1 ? 1 : 0)
                .padding(.bottom, 16)
        }
        .background(Color(.systemBackground))
    }

    private func pageView(_ item: Page) -> some View {
        VStack(spacing: 22) {
            Spacer(minLength: 20)
            Image(systemName: item.icon)
                .font(.system(size: 76))
                .foregroundStyle(Color.accentColor)
                .symbolRenderingMode(.hierarchical)
            Text(item.title)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text(item.text)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)

            VStack(alignment: .leading, spacing: 16) {
                ForEach(item.points, id: \.1) { icon, text in
                    HStack(spacing: 14) {
                        Image(systemName: icon)
                            .font(.title3)
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 32)
                        Text(text)
                            .font(.callout)
                    }
                }
            }
            .padding(.top, 6)
            Spacer(minLength: 40)
        }
        .padding(.horizontal, 28)
    }
}
