import SwiftUI
import JackdawKit

extension Color {
    /// `RRGGBB`, with or without a leading `#`.
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

enum Theme {
    static let violet = Color(hex: "6D3BFF")
    static let magenta = Color(hex: "FF3D81")
    static let ink = Color(hex: "120A2A")

    static func glass(tint: Color? = nil, interactive: Bool = false) -> Glass {
        var glass = Glass.regular
        if let tint { glass = glass.tint(tint) }
        if interactive { glass = glass.interactive() }
        return glass
    }
}

// All Liquid Glass use goes through these three helpers, so the look can be
// tuned (or the API adjusted) in one place.
extension View {
    func glassCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        glassEffect(Theme.glass(tint: tint, interactive: interactive), in: .capsule)
    }

    func glassCircle(tint: Color? = nil, interactive: Bool = true) -> some View {
        glassEffect(Theme.glass(tint: tint, interactive: interactive), in: .circle)
    }

    func glassCard(cornerRadius: CGFloat = 24, tint: Color? = nil) -> some View {
        glassEffect(Theme.glass(tint: tint), in: .rect(cornerRadius: cornerRadius))
    }
}

/// Album art with a gradient placeholder.
struct ArtworkView: View {
    let artwork: Artwork?
    var pixelSize: Int = 600
    var cornerRadius: CGFloat = 12

    var body: some View {
        AsyncImage(url: artwork?.imageURL(size: pixelSize)) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                ZStack {
                    LinearGradient(
                        colors: [Theme.violet.opacity(0.9), Theme.magenta.opacity(0.9)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "music.note")
                        .font(.title2)
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// The slowly drifting colour field behind Now Playing, built from the
/// artwork's own palette.
struct AmbientBackground: View {
    var colors: [Color]

    private var mesh: [Color] {
        let base = colors.isEmpty ? [Theme.violet, Theme.magenta, Theme.ink] : colors
        return (0 ..< 9).map { base[$0 % base.count] }
    }

    private func drift(_ time: Double, _ speed: Double, _ phase: Double) -> Float {
        Float(sin(time * speed + phase) * 0.07)
    }

    private func points(at time: Double) -> [SIMD2<Float>] {
        let topX: Float = 0.5 + drift(time, 0.30, 0)
        let leftY: Float = 0.5 + drift(time, 0.40, 1)
        let centerX: Float = 0.5 + drift(time, 0.50, 2)
        let centerY: Float = 0.5 + drift(time, 0.35, 3)
        let rightY: Float = 0.5 + drift(time, 0.45, 4)
        let bottomX: Float = 0.5 + drift(time, 0.33, 5)
        return [
            SIMD2<Float>(0, 0), SIMD2<Float>(topX, 0), SIMD2<Float>(1, 0),
            SIMD2<Float>(0, leftY), SIMD2<Float>(centerX, centerY), SIMD2<Float>(1, rightY),
            SIMD2<Float>(0, 1), SIMD2<Float>(bottomX, 1), SIMD2<Float>(1, 1),
        ]
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
            MeshGradient(
                width: 3,
                height: 3,
                points: points(at: context.date.timeIntervalSinceReferenceDate),
                colors: mesh
            )
        }
        .overlay(Color.black.opacity(0.28))
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    return String(format: "%d:%02d", total / 60, total % 60)
}
