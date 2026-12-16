import Foundation
import Security
import PlasmaKit

/// Saved computers live in UserDefaults; their access tokens live in the
/// Keychain.
enum DeviceVault {
    private static let devicesKey = "plasma.devices"
    private static let activeKey = "plasma.activeDevice"
    private static let keychainService = "plasma.token"
    private static let ciderConnectService = "plasma.ciderConnect"
    private static let ciderConnectAccount = "public-link"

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

    // MARK: - Cider Public API link

    private static var ciderConnectQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: ciderConnectService,
            kSecAttrAccount as String: ciderConnectAccount,
        ]
    }

    static var ciderConnectURL: String? {
        get {
            var request = ciderConnectQuery
            request[kSecReturnData as String] = true
            request[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: AnyObject?
            guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
                  let data = result as? Data
            else { return nil }
            return String(data: data, encoding: .utf8)
        }
        set {
            SecItemDelete(ciderConnectQuery as CFDictionary)
            guard let newValue, !newValue.isEmpty, let data = newValue.data(using: .utf8) else { return }
            var item = ciderConnectQuery
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(item as CFDictionary, nil)
        }
    }
}
