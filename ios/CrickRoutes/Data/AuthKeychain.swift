import Foundation
import Security
import CRDomain

/// Where the account identity (who's on this phone, who's signed in) is kept.
protocol IdentityVault {
    func load() throws -> AccountIdentity?
    func save(_ identity: AccountIdentity) throws
    func clear() throws
}

/// The identity in the Keychain: one generic-password item holding `AccountIdentity` as JSON.
/// Device-only (`…ThisDeviceOnly`): a local account isn't meant to follow a backup to another
/// phone. Uses the app's default access group, so it needs no entitlement.
///
/// The service is `app.crickroutes.ios.auth`; test launches use a separate one
/// (`DataLocation.keychainService`), so they never read or replace the user's item.
struct KeychainIdentityVault: IdentityVault {
    var service = DataLocation.keychainService
    var key = "identity"

    struct KeychainError: Error, CustomStringConvertible {
        let status: OSStatus
        var description: String {
            (SecCopyErrorMessageString(status, nil) as String?).map { "\($0) (\(status))" } ?? "Keychain error \(status)"
        }
    }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: key]
    }

    func load() throws -> AccountIdentity? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = out as? Data else { throw KeychainError(status: status) }
        return try JSONDecoder().decode(AccountIdentity.self, from: data)
    }

    func save(_ identity: AccountIdentity) throws {
        let data = try JSONEncoder().encode(identity)
        let attrs: [String: Any] = [kSecValueData as String: data,
                                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var status = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(attrs) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
    }
}
