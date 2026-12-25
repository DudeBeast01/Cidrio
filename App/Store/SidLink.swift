import Foundation
import Observation

/// The chat with Sid, Cider's assistant, through the helper and plugin on the
/// computer (see cider-plugin/README.md).
@MainActor
@Observable
final class SidLink {
    enum Phase: Equatable {
        case needsCode, connecting, wrongCode, unreachable, noPlugin, untaught, closed, ready
    }

    private struct State: Decodable {
        var revision: Int
        var plugin: Bool
        var sid: String
        var note: String
        var blocks: [String]
    }

    static let port = 10790

    private(set) var phase = Phase.connecting
    private(set) var blocks: [String] = []
    private(set) var note = ""
    var code = UserDefaults.standard.string(forKey: "cidrio.sid.code") ?? "" {
        didSet { UserDefaults.standard.set(code, forKey: "cidrio.sid.code") }
    }

    private func makeRequest(_ host: String, _ path: String) -> URLRequest? {
        var parts = URLComponents()
        parts.scheme = "http"
        parts.host = host
        parts.port = Self.port
        guard let base = parts.url, let url = URL(string: path, relativeTo: base) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue(code, forHTTPHeaderField: "X-Cidrio-Code")
        return request
    }

    /// Keeps the conversation up to date until the task is cancelled.
    func follow(host: String) async {
        var revision = 0
        phase = code.count == 6 ? .connecting : .needsCode
        while !Task.isCancelled, code.count == 6 {
            do {
                guard let request = makeRequest(host, "/app/state?since=\(revision)") else { return }
                let (data, response) = try await URLSession.shared.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                    phase = .wrongCode
                    return
                }
                let state = try JSONDecoder().decode(State.self, from: data)
                revision = state.revision
                blocks = state.blocks
                note = state.note
                if !state.plugin { phase = .noPlugin }
                else if state.sid == "ready" { phase = .ready }
                else if state.sid == "untaught" { phase = .untaught }
                else { phase = .closed }
                // The helper holds the request open while nothing changes.
                try await Task.sleep(for: .milliseconds(state.plugin ? 200 : 2000))
            } catch {
                if Task.isCancelled { return }
                phase = .unreachable
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// Returns false if the message didn't reach the computer.
    func send(_ text: String, host: String) async -> Bool {
        guard var request = makeRequest(host, "/app/send") else { return false }
        request.httpMethod = "POST"
        request.httpBody = try? JSONEncoder().encode(["text": text])
        let response = try? await URLSession.shared.data(for: request).1
        return (response as? HTTPURLResponse)?.statusCode == 200
    }
}
