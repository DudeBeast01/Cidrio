import Foundation
import Security
import CidrioKit

/// AI API keys live in the Keychain; the chosen models in UserDefaults.
enum AIVault {
    private static let service = "cidrio.ai"

    private static func query(_ provider: AIProvider) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: provider.rawValue,
        ]
    }

    static func key(for provider: AIProvider) -> String {
        var request = query(provider)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func setKey(_ key: String, for provider: AIProvider) {
        SecItemDelete(query(provider) as CFDictionary)
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var item = query(provider)
        item[kSecValueData as String] = Data(trimmed.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        SecItemAdd(item as CFDictionary, nil)
    }

    static func model(for provider: AIProvider) -> String {
        UserDefaults.standard.string(forKey: "cidrio.ai.model.\(provider.rawValue)") ?? provider.defaultModel
    }

    static func setModel(_ model: String, for provider: AIProvider) {
        UserDefaults.standard.set(model, forKey: "cidrio.ai.model.\(provider.rawValue)")
    }

    /// Models worth offering before any list has been loaded.
    static func suggestedModels(for provider: AIProvider) -> [(id: String, name: String)] {
        switch provider {
        case .claude:
            return [
                ("claude-haiku-5-5", "Haiku 5.5 · fast, lowest cost"),
                ("claude-sonnet-5-6", "Sonnet 5.6 · balanced"),
                ("claude-opus-5-6", "Opus 5.6 · most thoughtful"),
            ]
        case .openai:
            return [
                ("gpt-6-luna", "GPT-6 Luna · fast, lowest cost"),
                ("gpt-6.1-terra", "GPT-6.1 Terra · balanced"),
                ("gpt-6.2-sol", "GPT-6.2 Sol · most thoughtful"),
            ]
        case .gemini:
            return [
                ("gemini-3.8-flash", "Gemini 3.8 Flash · recommended"),
                ("gemini-3.5-flash-lite", "Gemini 3.5 Flash-Lite · fastest"),
            ]
        }
    }

    static func loadedModels(for provider: AIProvider) -> [String] {
        UserDefaults.standard.stringArray(forKey: "cidrio.ai.models.\(provider.rawValue)") ?? []
    }

    static func setLoadedModels(_ models: [String], for provider: AIProvider) {
        UserDefaults.standard.set(models, forKey: "cidrio.ai.models.\(provider.rawValue)")
    }

    static func client(for provider: AIProvider) -> AIClient? {
        let key = key(for: provider)
        guard !key.isEmpty else { return nil }
        return AIClient(provider: provider, key: key, model: model(for: provider))
    }
}
