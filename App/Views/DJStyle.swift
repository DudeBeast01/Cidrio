import SwiftUI

/// The look that says "the AI DJ did this".
enum DJStyle {
    static let gradient = LinearGradient(
        colors: [.blue, .purple, .pink],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

/// The sparkles beside a song the DJ chose.
struct DJBadge: View {
    var showsName = false

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "sparkles")
            if showsName { Text("AI DJ") }
        }
        .font(.caption.weight(.bold))
        .foregroundStyle(DJStyle.gradient)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Picked by AI DJ")
    }
}

/// The way into the DJ from Home.
struct DJCard: View {
    @State private var show = false

    var body: some View {
        Button {
            show = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "sparkles")
                    .font(.title)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI DJ").font(.title3.bold())
                    Text("Say what you're in the mood for")
                        .font(.subheadline)
                        .opacity(0.85)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(.white)
            .padding(18)
            .background(DJStyle.gradient, in: .rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
        .sheet(isPresented: $show) { AIView() }
    }
}
