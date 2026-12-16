import SwiftUI

/// The looks Plasma can wear. Each theme sets the accent colour, can force
/// light or dark, and draws its own scenery behind the main screens.
enum AppTheme: String, CaseIterable, Identifiable {
    case plasma
    case christmas
    case beach
    case future

    var id: String { rawValue }

    var title: String {
        switch self {
        case .plasma: "Plasma"
        case .christmas: "Christmas"
        case .beach: "Beach"
        case .future: "2099"
        }
    }

    var tagline: String {
        switch self {
        case .plasma: "The standard look, following your phone's light or dark mode."
        case .christmas: "Fir trees, fairy lights and falling snow."
        case .beach: "Palm trees and sunshine above, a coral reef below."
        case .future: "Neon towers, a ringed planet and traffic in the sky."
        }
    }

    var symbol: String {
        switch self {
        case .plasma: "circle.hexagongrid.fill"
        case .christmas: "snowflake"
        case .beach: "sun.max.fill"
        case .future: "building.2.crop.circle.fill"
        }
    }

    var accent: Color {
        switch self {
        case .plasma: Color(hex: "0A84FF")
        case .christmas: Color(hex: "FF4D5E")
        case .beach: Color(hex: "00A9B5")
        case .future: Color(hex: "FF3DCB")
        }
    }

    /// Plasma keeps the accent colour from the asset catalogue.
    var tintOverride: Color? { self == .plasma ? nil : accent }

    /// A theme that only makes sense in one mode forces it.
    var scheme: ColorScheme? {
        switch self {
        case .plasma: nil
        case .christmas, .future: .dark
        case .beach: .light
        }
    }

    var hasParticles: Bool { self != .plasma }

    /// Christmas is only around for the holidays.
    var isLimitedTime: Bool { self == .christmas }

    func isAvailable(on date: Date = .now) -> Bool {
        guard self == .christmas else { return true }
        let parts = Calendar.current.dateComponents([.month, .day], from: date)
        guard let month = parts.month, let day = parts.day else { return true }
        return month == 12 || (month == 1 && day <= 6)
    }

    var availabilityNote: String? {
        isLimitedTime ? "Limited time: 1 December to 6 January." : nil
    }
}
