import SwiftUI
import VisionKit
import CidrioKit

/// Your computers: tap one to connect, swipe to edit or delete, and use the
/// plus to add another by finding it on the network, scanning a QR code or
/// typing its address.
struct DevicesView: View {
    @Environment(PlayerStore.self) private var player
    @Environment(DeviceStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var editing: AddDeviceView.Draft?
    @State private var showScanner = false
    @State private var showNearby = false
    @State private var pairing: DiscoveredCider?
    /// What was picked in the Nearby sheet, acted on once that sheet has closed
    /// (two sheets can't change places in one go).
    @State private var nearbyChoice: DiscoveredCider?
    /// Set when the person picks "Enter an Access Token Instead", and acted on
    /// once the pairing sheet has finished closing.
    @State private var manualEntry: DiscoveredCider?
    /// The newly added computer the name popup is about.
    @State private var naming: CiderEndpoint?
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.devices) { device in
                    row(for: device)
                }
                if let error = player.lastError {
                    Section {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .overlay {
                if store.devices.isEmpty {
                    ContentUnavailableView {
                        Label("No Computers", systemImage: "desktopcomputer")
                    } description: {
                        Text("Tap the plus to find Cider on your network, scan a QR code or type an address.")
                    }
                    // Hidden under Find on Network, where it showed through.
                    .opacity(showNearby ? 0 : 1)
                }
            }
            .navigationTitle("My Computers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showNearby = true
                        } label: {
                            Label("Find on Network", systemImage: "wifi")
                        }
                        Button {
                            showScanner = true
                        } label: {
                            Label("Scan QR Code", systemImage: "qrcode.viewfinder")
                        }
                        Button {
                            editing = AddDeviceView.Draft()
                        } label: {
                            Label("Enter Manually", systemImage: "keyboard")
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add a Computer")
                }
            }
            .sheet(item: $editing, onDismiss: askForName) { draft in
                AddDeviceView(draft: draft)
            }
            .sheet(isPresented: $showNearby, onDismiss: {
                if let found = nearbyChoice {
                    nearbyChoice = nil
                    choose(found)
                }
                askForName()
            }) {
                NearbySheet { found in
                    nearbyChoice = found
                    showNearby = false
                }
            }
            .sheet(item: $pairing, onDismiss: {
                if let found = manualEntry {
                    manualEntry = nil
                    editing = AddDeviceView.Draft(host: found.host, port: found.port)
                }
                askForName()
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
            .alert("Name This Computer", isPresented: Binding(
                get: { naming != nil },
                set: { if !$0 { naming = nil } }
            ), presenting: naming) { device in
                TextField("Name", text: $newName)
                Button("Save") {
                    if let renamed = store.rename(device, to: newName) { player.renamed(renamed) }
                }
                Button("Skip", role: .cancel) {}
            } message: { device in
                Text("Choose a friendly name for \(device.host), like Study PC.")
            }
        }
    }

    /// Shows the name popup once whichever sheet added the computer has closed.
    /// The field starts empty, so Skip or a blank name keeps the default.
    private func askForName() {
        guard editing == nil, pairing == nil, let device = store.needsName else { return }
        store.needsName = nil
        newName = ""
        naming = device
    }

    // MARK: - Rows

    private func row(for device: CiderEndpoint) -> some View {
        let isActive = player.device?.id == device.id
        return Button {
            store.markActive(device)
            player.connect(to: device)
        } label: {
            HStack(spacing: 14) {
                OSIcon(os: device.system)
                    .frame(width: 34, height: 34)
                    .foregroundStyle(isActive ? Color.primary : Color.secondary)
                VStack(alignment: .leading, spacing: 3) {
                    Text(device.name).foregroundStyle(.primary)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(dotColor(isActive))
                            .frame(width: 9, height: 9)
                        Text(dotLabel(isActive))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if isActive && isConnecting {
                    ProgressView()
                } else {
                    Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(isActive ? Color.accentColor : Color.secondary.opacity(0.5))
                }
            }
            .contentShape(Rectangle())
        }
        .swipeActions {
            Button(role: .destructive) {
                delete(device)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Button {
                edit(device)
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.gray)
        }
        .contextMenu {
            if isActive, player.isConnected {
                Button { player.disconnect() } label: {
                    Label("Disconnect", systemImage: "eject")
                }
            }
            Button { edit(device) } label: {
                Label("Edit", systemImage: "pencil")
            }
            Button(role: .destructive) { delete(device) } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func edit(_ device: CiderEndpoint) {
        editing = AddDeviceView.Draft(device: device, token: store.token(for: device))
    }

    private func delete(_ device: CiderEndpoint) {
        if player.device?.id == device.id { player.disconnect() }
        store.remove(device)
    }

    /// A computer picked in the Nearby sheet: ask Cider for access, or connect.
    private func choose(_ found: DiscoveredCider) {
        if found.needsToken {
            // Cider shows an Allow prompt on the computer.
            pairing = found
        } else {
            let endpoint = CiderEndpoint(name: "Cider on \(found.host)", host: found.host, port: found.port)
            store.save(endpoint, token: nil)
            player.connect(to: endpoint)
        }
    }

    // MARK: - Status

    /// Green = on and reachable, orange = tried and failed, grey = off / not connected.
    private func dotColor(_ isActive: Bool) -> Color {
        guard isActive else { return .gray }
        if player.isConnected { return .green }
        return isFailed ? .orange : .gray
    }

    private func dotLabel(_ isActive: Bool) -> String {
        guard isActive else { return "Off" }
        if player.isConnected { return "On" }
        return isConnecting ? "Connecting\u{2026}" : "Off"
    }

    private var isConnecting: Bool {
        if case .connecting = player.link { return true }
        return false
    }

    private var isFailed: Bool {
        if case .failed = player.link { return true }
        return false
    }
}

/// Computers Cidrio can see on the network right now. Pick one to connect
/// (or to ask Cider for access).
private struct NearbySheet: View {
    @Environment(DeviceStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let onPick: (DiscoveredCider) -> Void

    private var found: [DiscoveredCider] { store.newlyDiscovered }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    header
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                if !found.isEmpty {
                    Section {
                        ForEach(found) { row($0) }
                    }
                }
            }
            .listSectionSpacing(.compact)
            .animation(.smooth, value: found)
            .animation(.smooth, value: store.isScanning)
            .sensoryFeedback(.success, trigger: found.count) { old, new in new > old }
            .navigationTitle("Find on Network")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Scan Again", systemImage: "arrow.clockwise") {
                        Task { await store.scan() }
                    }
                    .disabled(store.isScanning)
                }
            }
            .task { await store.scan() }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        VStack(spacing: 10) {
            Image(systemName: headerSymbol)
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(scheme == .dark ? AnyShapeStyle(Color.white) : AnyShapeStyle(.tint))
                .frame(width: 72, height: 72)
                .background(Color.accentColor.opacity(0.14), in: .circle)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.variableColor.iterative, isActive: store.isScanning)
            Text(headline)
                .font(.title3.bold())
                .contentTransition(.opacity)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            // Always takes its space, so the list below doesn't jump.
            ProgressView(value: store.scanProgress)
                .frame(width: 160)
                .opacity(store.isScanning ? 1 : 0)
                .animation(.linear, value: store.scanProgress)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal)
        .accessibilityElement(children: .combine)
    }

    private var headerSymbol: String {
        if store.isScanning { return "wifi" }
        return found.isEmpty ? "wifi.exclamationmark" : "checkmark"
    }

    private var headline: String {
        if !found.isEmpty { return found.count == 1 ? "Found 1 Computer" : "Found \(found.count) Computers" }
        return store.isScanning ? "Looking for Cider…" : "No Computers Found"
    }

    private var detail: String {
        if !found.isEmpty { return "Tap a computer to add it." }
        if store.isScanning { return "Keep Cider open on your computer." }
        return "Check that Cider is open with its API on, and that this iPhone is on the same Wi-Fi."
    }

    private func row(_ computer: DiscoveredCider) -> some View {
        Button {
            onPick(computer)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "desktopcomputer")
                    .font(.title3)
                    .foregroundStyle(Accent.onFill)
                    .frame(width: 44, height: 44)
                    .background(Color.accentColor.gradient, in: .rect(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Cider").font(.headline).foregroundStyle(.primary)
                    Text(computer.port == CiderEndpoint.defaultPort ? computer.host : computer.id)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(computer.needsToken ? "Pair" : "Connect")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(.fill.tertiary, in: .capsule)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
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
        var os: ComputerOS = .windows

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
            os = device.system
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
                    Picker("System", selection: $draft.os) {
                        ForEach(ComputerOS.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    TextField("Name (optional)", text: $draft.name)
                    TextField("Address, e.g. 192.168.1.20", text: $draft.host)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("Port", text: $draft.port)
                        .keyboardType(.numberPad)
                    Toggle("Secure connection (https)", isOn: $draft.useTLS)
                        .tint(Accent.switchTint)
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
            useTLS: draft.useTLS,
            os: draft.os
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
        // No popup when a name was already typed here.
        store.save(
            endpoint,
            token: draft.token.isEmpty ? nil : draft.token,
            askName: draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        )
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
    var body: some View {
        Button {
            AppSheets.shared.open = .devices
        } label: {
            Image(systemName: "desktopcomputer")
        }
        .accessibilityLabel("Devices")
    }
}

/// Opens the chat with Sid on the computer.
struct SidButton: View {
    var body: some View {
        Button {
            AppSheets.shared.open = .sid
        } label: {
            Image(systemName: "bubble.left.and.text.bubble.right")
        }
        .accessibilityLabel("Sid")
    }
}

extension View {
    /// Puts the Devices button in the top-left toolbar slot.
    func devicesToolbar() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                DevicesButton()
                SettingsButton()
                SidButton()
            }
        }
    }
}


/// The computer's operating system as an icon.
struct OSIcon: View {
    let os: ComputerOS

    var body: some View {
        switch os {
        case .windows: WindowsLogo()
        case .mac: Image(systemName: "apple.logo").font(.system(size: 26))
        case .linux: Image(systemName: "terminal.fill").font(.system(size: 24))
        }
    }
}

/// Four panes, like the Windows mark.
private struct WindowsLogo: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let g: CGFloat = 2
            let pw = (w - g) / 2, ph = (h - g) / 2
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 1.5).frame(width: pw, height: ph)
                RoundedRectangle(cornerRadius: 1.5).frame(width: pw, height: ph).offset(x: pw + g)
                RoundedRectangle(cornerRadius: 1.5).frame(width: pw, height: ph).offset(y: ph + g)
                RoundedRectangle(cornerRadius: 1.5).frame(width: pw, height: ph).offset(x: pw + g, y: ph + g)
            }
        }
        .padding(4)
    }
}
