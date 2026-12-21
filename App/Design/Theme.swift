import SwiftUI
import UIKit
import CidrioKit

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

extension Color {
    /// Perceived brightness (0 dark ... 1 light) of an `RRGGBB` string.
    static func brightness(hex: String) -> Double {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255
        let g = Double((value >> 8) & 0xFF) / 255
        let b = Double(value & 0xFF) / 255
        return 0.299 * r + 0.587 * g + 0.114 * b
    }
}

// All Liquid Glass use goes through these helpers, so the look can be tuned
// (or the API adjusted) in one place.
extension View {
    func glassCircle(tint: Color? = nil, interactive: Bool = true) -> some View {
        glassEffect(glass(tint: tint, interactive: interactive), in: .circle)
    }

    private func glass(tint: Color?, interactive: Bool) -> Glass {
        var glass = Glass.regular
        if let tint { glass = glass.tint(tint) }
        if interactive { glass = glass.interactive() }
        return glass
    }
}

/// Album art, with a plain placeholder while it loads.
struct ArtworkView: View {
    let artwork: Artwork?
    var pixelSize: Int = 600
    var cornerRadius: CGFloat = 8

    @State private var loaded: UIImage?

    private var url: URL? { artwork?.imageURL(size: pixelSize) }

    var body: some View {
        ZStack {
            if let image = loaded ?? url.flatMap({ ArtworkLoader.shared.cached($0) }) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Color(.systemGray5)
                    Image(systemName: "music.note")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .task(id: url) {
            guard let url else { loaded = nil; return }
            loaded = await ArtworkLoader.shared.image(for: url)
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(.primary.opacity(0.08), lineWidth: 0.5)
        }
    }
}

/// The slowly drifting colour field behind Now Playing, built from the
/// artwork's own palette.
struct AmbientBackground: View {
    /// The artwork the colours come from. The palette is used until it loads,
    /// and when it can't.
    var artwork: Artwork?
    var colors: [Color]

    @State private var sampled: [Color]?

    private static let fallback = [Color(hex: "27456E"), Color(hex: "132A4A"), Color(hex: "0B1424")]

    private var mesh: [Color] {
        if let sampled { return sampled }
        let base = colors.isEmpty ? Self.fallback : colors
        return (0 ..< 9).map { base[$0 % base.count] }
    }

    private func drift(_ time: Double, _ speed: Double, _ phase: Double) -> Float {
        Float(sin(time * speed + phase) * 0.11)
    }

    /// The inner points wander so the colours slowly flow into each other.
    private func points(at time: Double) -> [SIMD2<Float>] {
        func wander(_ x: Float, _ y: Float, _ n: Double) -> SIMD2<Float> {
            SIMD2<Float>(x + drift(time, 0.31 + n * 0.05, n), y + drift(time, 0.27 + n * 0.04, n + 2))
        }
        let topX: Float = 0.5 + drift(time, 0.30, 0)
        let leftY: Float = 0.5 + drift(time, 0.40, 1)
        let rightY: Float = 0.5 + drift(time, 0.45, 4)
        let bottomX: Float = 0.5 + drift(time, 0.33, 5)
        return [
            SIMD2<Float>(0, 0), SIMD2<Float>(topX, 0), SIMD2<Float>(1, 0),
            SIMD2<Float>(0, leftY), wander(0.5, 0.5, 3), SIMD2<Float>(1, rightY),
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
        .overlay(Color.black.opacity(0.12))
        .task(id: artwork?.url) {
            let next = await ArtworkMesh.colors(for: artwork)
            withAnimation(.easeInOut(duration: 1.2)) { sampled = next }
        }
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    return String(format: "%d:%02d", total / 60, total % 60)
}
