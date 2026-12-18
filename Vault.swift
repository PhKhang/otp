import Foundation
import Security

enum Vault {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "local.asteri",
        kSecAttrAccount as String: "accounts",
    ]

    static func load() -> [Account]? {
        var q = query
        q[kSecReturnData as String] = true
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let data = out as? Data,
              let text = String(data: data, encoding: .utf8) else { return nil }
        return text.split(separator: "\n").compactMap { Account(uri: String($0)) }
    }

    static func save(_ accounts: [Account]) -> Bool {
        let data = Data(accounts.map(\.uri).joined(separator: "\n").utf8)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrLabel as String] = "Asteri OTP codes"
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
}
