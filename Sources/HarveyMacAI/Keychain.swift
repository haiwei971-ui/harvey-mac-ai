import Foundation
import Security

enum Keychain {
    enum Problem: Error { case access, missing }

    // Disjoint from every user-supplied HTTPS credential account.
    static let apiBinding = URL(string: "harvey-internal:api-command-v1")!

    private static func query(_ base: URL) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "io.github.haiwei971-ui.harvey-mac-ai.api",
            kSecAttrAccount as String: base.absoluteString,
            kSecAttrSynchronizable as String: false
        ]
    }

    static func save(_ key: String, for base: URL) throws {
        let item = query(base)
        let attributes: [String: Any] = [
            kSecValueData as String: Data(key.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(item as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let newItem = item.merging(attributes) { _, value in value }
            status = SecItemAdd(newItem as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Problem.access }
    }

    static func read(for base: URL) throws -> String {
        var item = query(base)
        item[kSecReturnData as String] = true
        item[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(item as CFDictionary, &result)
        if status == errSecItemNotFound { throw Problem.missing }
        guard status == errSecSuccess, let data = result as? Data,
              let key = String(data: data, encoding: .utf8), !key.isEmpty else { throw Problem.access }
        return key
    }

    static func remove(for base: URL) throws {
        let status = SecItemDelete(query(base) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Problem.access }
    }
}
