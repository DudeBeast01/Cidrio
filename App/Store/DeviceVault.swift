import Foundation
import Security
import JackdawKit

/// Saved computers live in UserDefaults; their access tokens live in the
/// Keychain.
enum DeviceVault {
    private static let devicesKey = "jackdaw.devices"
    private static let activeKey = "jackdaw.activeDevice"
    private static let keychainService = "jackdaw.token"

    static func loadDevices() -> [CiderEndpoint] {
        guard let data = UserDefaults.standard.data(forKey: devicesKey) else { return [] }
        return (try? JSONDecoder().decode([CiderEndpoint].self, from: data)) ?? []
    }

    static func saveDevices(_ devices: [CiderEndpoint]) {
        guard let data = try? JSONEncoder().encode(devices) else { return }
        UserDefaults.standard.set(data, forKey: devicesKey)
    }

    static var activeID: UUID? {
        get {
            UserDefaults.standard.string(forKey: activeKey).flatMap { UUID(uuidString: $0) }
        }
        set {
            UserDefaults.standard.set(newValue?.uuidString, forKey: activeKey)
        }
    }

    // MARK: - Tokens

    private static func query(for id: UUID) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: id.uuidString,
        ]
    }

    static func token(for id: UUID) -> String? {
        var request = query(for: id)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func setToken(_ token: String?, for id: UUID) {
        SecItemDelete(query(for: id) as CFDictionary)
        guard let token, !token.isEmpty, let data = token.data(using: .utf8) else { return }
        var item = query(for: id)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(item as CFDictionary, nil)
    }
}
