import SwiftUI

/// A single line of text that shows its start and, when it is too long for
/// the space, waits a moment and then scrolls to reveal the rest, looping
/// like the titles in Apple Music's mini player. Text that fits just sits
/// there.
struct MarqueeText: View {
    let text: String
    var font: Font = .body
    /// Seconds the start of the text stays put before each scroll.
    var pause: Double = 2
    /// Points per second.
    var speed: CGFloat = 32
    /// Space between the end of the text and its repeat.
    var gap: CGFloat = 36
    /// Take only as much width as the text needs, so something can sit right after it.
    var hugs = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var containerWidth: CGFloat = 0
    @State private var textWidth: CGFloat = 0

    private var overflows: Bool {
        containerWidth > 0 && textWidth > containerWidth + 0.5
    }

    var body: some View {
        // Invisible, one line, as wide as the space it is given: it sets the
        // size, and the visible text is drawn over it.
        Text(text)
            .font(font)
            .lineLimit(1)
            .opacity(0)
            .frame(maxWidth: hugs && textWidth > 0 ? textWidth.rounded(.up) : .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { containerWidth = $0 }
            .background {
                Text(text)
                    .font(font)
                    .fixedSize()
                    .hidden()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 }
            }
            .overlay(alignment: .leading) {
                if overflows && !reduceMotion {
                    MarqueeScroller(
                        text: text, font: font, textWidth: textWidth, containerWidth: containerWidth,
                        pause: pause, speed: speed, gap: gap
                    )
                        .id(text)
                } else {
                    Text(text)
                        .font(font)
                        .lineLimit(1)
                }
            }
            .clipped()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
    }
}

/// The moving part. It starts its clock when it appears or the text changes,
/// so every new title begins at rest.
private struct MarqueeScroller: View {
    let text: String
    let font: Font
    let textWidth: CGFloat
    let containerWidth: CGFloat
    let pause: Double
    let speed: CGFloat
    let gap: CGFloat

    @State private var start = Date()

    var body: some View {
        TimelineView(.animation) { context in
            let travel = textWidth + gap
            let cycle = pause + Double(travel / speed)
            let phase = context.date.timeIntervalSince(start).truncatingRemainder(dividingBy: cycle)
            let offset = phase < pause ? 0 : -CGFloat(phase - pause) * speed
            HStack(spacing: gap) {
                label
                label
            }
            .fixedSize()
            .offset(x: offset)
            .frame(width: containerWidth, alignment: .leading)
            .mask(fade(scrolling: offset < 0))
        }
    }

    private var label: some View {
        Text(text).font(font)
    }

    /// Soft edges while the text is moving; the resting start stays crisp.
    private func fade(scrolling: Bool) -> some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [scrolling ? .clear : .black, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: 12)
            Rectangle()
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: 12)
        }
        .frame(width: containerWidth)
    }
}
