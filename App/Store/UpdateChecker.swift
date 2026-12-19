import Foundation
import Observation
import UIKit

/// A published release on GitHub.
struct AppRelease: Decodable, Equatable {
    struct Asset: Decodable, Equatable {
        let name: String
        let browserDownloadURL: URL

        private enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    let tagName: String
    let name: String?
    let body: String?
    let htmlURL: URL
    let prerelease: Bool
    let assets: [Asset]

    private enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name, body, prerelease, assets
        case htmlURL = "html_url"
    }

    /// "1.2.0" from a tag such as "v1.2.0".
    var version: String {
        tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
    }

    /// The installable file attached to the release, if there is one.
    var ipa: URL? {
        assets.first { $0.name.lowercased().hasSuffix(".ipa") }?.browserDownloadURL
    }
}

/// Looks for a newer release of Plasma on GitHub. An iPhone app can't replace
/// itself, so "updating" means fetching the new file and installing it the
/// same way the app was installed.
@Observable
@MainActor
final class UpdateChecker {
    static let shared = UpdateChecker()

    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(AppRelease)
        case failed(String)
    }

    private static let repository = "DudeBeast01/Plasma"
    private static let lastCheckKey = "settings.lastUpdateCheck"

    private(set) var state: State = .idle

    var current: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    var available: AppRelease? {
        if case .available(let release) = state { return release }
        return nil
    }

    /// Checks once every 12 hours at most, for launch.
    func checkIfDue() async {
        let last = UserDefaults.standard.object(forKey: Self.lastCheckKey) as? Date
        if let last, Date().timeIntervalSince(last) < 12 * 3600 { return }
        await check()
    }

    func check() async {
        guard state != .checking else { return }
        state = .checking
        do {
            let url = URL(string: "https://api.github.com/repos/\(Self.repository)/releases/latest")!
            var request = URLRequest(url: url, timeoutInterval: 15)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            UserDefaults.standard.set(Date(), forKey: Self.lastCheckKey)
            if status == 404 {
                state = .upToDate   // no release published yet
                return
            }
            guard status == 200 else {
                state = .failed("GitHub answered with code \(status).")
                return
            }
            let release = try JSONDecoder().decode(AppRelease.self, from: data)
            if release.prerelease || !Self.isNewer(release.version, than: current) {
                state = .upToDate
            } else {
                state = .available(release)
            }
        } catch {
            state = .failed("Couldn't reach GitHub. Check your connection and try again.")
        }
    }

    /// Compares dotted version numbers: "1.10.0" is newer than "1.9.2".
    static func isNewer(_ candidate: String, than installed: String) -> Bool {
        func parts(_ text: String) -> [Int] {
            text.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
        }
        let a = parts(candidate), b = parts(installed)
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0
            let y = index < b.count ? b[index] : 0
            if x != y { return x > y }
        }
        return false
    }

    /// Opens the new file in Safari (the Files app or a sideloading app takes it from there).
    func download(_ release: AppRelease) {
        UIApplication.shared.open(release.ipa ?? release.htmlURL)
    }

    /// Hands the file straight to AltStore or SideStore to install.
    func install(_ release: AppRelease, with scheme: String) {
        guard let ipa = release.ipa,
              var components = URLComponents(string: "\(scheme)://install") else {
            UIApplication.shared.open(release.htmlURL)
            return
        }
        components.queryItems = [URLQueryItem(name: "url", value: ipa.absoluteString)]
        if let url = components.url { UIApplication.shared.open(url) }
    }
}
