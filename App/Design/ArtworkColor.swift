import SwiftUI
import UIKit
import CidrioKit

/// Works out a page colour from the artwork itself. Apple only sends a
/// ready-made background colour for catalogue items; library items come
/// without one, so those pages would otherwise stay white.
enum ArtworkColor {
    @MainActor private static var cache: [URL: String] = [:]

    /// The colour at once, from a picture already on screen (the tile that was
    /// tapped), so a page can open in its colour instead of turning into it.
    @MainActor
    static func cachedHex(for artwork: Artwork?) -> String? {
        if let given = artwork?.bgColor, given.trimmingCharacters(in: CharacterSet(charactersIn: "#")).count == 6 {
            return given
        }
        guard let artwork, let key = artwork.imageURL(size: 60) else { return nil }
        if let hit = cache[key] { return hit }
        for size in [360, 480, 540, 600, 900, 240, 120] {
            if let url = artwork.imageURL(size: size),
               let image = ArtworkLoader.shared.cached(url)?.cgImage,
               let hex = dominant(of: image) {
                cache[key] = hex
                return hex
            }
        }
        return nil
    }

    /// A `RRGGBB` string for the most prominent colour in the image.
    @MainActor
    static func hex(for artwork: Artwork?) async -> String? {
        if let hit = cachedHex(for: artwork) { return hit }
        if let given = artwork?.bgColor, given.trimmingCharacters(in: CharacterSet(charactersIn: "#")).count == 6 {
            return given
        }
        guard let url = artwork?.imageURL(size: 60) else { return nil }
        if let hit = cache[url] { return hit }
        guard let image = await ArtworkLoader.shared.image(for: url)?.cgImage,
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

/// The colours for the player's moving backdrop, taken from the artwork
/// itself the way Apple Music does: a 3 x 3 grid of the colours found in each
/// part of the picture, made richer and kept dark enough for white text.
enum ArtworkMesh {
    @MainActor private static var cache: [URL: [Color]] = [:]

    /// Nine colours, row by row from the top left, or nil if the image can't be loaded.
    @MainActor
    static func colors(for artwork: Artwork?) async -> [Color]? {
        guard let url = artwork?.imageURL(size: 120) else { return nil }
        if let hit = cache[url] { return hit }
        guard let image = await ArtworkLoader.shared.image(for: url)?.cgImage,
              let colors = sample(image) else { return nil }
        cache[url] = colors
        return colors
    }

    private static func sample(_ image: CGImage) -> [Color]? {
        let side = 24, cells = 3, block = side / cells
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let context = CGContext(
            data: &pixels, width: side, height: side, bitsPerComponent: 8,
            bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))

        var result: [Color] = []
        for row in 0 ..< cells {
            for column in 0 ..< cells {
                var r = 0.0, g = 0.0, b = 0.0
                for y in 0 ..< block {
                    for x in 0 ..< block {
                        let i = ((row * block + y) * side + column * block + x) * 4
                        r += Double(pixels[i]); g += Double(pixels[i + 1]); b += Double(pixels[i + 2])
                    }
                }
                let n = Double(block * block) * 255
                result.append(adjusted(r / n, g / n, b / n))
            }
        }
        return result
    }

    /// Richer colour, but never so light that white text is hard to read, or so dark it goes black.
    private static func adjusted(_ r: Double, _ g: Double, _ b: Double) -> Color {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        UIColor(red: r, green: g, blue: b, alpha: 1).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        saturation = min(1, saturation * 1.3)
        brightness = min(0.6, max(0.2, brightness * 0.95))
        return Color(UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1))
    }
}
