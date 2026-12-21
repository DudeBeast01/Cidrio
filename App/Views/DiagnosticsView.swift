import SwiftUI
import UIKit
import PlasmaKit

/// Checks the link to Cider step by step, and gathers what's needed to work
/// out why something isn't working.
struct DiagnosticsView: View {
    @Environment(PlayerStore.self) private var player

    private enum Outcome {
        case waiting
        case running
        case passed(Int)
        case failed(String)
    }

    private struct Check: Identifiable {
        let id: String
        let title: String
        var outcome: Outcome = .waiting
    }

    @State private var checks: [Check] = [
        Check(id: "reach", title: "Reach Cider"),
        Check(id: "token", title: "Access token accepted"),
        Check(id: "playback", title: "Playback state"),
        Check(id: "queue", title: "Queue"),
        Check(id: "music", title: "Apple Music through Cider"),
    ]
    @State private var running = false
    @State private var log: [DiagnosticLog.Entry] = []

    var body: some View {
        List {
            Section("Connection") {
                LabeledContent("Computer", value: player.device?.name ?? "None")
                LabeledContent("Address", value: player.device?.address ?? "None")
                LabeledContent("Status", value: statusText)
                if let error = player.lastError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            Section {
                ForEach(checks) { check in
                    HStack {
                        Text(check.title)
                        Spacer()
                        outcomeView(check.outcome)
                    }
                }
                Button {
                    Task { await runChecks() }
                } label: {
                    Label(running ? "Checking…" : "Run Checks", systemImage: "play.circle")
                }
                .disabled(running || player.diagnosticClient == nil)
            } header: {
                Text("Checks")
            } footer: {
                Text(player.diagnosticClient == nil
                     ? "Connect to a computer first."
                     : "Asks Cider each question in turn and times the answer.")
            }

            Section("Playing Now") {
                LabeledContent("Song", value: player.nowPlaying?.name ?? "Nothing")
                LabeledContent("Playing", value: player.isPlaying ? "Yes" : "No")
                LabeledContent("Shuffle", value: player.shuffleOn ? "On" : "Off")
                LabeledContent("Queue length", value: "\(player.queue.count)")
            }

            Section("App") {
                LabeledContent("Version", value: appVersion)
                LabeledContent("iOS", value: UIDevice.current.systemVersion)
                LabeledContent("Phone", value: UIDevice.current.model)
                LabeledContent("Image cache", value: ArtworkLoader.shared.diskUsageText)
            }

            Section {
                if log.isEmpty {
                    Text("No problems recorded.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(log) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.text)
                                .font(.footnote)
                            Text(entry.date, style: .time)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Recent Problems")
            }

            Section {
                ShareLink(item: report) {
                    Label("Share Report", systemImage: "square.and.arrow.up")
                }
                Button("Clear Problems", role: .destructive) {
                    DiagnosticLog.shared.clear()
                    log = []
                }
            } footer: {
                Text("The report has the details above and no access token. Send it along when asking for help.")
            }
        }
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { log = DiagnosticLog.shared.entries }
    }

    // MARK: - Pieces

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    private var statusText: String {
        switch player.link {
        case .idle: return "Not connected"
        case .connecting: return "Connecting"
        case .polling: return "Connected, no live updates"
        case .live: return "Connected, live"
        case .failed(let message): return "Failed: \(message)"
        }
    }

    @ViewBuilder
    private func outcomeView(_ outcome: Outcome) -> some View {
        switch outcome {
        case .waiting:
            Image(systemName: "circle").foregroundStyle(.tertiary)
        case .running:
            ProgressView()
        case .passed(let ms):
            HStack(spacing: 6) {
                Text("\(ms) ms").font(.footnote).foregroundStyle(.secondary)
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            }
        case .failed(let reason):
            HStack(spacing: 6) {
                Text(reason).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
            }
        }
    }

    private func outcomeText(_ outcome: Outcome) -> String {
        switch outcome {
        case .waiting: return "not run"
        case .running: return "running"
        case .passed(let ms): return "ok, \(ms) ms"
        case .failed(let reason): return "FAILED, \(reason)"
        }
    }

    private var report: String {
        var lines = ["Plasma diagnostics", ""]
        lines.append("App: \(appVersion)")
        lines.append("iOS: \(UIDevice.current.systemVersion) (\(UIDevice.current.model))")
        lines.append("Computer: \(player.device?.name ?? "none") at \(player.device?.address ?? "none")")
        lines.append("Status: \(statusText)")
        lines.append("Song: \(player.nowPlaying?.name ?? "nothing"), playing: \(player.isPlaying), shuffle: \(player.shuffleOn), queue: \(player.queue.count)")
        lines.append("")
        lines.append("Checks")
        for check in checks { lines.append("- \(check.title): \(outcomeText(check.outcome))") }
        lines.append("")
        lines.append("Recent problems")
        let recent = DiagnosticLog.shared.entries.prefix(20)
        if recent.isEmpty { lines.append("- none") }
        for entry in recent { lines.append("- \(entry.text)") }
        return lines.joined(separator: "\n")
    }

    // MARK: - Running

    private func set(_ id: String, _ outcome: Outcome) {
        if let index = checks.firstIndex(where: { $0.id == id }) {
            checks[index].outcome = outcome
        }
    }

    private func timed(_ id: String, _ work: () async throws -> Void) async -> Bool {
        set(id, .running)
        let start = ContinuousClock.now
        do {
            try await work()
            let parts = start.duration(to: .now).components
            let ms = Int(parts.seconds * 1000 + parts.attoseconds / 1_000_000_000_000_000)
            set(id, .passed(ms))
            return true
        } catch {
            set(id, .failed(error.localizedDescription))
            return false
        }
    }

    private func runChecks() async {
        guard let client = player.diagnosticClient else { return }
        running = true
        for index in checks.indices { checks[index].outcome = .waiting }

        let reachable = await timed("reach") {
            let probe = await client.probe()
            if probe == .unreachable { throw CiderError.unreachable("No answer.") }
        }
        if reachable {
            let accepted = await timed("token") {
                if await client.probe() == .needsToken { throw CiderError.unauthorized }
            }
            if accepted {
                _ = await timed("playback") { _ = try await client.isPlaying() }
                _ = await timed("queue") { _ = try await client.queue() }
                _ = await timed("music") { _ = try await client.amapi("/v1/me/storefront") }
            }
        }
        log = DiagnosticLog.shared.entries
        running = false
    }
}
