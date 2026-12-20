import Foundation
import Security

enum SpokenVoice: String, CaseIterable {
    case charon = "Charon", orus = "Orus", puck = "Puck", kore = "Kore", aoede = "Aoede", zephyr = "Zephyr"

    var title: String {
        switch self {
        case .charon: "Sage"
        case .orus: "Stone"
        case .puck: "Joy"
        case .kore: "Atlas"
        case .aoede: "Melody"
        case .zephyr: "Sunny"
        }
    }

    var character: String {
        switch self {
        case .charon: "Smart"
        case .orus: "Calm"
        case .puck: "Happy"
        case .kore: "Strong"
        case .aoede: "Light"
        case .zephyr: "Bright"
        }
    }
}

enum Preferences {
    private static let store = UserDefaults.standard
    private static var rememberedKey: String?

    static func prepare() {
        store.register(defaults: ["voiceOutput": true])
    }

    static var speaksReplies: Bool {
        get { store.bool(forKey: "voiceOutput") }
        set { store.set(newValue, forKey: "voiceOutput") }
    }

    static var voice: SpokenVoice {
        get { store.string(forKey: "voice").flatMap(SpokenVoice.init) ?? .charon }
        set { store.set(newValue.rawValue, forKey: "voice") }
    }

    static var listensForName: Bool {
        get { store.bool(forKey: "wakeWhileDisconnected") }
        set { store.set(newValue, forKey: "wakeWhileDisconnected") }
    }

    private static let keychain: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "dev.glide.assistant",
        kSecAttrAccount as String: "gemini-api-key",
    ]

    static var apiKey: String? {
        if let rememberedKey { return rememberedKey }
        var query = keychain
        query[kSecReturnData as String] = true
        var item: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
           let data = item as? Data,
           let key = String(data: data, encoding: .utf8),
           !key.isEmpty {
            rememberedKey = key
            return key
        }
        if let legacy = store.string(forKey: "glide.gemini_api_key")?.trimmingCharacters(in: .whitespacesAndNewlines),
           !legacy.isEmpty, saveAPIKey(legacy) {
            return legacy
        }
        return nil
    }

    static func saveAPIKey(_ key: String) -> Bool {
        SecItemDelete(keychain as CFDictionary)
        var item = keychain
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { return false }
        rememberedKey = key
        return true
    }
}
