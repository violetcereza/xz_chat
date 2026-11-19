import Foundation
import Security

protocol AccountCredentialStorage {
    func load() throws -> PasswordAccount?
    func save(_ account: PasswordAccount) throws
    func delete() throws
}

struct AccountKeychain: AccountCredentialStorage {
    var service = "XZChat.PasswordAccount"

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "saved-account"]
    }

    func load() throws -> PasswordAccount? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        guard let data = result as? Data else {
            throw AuthenticationError.message("Unable to read the saved account. Sign in again.")
        }
        return try JSONDecoder().decode(PasswordAccount.self, from: data)
    }

    func save(_ account: PasswordAccount) throws {
        let attributes: [String: Any] = [
            kSecValueData as String: try JSONEncoder().encode(account),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            try check(SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil))
        } else { try check(status) }
    }

    func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else {
            throw AuthenticationError.message("Unable to access secure account storage. Unlock your device and try again.")
        }
    }
}
