import Foundation
import Security

/// Stores sensitive identifiers (`userId`, `deviceId`) in the macOS Keychain, never in plaintext files or logs.
public final class KeychainStore {
    private let service: String
    private let inMemoryOnly: Bool
    private var memoryValues: [String: String] = [:]
    private let lock = NSLock()

    public init(service: String = PomodoroConstants.bundleIdentifier, inMemoryOnly: Bool = false) {
        self.service = service
        self.inMemoryOnly = inMemoryOnly
    }

    public func read(account: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        if inMemoryOnly { return memoryValues[account] }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    public func save(_ value: String, account: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if inMemoryOnly {
            memoryValues[account] = value
            return true
        }
        guard let data = value.data(using: .utf8) else { return false }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [kSecValueData as String: data]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return true }

        var insert = query
        insert[kSecValueData as String] = data
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(insert as CFDictionary, nil) == errSecSuccess
    }

    @discardableResult
    public func delete(account: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if inMemoryOnly {
            memoryValues.removeValue(forKey: account)
            return true
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    public func loadUserId() -> String? {
        read(account: "userId")?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @discardableResult
    public func saveUserId(_ userId: String) -> Bool {
        save(userId, account: "userId")
    }

    public func loadOrCreateDeviceId() -> String {
        if let existing = read(account: "deviceId"), !existing.isEmpty {
            return existing
        }
        let generated = UUID().uuidString.lowercased()
        _ = save(generated, account: "deviceId")
        return generated
    }
}
