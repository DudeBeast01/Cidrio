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
    @State private var showCiderConnect = false
    /// Set when the person picks "Enter an Access Token Instead", and acted on
    /// once the pairing sheet has finished closing.
    @State private var manualEntry: DiscoveredCider?

    var body: some View {
        NavigationStack {
            List {
                statusSection
                ciderConnectSection
                savedSection
                nearbySection
            }
            .navigationTitle("Devices")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            editing = AddDeviceView.Draft()
                        } label: {
                            Label("Add Manually", systemImage: "plus")
                        }
                        Button {
                            showScanner = true
                        } label: {
                            Label("Scan QR Code", systemImage: "qrcode.viewfinder")
                        }
                        Button {
                            showCiderConnect = true
                        } label: {
                            Label("Cider Connect Public API", systemImage: "dot.radiowaves.left.and.right")
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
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
            .sheet(isPresented: $showCiderConnect) {
                CiderConnectSheet(link: store.ciderConnectURL) { link in
                    store.saveCiderConnectURL(link)
                    player.connectToCiderConnect(link: link)
                }
            }
            .task { await store.scan() }
            .refreshable { await store.scan() }
        }
    }

    // MARK: - Sections

    private var ciderConnectSection: some View {
        Section("Cider Connect") {
            if let link = store.ciderConnectURL {
                Button {
                    player.connectToCiderConnect(link: link)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Connect with Cider Connect").foregroundStyle(.primary)
                            Text("Public API · read-only")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if player.isCiderPublicConnection, player.isConnected {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        } else {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Button("Change Public API Link") { showCiderConnect = true }
                Button("Forget Public API Link", role: .destructive) {
                    if player.isCiderPublicConnection { player.disconnect() }
                    store.removeCiderConnectURL()
                }
            } else {
                Button {
                    showCiderConnect = true
                } label: {
                    Label("Add Cider Public API Link", systemImage: "plus.circle")
                }
                Text("Shows the current or most recently played track. Playback controls and browsing aren't available through this link.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var statusSection: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: statusSymbol)
                    .font(.title2)
                    .foregroundStyle(statusColor)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.connectionName)
                        .font(.headline)
                    Text(statusText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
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
        Section("My Computers") {
            if store.devices.isEmpty {
                Text("No computers yet. Make sure its visible on the network, or add one with the + button.")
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
                            Text(device.address)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if player.device?.id == device.id, player.isConnected {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        }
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
                            Text(found.needsToken ? "Tap to request access" : "Ready to connect")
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
            Text("Nearby")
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
        case .polling: return player.isCiderPublicConnection ? "Connected · read-only" : "Connected"
        case .connecting: return "Connecting…"
        case .failed(let message): return message
        case .idle: return "Choose a computer below"
        }
    }
}

// MARK: - Cider Public API link

private struct CiderConnectSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var link: String
    @State private var testResult: String?
    @State private var testSucceeded = false
    @State private var isTesting = false
    var onConnect: (String) -> Void

    init(link: String?, onConnect: @escaping (String) -> Void) {
        _link = State(initialValue: link ?? "")
        self.onConnect = onConnect
    }

    private var cleanedLink: String {
        link.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isValid: Bool {
        CiderPublicAPIClient.isValidLink(cleanedLink)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Paste Cider's public API link", text: $link)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .onChange(of: link) { _, _ in testResult = nil }
                } header: {
                    Text("Public API Link")
                } footer: {
                    Text("Create or copy the link from Cider's Public API settings. Anyone with this link can read your current or most recently played track and playback position. Plasma stores it in Keychain.")
                }

                Section {
                    Button {
                        Task { await testLink() }
                    } label: {
                        HStack {
                            Text("Test Link")
                            if isTesting { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(!isValid || isTesting)
                    if let testResult {
                        Text(testResult)
                            .font(.footnote)
                            .foregroundStyle(testSucceeded ? Color.green : Color.secondary)
                    }
                }
            }
            .navigationTitle("Cider Connect")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Connect") {
                        onConnect(cleanedLink)
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
        }
    }

    private func testLink() async {
        guard let client = CiderPublicAPIClient(link: cleanedLink) else { return }
        isTesting = true
        defer { isTesting = false }
        do {
            _ = try await client.fetch()
            testSucceeded = true
            testResult = "Cider's Public API responded. Playback data refreshes every 15 seconds."
        } catch {
            testSucceeded = false
            testResult = error.localizedDescription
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
