import SwiftUI
import CidrioKit

/// Sid, Cider's assistant, running on the computer and shown here.
struct SidView: View {
    @Environment(DeviceStore.self) private var devices
    @Environment(\.dismiss) private var dismiss

    @State private var link = SidLink()
    @State private var draft = ""
    @State private var codeEntry = ""
    @State private var failed = false
    @State private var attempt = 0
    @FocusState private var typing: Bool

    private var host: String? { devices.activeDevice?.host }

    var body: some View {
        NavigationStack {
            List {
                if let status {
                    Section {
                        Label(status.text, systemImage: status.icon)
                            .foregroundStyle(.secondary)
                    }
                }
                if host != nil, link.phase == .needsCode || link.phase == .wrongCode {
                    codeSection
                }
                if !link.blocks.isEmpty {
                    Section("Conversation") {
                        ForEach(Array(link.blocks.enumerated()), id: \.offset) { _, block in
                            Text(block).textSelection(.enabled)
                        }
                    }
                }
            }
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .scrollDismissesKeyboard(.interactively)
            .animation(.smooth, value: link.blocks)
            .animation(.smooth, value: link.phase)
            .navigationTitle("Sid")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Change Code", systemImage: "key") {
                        link.code = ""
                        attempt += 1
                    }
                }
            }
            .safeAreaBar(edge: .bottom) { inputBar }
            .task(id: "\(host ?? "")|\(attempt)") {
                if let host { await link.follow(host: host) }
            }
        }
    }

    private var status: (text: String, icon: String)? {
        if host == nil { return ("Choose a computer in Devices first.", "desktopcomputer") }
        if failed { return ("That message didn't reach your computer.", "exclamationmark.triangle") }
        switch link.phase {
        case .needsCode: return nil
        case .connecting: return ("Connecting…", "wifi")
        case .wrongCode: return ("That code didn't work. After many tries, wait a minute.", "lock")
        case .unreachable: return ("Can't reach the Cidrio helper on your computer. Is it running?", "wifi.slash")
        case .noPlugin: return ("Open Cider and turn on the Cidrio Sid Link plugin.", "puzzlepiece.extension")
        case .untaught: return ("On your computer, open Cidrio Sid Link and choose Teach Sid.", "cursorarrow.click")
        case .closed: return ("Open Sid in Cider on your computer.", "macwindow")
        case .ready: return link.note.isEmpty ? nil : (link.note, "exclamationmark.circle")
        }
    }

    private var codeSection: some View {
        Section {
            TextField("Six-digit code", text: $codeEntry)
                .keyboardType(.numberPad)
            Button("Connect") {
                link.code = codeEntry.trimmingCharacters(in: .whitespaces)
                attempt += 1
            }
            .disabled(codeEntry.trimmingCharacters(in: .whitespaces).count != 6)
        } footer: {
            Text("The Cidrio helper on your computer shows the code.")
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField("Message Sid", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .focused($typing)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .glassEffect(.regular, in: .rect(cornerRadius: 22))
            Button("Send", systemImage: "arrow.up") { send() }
                .labelStyle(.iconOnly)
                .fontWeight(.semibold)
                .foregroundStyle(Accent.onFill)
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .disabled(link.phase != .ready || draft.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private func send() {
        guard let host else { return }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""
        failed = false
        Task {
            if await !link.send(text, host: host) {
                failed = true
                draft = text
            }
        }
    }
}
