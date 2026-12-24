import Foundation
import Security

/// Keeps API keys in the iPhone's keychain, where other apps and backups of the app's files cannot read them.
enum Keychain {
    private static let service = "org.kaizosha.mind.keys"
    /// Where the keys were kept before the app was renamed. The entitlements list that app's keychain
    /// group beside this one's, so a key saved there is found, and is carried over the first time it is read.
    private static let formerService = "org.kaizosha.Freefall.keys"

    static func read(_ name: String) -> String {
        let kept = read(name, in: service)
        guard kept.isEmpty else { return kept }
        let former = read(name, in: formerService)
        if !former.isEmpty {
            save(former, for: name)
        }
        return former
    }

    /// Saves a key, or removes it when the text is empty. False when the keychain would not take it.
    @discardableResult
    static func write(_ value: String, for name: String) -> Bool {
        // Removed here, it is removed from where it used to be kept too, or it would come back.
        for place in [service, formerService] {
            SecItemDelete(item(name, in: place) as CFDictionary)
        }
        let value = value.trimmed
        guard !value.isEmpty else { return true }
        return save(value, for: name)
    }

    private static func item(_ name: String, in service: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: name,
        ]
    }

    private static func read(_ name: String, in service: String) -> String {
        var query = item(name, in: service)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else {
            return ""
        }
        return String(decoding: data, as: UTF8.self)
    }

    @discardableResult
    private static func save(_ value: String, for name: String) -> Bool {
        var added = item(name, in: service)
        SecItemDelete(added as CFDictionary)
        added[kSecValueData] = Data(value.utf8)
        added[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(added as CFDictionary, nil) == errSecSuccess
    }
}
