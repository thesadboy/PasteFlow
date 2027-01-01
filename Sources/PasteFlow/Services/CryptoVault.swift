import CryptoKit
import Foundation
import Security

/// Local transparent AES-256-GCM encryption vault backed by macOS Keychain.
/// File format: `PFLOWENC1` (9-byte magic header) + AES-GCM combined representation (nonce + ciphertext + tag).
public final class CryptoVault {
    public static let shared = CryptoVault()
    public static let magicHeader = Data("PFLOWENC1".utf8)

    private static let keychainService = "com.nick.pasteflow.vault"
    private static let keychainAccount = "master-aes256-key"

    private let key: SymmetricKey

    public init(key: SymmetricKey? = nil) {
        if let key {
            self.key = key
        } else {
            self.key = Self.loadOrCreateKeychainKey()
        }
    }

    public func isEncrypted(_ data: Data) -> Bool {
        data.starts(with: Self.magicHeader)
    }

    public func encrypt(_ plaintext: Data) throws -> Data {
        let sealed = try AES.GCM.seal(plaintext, using: key)
        guard let combined = sealed.combined else {
            throw NSError(domain: "com.nick.pasteflow.vault", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to seal AES-GCM box"])
        }
        var output = Data(capacity: Self.magicHeader.count + combined.count)
        output.append(Self.magicHeader)
        output.append(combined)
        return output
    }

    /// Decrypts data if it carries the `PFLOWENC1` header; otherwise returns legacy plaintext as-is.
    public func decryptIfNeeded(_ raw: Data) throws -> (data: Data, wasPlaintext: Bool) {
        guard isEncrypted(raw) else {
            return (raw, true)
        }
        let payload = raw.dropFirst(Self.magicHeader.count)
        let box = try AES.GCM.SealedBox(combined: payload)
        let plaintext = try AES.GCM.open(box, using: key)
        return (plaintext, false)
    }

    public func writeEncrypted(_ plaintext: Data, to url: URL) throws {
        let encrypted = try encrypt(plaintext)
        try encrypted.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    public func readDecrypted(from url: URL) -> Data? {
        guard let raw = try? Data(contentsOf: url) else { return nil }
        return try? decryptIfNeeded(raw).data
    }

    /// Migrates a single file from plaintext to encrypted in-place if it isn't encrypted yet.
    public func migrateFileIfNeeded(at url: URL) {
        guard let raw = try? Data(contentsOf: url), !isEncrypted(raw) else { return }
        try? writeEncrypted(raw, to: url)
    }

    // MARK: - Keychain Master Key

    private enum KeychainReadResult {
        case found(Data)
        case notFound
        case error(OSStatus)
    }

    private static func loadOrCreateKeychainKey() -> SymmetricKey {
        switch readKeyFromKeychain() {
        case .found(let existing):
            return SymmetricKey(data: existing)
        case .notFound:
            let newKey = SymmetricKey(size: .bits256)
            let rawBytes = newKey.withUnsafeBytes { Data($0) }
            saveNewKeyToKeychain(rawBytes)
            return newKey
        case .error(let status):
            // Never overwrite an existing Keychain entry on transient/auth failures;
            // fall back to an ephemeral in-memory key for this session so existing
            // Keychain key and encrypted disk data remain intact.
            NSLog("PasteFlow CryptoVault: Keychain read failed with OSStatus %d; preserving existing Keychain key.", status)
            return SymmetricKey(size: .bits256)
        }
    }

    private static func readKeyFromKeychain() -> KeychainReadResult {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 {
            return .found(data)
        }
        if status == errSecItemNotFound {
            return .notFound
        }
        return .error(status)
    }

    private static func saveNewKeyToKeychain(_ keyData: Data) {
        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: keyData,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        if status != errSecSuccess && status != errSecDuplicateItem {
            NSLog("PasteFlow CryptoVault: Keychain save failed with OSStatus %d.", status)
        }
    }
}
