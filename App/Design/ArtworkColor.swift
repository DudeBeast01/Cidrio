import SwiftUI
import UIKit
import PlasmaKit

/// Works out a page colour from the artwork itself. Apple only sends a
/// ready-made background colour for catalogue items; library items come
/// without one, so those pages would otherwise stay white.
enum ArtworkColor {
    @MainActor private static var cache: [URL: String] = [:]

    /// A `RRGGBB` string for the most prominent colour in the image.
    @MainActor
    static func hex(for artwork: Artwork?) async -> String? {
        if let given = artwork?.bgColor, given.trimmingCharacters(in: CharacterSet(charactersIn: "#")).count == 6 {
            return given
        }
        guard let url = artwork?.imageURL(size: 60) else { return nil }
        if let hit = cache[url] { return hit }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data)?.cgImage,
              let hex = dominant(of: image) else { return nil }
        cache[url] = hex
        return hex
    }

    /// Buckets an 16x16 copy of the image and picks the busiest bucket,
    /// favouring colourful ones over greys.
    private static func dominant(of image: CGImage) -> String? {
        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let context = CGContext(
            data: &pixels, width: side, height: side, bitsPerComponent: 8,
            bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))

        struct Bucket { var weight = 0.0; var count = 0.0; var r = 0.0; var g = 0.0; var b = 0.0 }
        var buckets: [Int: Bucket] = [:]
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255, g = Double(pixels[i + 1]) / 255, b = Double(pixels[i + 2]) / 255
            let high = max(r, g, b), low = min(r, g, b)
            let saturation = high == 0 ? 0 : (high - low) / high
            let key = (Int(r * 3.99) << 4) | (Int(g * 3.99) << 2) | Int(b * 3.99)
            var bucket = buckets[key, default: Bucket()]
            bucket.weight += 0.25 + saturation
            bucket.count += 1
            bucket.r += r; bucket.g += g; bucket.b += b
            buckets[key] = bucket
        }
        guard let best = buckets.values.max(by: { $0.weight < $1.weight }), best.count > 0 else { return nil }
        func byte(_ v: Double) -> Int { min(255, max(0, Int((v / best.count * 255).rounded()))) }
        return String(format: "%02X%02X%02X", byte(best.r), byte(best.g), byte(best.b))
    }
}
