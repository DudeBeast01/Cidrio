import SwiftUI
import VisionKit
import PlasmaKit

struct DevicesView: View {
    @Environment(PlayerStore.self) private var player
    @Environment(DeviceStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var editing: AddDeviceView.Draft?
    @State private var showScanner = false
    @State private var pairing: DiscoveredCider?
    /// Set when the person picks "Enter an Access Token Instead", and acted on
    /// once the pairing sheet has finished closing.
    @State private var manualEntry: DiscoveredCider?

    var body: some View {
        NavigationStack {
            List {
                statusSection
                nearbySection
                savedSection
                addSection
            }
            .navigationTitle("Devices")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $editing) { draft in
                AddDeviceView(draft: draft)
            }
            .sheet(item: $pairing, onDismiss: {
                if let found = manualEntry {
                    manualEntry = nil
                    editing = AddDeviceView.Draft(host: found.host, port: found.port)
                }
            }) { found in
                PairingSheet(found: found) { manualEntry = found }
            }
            .sheet(isPresented: $showScanner) {
                ScannerSheet { text in
                    showScanner = false
                    guard let payload = PairingPayloadParser.parse(text) else {
                        player.lastError = "That QR code isn't a valid address."
                        return
                    }
                    editing = AddDeviceView.Draft(payload: payload)
                }
            }
            .task { await store.scan() }
            .refreshable { await store.scan() }
        }
    }

    // MARK: - Sections

    private var isConnecting: Bool {
        if case .connecting = player.link { return true }
        return false
    }

    private var statusSection: some View {
        Section {
            HStack(spacing: 14) {
                ZStack {
                    if isConnecting {
                        ProgressView()
                    } else {
                        Image(systemName: statusSymbol)
                            .font(.title2)
                            .foregroundStyle(statusColor)
                    }
                }
                .frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.device?.name ?? "Not Connected")
                        .font(.headline)
                    Text(statusText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            if player.isConnected {
                Button("Disconnect", role: .destructive) { player.disconnect() }
            } else if case .failed = player.link, let device = player.device {
                Button { player.connect(to: device) } label: {
                    Label("Try Again", systemImage: "arrow.clockwise")
                }
            }
            if let error = player.lastError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private var savedSection: some View {
        Section {
            if store.devices.isEmpty {
                Text("Nothing saved yet. Computers you connect to appear here, so next time it is one tap.")
                    .foregroundStyle(.secondary)
            }
            ForEach(store.devices) { device in
                Button {
                    store.markActive(device)
                    player.connect(to: device)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(device.name).foregroundStyle(.primary)
                            Text(player.device?.id == device.id && player.isConnected
                                 ? "Connected \u{00B7} \(device.address)"
                                 : "Tap to connect \u{00B7} \(device.address)")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if player.device?.id == device.id, player.isConnected {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        }
                    }
                }
                .contextMenu {
                    Button {
                        editing = AddDeviceView.Draft(device: device, token: store.token(for: device))
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        if player.device?.id == device.id { player.disconnect() }
                        store.remove(device)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
                .swipeActions {
                    Button(role: .destructive) {
                        if player.device?.id == device.id { player.disconnect() }
                        store.remove(device)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    Button {
                        editing = AddDeviceView.Draft(device: device, token: store.token(for: device))
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    .tint(.blue)
                }
            }
        } header: {
            Text("My Computers")
        } footer: {
            if !store.devices.isEmpty {
                Text("Swipe left, or touch and hold, to edit or delete.")
            }
        }
    }

    private var addSection: some View {
        Section {
            Button {
                showScanner = true
            } label: {
                Label("Scan QR Code", systemImage: "qrcode.viewfinder")
            }
            Button {
                editing = AddDeviceView.Draft()
            } label: {
                Label("Enter Address Manually", systemImage: "keyboard")
            }
        } header: {
            Text("Add a Computer")
        } footer: {
            Text("Use these if Cider doesn't show up above, for example on another network.")
        }
    }

    private var nearbySection: some View {
        Section {
            ForEach(store.newlyDiscovered) { found in
                Button {
                    if found.needsToken {
                        // Cider shows an Allow prompt on the computer.
                        pairing = found
                    } else {
                        let endpoint = CiderEndpoint(name: "Cider on \(found.host)", host: found.host, port: found.port)
                        store.save(endpoint, token: nil)
                        player.connect(to: endpoint)
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Cider on \(found.host)").foregroundStyle(.primary)
                            Text(found.needsToken ? "Tap to ask Cider for access" : "Tap to connect")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: found.needsToken ? "lock.open" : "plus.circle")
                    }
                }
            }
            if store.isScanning {
                HStack(spacing: 12) {
                    ProgressView(value: store.scanProgress)
                    Text("Scanning…").font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                if let note = store.scanNote {
                    Text(note).font(.footnote).foregroundStyle(.secondary)
                }
                Button {
                    Task { await store.scan() }
                } label: {
                    Label("Scan Again", systemImage: "arrow.clockwise")
                }
            }
        } header: {
            Text("On Your Network")
        } footer: {
            if !store.isScanning, store.newlyDiscovered.isEmpty {
                Text("Cider needs to be open on your computer, with its API on, and this phone on the same Wi-Fi.")
            }
        }
    }

    // MARK: - Status

    private var statusSymbol: String {
        switch player.link {
        case .live: return "antenna.radiowaves.left.and.right"
        case .polling: return "wifi"
        case .connecting: return "arrow.triangle.2.circlepath"
        case .failed: return "exclamationmark.triangle.fill"
        case .idle: return "desktopcomputer"
        }
    }

    private var statusColor: Color {
        switch player.link {
        case .live, .polling: return .green
        case .failed: return .orange
        default: return .secondary
        }
    }

    private var statusText: String {
        switch player.link {
        case .live: return "Connected, live updates on"
        case .polling: return "Connected"
        case .connecting: return "Connecting…"
        case .failed(let message): return message
        case .idle: return "Pick a computer below, or add one."
        }
    }
}

// MARK: - Add / edit

struct AddDeviceView: View {
    struct Draft: Identifiable {
        var id = UUID()
        var endpointID: UUID?
        var name = ""
        var host = ""
        var port = String(CiderEndpoint.defaultPort)
        var token = ""
        var useTLS = false

        init() {}

        init(host: String, port: Int) {
            self.host = host
            self.port = String(port)
        }

        init(device: CiderEndpoint, token: String?) {
            endpointID = device.id
            name = device.name
            host = device.host
            port = String(device.port)
            self.token = token ?? ""
            useTLS = device.useTLS
        }

        init(payload: PairingPayload) {
            host = payload.host
            port = String(payload.port ?? (payload.useTLS ? 443 : CiderEndpoint.defaultPort))
            token = payload.token ?? ""
            name = payload.name ?? ""
            useTLS = payload.useTLS
        }
    }

    @Environment(PlayerStore.self) private var player
    @Environment(DeviceStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var draft: Draft
    @State private var testResult: String?
    @State private var isTesting = false
    @State private var pasted = ""

    init(draft: Draft) {
        _draft = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Paste a link or address", text: $pasted)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: pasted) { _, text in
                            guard let payload = PairingPayloadParser.parse(text) else { return }
                            let name = draft.name
                            draft = Draft(payload: payload)
                            if draft.name.isEmpty { draft.name = name }
                        }
                } footer: {
                    Text("Anything Cider shows when you pair works here, or fill in the fields below.")
                }

                Section("Computer") {
                    TextField("Name (optional)", text: $draft.name)
                    TextField("Address, e.g. 192.168.1.20", text: $draft.host)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("Port", text: $draft.port)
                        .keyboardType(.numberPad)
                    Toggle("Secure connection (https)", isOn: $draft.useTLS)
                }

                Section {
                    SecureField("Access token", text: $draft.token)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Access Token")
                } footer: {
                    Text("Only needed if Cider asks for one. Create it in Cider under Settings → Connectivity → Manage External Application Access.")
                }

                Section {
                    Button {
                        Task { await test() }
                    } label: {
                        HStack {
                            Text("Test Connection")
                            if isTesting { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(isTesting || endpoint == nil)
                    if let testResult {
                        Text(testResult).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(draft.endpointID == nil ? "Add Computer" : "Edit Computer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(endpoint == nil)
                }
            }
        }
    }

    private var endpoint: CiderEndpoint? {
        let host = draft.host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty, let port = Int(draft.port), (1 ... 65535).contains(port) else { return nil }
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return CiderEndpoint(
            id: draft.endpointID ?? draft.id,
            name: name.isEmpty ? "Cider on \(host)" : name,
            host: host,
            port: port,
            useTLS: draft.useTLS
        )
    }

    private func test() async {
        guard let endpoint else { return }
        isTesting = true
        let token = draft.token.isEmpty ? nil : draft.token
        switch await CiderClient(endpoint: endpoint, token: token).probe() {
        case .ready: testResult = "Your PC has responded, and the app is ready for use"
        case .needsToken: testResult = "You need a valid access token"
        case .unreachable: testResult = "Nothing answered at that address. Check your network and API setting"
        }
        isTesting = false
    }

    private func save() {
        guard let endpoint else { return }
        store.save(endpoint, token: draft.token.isEmpty ? nil : draft.token)
        player.connect(to: endpoint)
        dismiss()
    }
}

// MARK: - QR scanning

struct ScannerSheet: View {
    var onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    QRScannerView(onCode: onCode)
                        .ignoresSafeArea()
                } else {
                    ContentUnavailableView(
                        "Camera Unavailable",
                        systemImage: "camera.fill",
                        description: Text("Allow camera access in Settings, or enter the address by hand.")
                    )
                }
            }
            .navigationTitle("Scan QR Code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

struct QRScannerView: UIViewControllerRepresentable {
    var onCode: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        controller.delegate = context.coordinator
        try? controller.startScanning()
        return controller
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onCode: onCode)
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private let onCode: (String) -> Void
        private var fired = false

        init(onCode: @escaping (String) -> Void) {
            self.onCode = onCode
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !fired else { return }
            for case .barcode(let barcode) in addedItems {
                if let text = barcode.payloadStringValue {
                    fired = true
                    onCode(text)
                    return
                }
            }
        }
    }
}

// MARK: - Toolbar access

/// The computer icon at the top left of the main screens. Opens the Devices
/// sheet.
struct DevicesButton: View {
    @State private var showDevices = false

    var body: some View {
        Button {
            showDevices = true
        } label: {
            Image(systemName: "desktopcomputer")
        }
        .accessibilityLabel("Devices")
        .sheet(isPresented: $showDevices) {
            DevicesView()
        }
    }
}

extension View {
    /// Puts the Devices button in the top-left toolbar slot.
    func devicesToolbar() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                DevicesButton()
                SettingsButton()
            }
        }
    }
}
