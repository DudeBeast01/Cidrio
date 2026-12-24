import SwiftUI
import CidrioKit

/// Asks the Cider on a found computer for access. Cider shows an Allow / Deny
/// dialog on that computer; this sheet waits for the answer and, if it is
/// Allow, saves the token and connects.
struct PairingSheet: View {
    @Environment(PlayerStore.self) private var player
    @Environment(DeviceStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let found: DiscoveredCider
    /// Lets the person type a token instead, when approving isn't possible.
    let enterManually: () -> Void

    private enum Phase: Equatable {
        case waiting
        case failed(String)
    }

    @State private var phase: Phase = .waiting
    @State private var attempt = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Spacer()
                Image(systemName: "desktopcomputer")
                    .font(.system(size: 56))
                    .foregroundStyle(Color.accentColor)

                switch phase {
                case .waiting:
                    Text("Allow Cidrio on your computer")
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                    Text("Cider on \(found.host) is showing a request. Choose Allow there and Cidrio will connect.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    ProgressView()
                        .padding(.top, 8)
                case .failed(let message):
                    Text("Couldn't Connect")
                        .font(.title2.bold())
                    Text(message)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button {
                        phase = .waiting
                        attempt += 1
                    } label: {
                        Text("Try Again").foregroundStyle(Accent.onFill)
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.top, 8)
                }

                Spacer()
                Button("Enter an Access Token Instead") {
                    dismiss()
                    enterManually()
                }
                .font(.subheadline)
            }
            .padding(24)
            .navigationTitle("Pair")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .interactiveDismissDisabled(phase == .waiting)
        // Closing the sheet cancels this, which stops waiting for the dialog.
        .task(id: attempt) { await pair() }
    }

    private func pair() async {
        let result = await CiderPairing.request(host: found.host, port: found.port)
        guard !Task.isCancelled else { return }
        switch result {
        case .approved(let token, _):
            let endpoint = CiderEndpoint(name: "Cider on \(found.host)", host: found.host, port: found.port)
            store.save(endpoint, token: token)
            player.connect(to: endpoint)
            dismiss()
        case .denied:
            phase = .failed("You chose Deny on the computer. If you meant to allow it, try again.")
        case .timedOut:
            phase = .failed("Nobody answered the request on the computer in time.")
        case .tryLater(let seconds):
            var message = "Cider is already showing a request, or wants Cidrio to wait before asking again."
            if let seconds { message += " Try again in about \(seconds) seconds." }
            phase = .failed(message)
        case .failed(let message):
            phase = .failed(message)
        }
    }
}
