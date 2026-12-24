import Foundation
import Observation
import CidrioKit

/// The list of saved computers plus network discovery.
@Observable
@MainActor
final class DeviceStore {
    private(set) var devices: [CiderEndpoint]
    private(set) var discovered: [DiscoveredCider] = []
    private(set) var isScanning = false
    private(set) var scanProgress = 0.0
    private(set) var scanNote: String?
    /// A computer just added, waiting for the person to give it a name.
    var needsName: CiderEndpoint?

    init() {
        devices = DeviceVault.loadDevices()
    }

    func token(for endpoint: CiderEndpoint) -> String? {
        DeviceVault.token(for: endpoint.id)
    }

    /// Adds or updates a computer and remembers it as the active one.
    func save(_ endpoint: CiderEndpoint, token: String?, askName: Bool = true) {
        let isNew = !devices.contains { $0.id == endpoint.id }
        if isNew && askName { needsName = endpoint }
        if let index = devices.firstIndex(where: { $0.id == endpoint.id }) {
            devices[index] = endpoint
        } else {
            devices.append(endpoint)
        }
        DeviceVault.saveDevices(devices)
        DeviceVault.setToken(token, for: endpoint.id)
        DeviceVault.activeID = endpoint.id
    }

    /// Changes only the name, leaving the token and active computer alone.
    func rename(_ endpoint: CiderEndpoint, to name: String) -> CiderEndpoint? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = devices.firstIndex(where: { $0.id == endpoint.id }) else { return nil }
        devices[index].name = name
        DeviceVault.saveDevices(devices)
        return devices[index]
    }

    func remove(_ endpoint: CiderEndpoint) {
        devices.removeAll { $0.id == endpoint.id }
        DeviceVault.saveDevices(devices)
        DeviceVault.setToken(nil, for: endpoint.id)
        if DeviceVault.activeID == endpoint.id { DeviceVault.activeID = nil }
    }

    func markActive(_ endpoint: CiderEndpoint) {
        DeviceVault.activeID = endpoint.id
    }

    var activeDevice: CiderEndpoint? {
        guard let id = DeviceVault.activeID else { return nil }
        return devices.first { $0.id == id }
    }

    /// Discovered computers that aren't already saved.
    var newlyDiscovered: [DiscoveredCider] {
        discovered.filter { found in
            !devices.contains { $0.host == found.host && $0.port == found.port }
        }
    }

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        scanProgress = 0
        scanNote = nil

        // Last time's results stay up while looking again, so nothing flashes,
        // and each new computer is shown the moment it answers.
        let found = await LANScanner.scan(
            onProgress: { progress in
                Task { @MainActor in self.scanProgress = progress }
            },
            onFound: { computer in
                Task { @MainActor in
                    guard self.isScanning, !self.discovered.contains(computer) else { return }
                    self.discovered.append(computer)
                }
            }
        )

        discovered = found
        isScanning = false
        if found.isEmpty {
            scanNote = "Nothing answered. Make sure Cider is open on the same Wi-Fi with its API enabled, and that Cidrio is allowed to use the local network in Settings."
        }
    }
}
