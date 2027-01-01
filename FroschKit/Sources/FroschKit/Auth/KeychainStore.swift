import Foundation
import Security

public final class KeychainStore: @unchecked Sendable {
    public static let shared = KeychainStore(service: "tv.frosch.FroschTV")

    private let service: String

    public init(service: String) {
        self.service = service
    }

    public func set(_ data: Data, for account: String) {
        delete(account)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    public func data(for account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else { return nil }
        return item as? Data
    }

    public func delete(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

public protocol SessionPersisting: Sendable {
    func load() -> TwitchSession?
    func save(_ session: TwitchSession)
    func clear()
}

public final class KeychainSessionStore: SessionPersisting, @unchecked Sendable {
    private let keychain: KeychainStore
    private let account = "froschtv.twitch.session"

    public init(keychain: KeychainStore = .shared) {
        self.keychain = keychain
    }

    public func load() -> TwitchSession? {
        guard let data = keychain.data(for: account) else { return nil }
        return try? JSONDecoder().decode(TwitchSession.self, from: data)
    }

    public func save(_ session: TwitchSession) {
        guard let data = try? JSONEncoder().encode(session) else { return }
        keychain.set(data, for: account)
    }

    public func clear() {
        keychain.delete(account)
    }
}

public final class MemorySessionStore: SessionPersisting, @unchecked Sendable {
    private let lock = NSLock()
    private var session: TwitchSession?

    public init(session: TwitchSession? = nil) {
        self.session = session
    }

    public func load() -> TwitchSession? {
        lock.lock(); defer { lock.unlock() }
        return session
    }

    public func save(_ session: TwitchSession) {
        lock.lock(); defer { lock.unlock() }
        self.session = session
    }

    public func clear() {
        lock.lock(); defer { lock.unlock() }
        session = nil
    }
}
