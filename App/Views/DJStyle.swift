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
        .transition(.scale.combined(with: .opacity))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Picked by AI DJ")
    }
}
