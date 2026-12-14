import CryptoKit
import Foundation

public enum SecretVaultError: Error {
    case invalidUTF8
    case decryptionFailed
}

public final class SecretVault: @unchecked Sendable {
    private let keyURL: URL
    private let key: SymmetricKey

    public init(storageDirectory: URL) throws {
        try FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
        self.keyURL = storageDirectory.appendingPathComponent(".vault.key")
        self.key = try Self.loadOrCreateKey(at: keyURL)
    }

    public func encrypt(_ plaintext: String) throws -> Data {
        guard let data = plaintext.data(using: .utf8) else {
            throw SecretVaultError.invalidUTF8
        }
        let sealed = try AES.GCM.seal(data, using: key)
        guard let combined = sealed.combined else {
            throw SecretVaultError.decryptionFailed
        }
        return combined
    }

    public func decrypt(_ combined: Data) throws -> String {
        let box = try AES.GCM.SealedBox(combined: combined)
        let decrypted = try AES.GCM.open(box, using: key)
        guard let str = String(data: decrypted, encoding: .utf8) else {
            throw SecretVaultError.invalidUTF8
        }
        return str
    }

    public func contentHash(forSecret plaintext: String) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for: Data(plaintext.utf8), using: key)
        return mac.map { String(format: "%02x", $0) }.joined()
    }

    public static func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func loadOrCreateKey(at url: URL) throws -> SymmetricKey {
        if FileManager.default.fileExists(atPath: url.path) {
            let existing = try Data(contentsOf: url)
            if existing.count == 32 {
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
                return SymmetricKey(data: existing)
            }
        }

        let newKey = SymmetricKey(size: .bits256)
        let raw = newKey.withUnsafeBytes { Data($0) }
        FileManager.default.createFile(
            atPath: url.path,
            contents: raw,
            attributes: [.posixPermissions: 0o600]
        )
        return newKey
    }
}
