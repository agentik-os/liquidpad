import Foundation
import Security

/// Keychain-backed storage for sensitive flags. A `defaults write` can flip a UserDefaults
/// bool in one line; the Keychain can't be touched that way. The ONLINE entitlement check
/// stays the source of truth — this is just a tamper-resistant local cache, so even if a
/// value is missing the app re-verifies and restores it.
enum SecureStore {
    private static let service = "space.liquidpad.entitlement"

    private static func base(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func setString(_ value: String?, _ account: String) {
        SecItemDelete(base(account) as CFDictionary)
        guard let value, let data = value.data(using: .utf8) else { return }
        var q = base(account)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }

    static func string(_ account: String) -> String? {
        var q = base(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func remove(_ account: String) { SecItemDelete(base(account) as CFDictionary) }
}

/// The Pro-entitlement cache + account email, kept in the Keychain (not UserDefaults).
enum ProStore {
    private static let kPro = "pro", kEmail = "email", kVerified = "lastVerified"
    private static var migrated = false

    /// One-time migration of any pre-existing UserDefaults values into the Keychain, then
    /// delete the easily-flippable UserDefaults copies so they can't be used to bypass.
    private static func migrateIfNeeded() {
        guard !migrated else { return }
        migrated = true
        let d = UserDefaults.standard
        if SecureStore.string(kPro) == nil, d.object(forKey: "liquidpad.pro") != nil {
            SecureStore.setString(d.bool(forKey: "liquidpad.pro") ? "1" : "0", kPro)
        }
        if SecureStore.string(kEmail) == nil, let e = d.string(forKey: "liquidpad.email"), !e.isEmpty {
            SecureStore.setString(e, kEmail)
        }
        d.removeObject(forKey: "liquidpad.pro")
        d.removeObject(forKey: "liquidpad.email")
    }

    static var isPro: Bool { migrateIfNeeded(); return SecureStore.string(kPro) == "1" }

    static func setPro(_ v: Bool) {
        migrateIfNeeded()
        SecureStore.setString(v ? "1" : "0", kPro)
        if v { SecureStore.setString(String(Int(Date().timeIntervalSince1970)), kVerified) }
    }

    static var email: String? {
        migrateIfNeeded()
        let e = SecureStore.string(kEmail)
        return (e?.isEmpty ?? true) ? nil : e
    }
    static func setEmail(_ e: String?) {
        migrateIfNeeded()
        if let e, !e.isEmpty { SecureStore.setString(e, kEmail) } else { SecureStore.remove(kEmail) }
    }
    static func removeEmail() { migrateIfNeeded(); SecureStore.remove(kEmail) }

    /// Days since the last positive online verification — used to bound the "sticky" policy
    /// so going offline forever can't keep Pro forever.
    static var daysSinceVerified: Double {
        guard let s = SecureStore.string(kVerified), let t = Double(s) else { return .infinity }
        return (Date().timeIntervalSince1970 - t) / 86_400
    }
}
