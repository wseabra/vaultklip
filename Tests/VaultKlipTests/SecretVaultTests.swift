import XCTest
@testable import VaultKlipCore

final class SecretVaultTests: XCTestCase {
    func testEncryptionRoundtripAndKeyPermissions() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("vaultklip-vault-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let vault = try SecretVault(storageDirectory: tempDir)
        let secret = "sk-proj-super-secret-token-1234567890"
        let encrypted = try vault.encrypt(secret)
        XCTAssertNotEqual(String(data: encrypted, encoding: .utf8), secret)

        let decrypted = try vault.decrypt(encrypted)
        XCTAssertEqual(decrypted, secret)

        let keyURL = tempDir.appendingPathComponent(".vault.key")
        let attrs = try FileManager.default.attributesOfItem(atPath: keyURL.path)
        let perms = (attrs[.posixPermissions] as? NSNumber)?.intValue
        XCTAssertEqual(perms, 0o600)

        let h1 = vault.contentHash(forSecret: secret)
        let h2 = vault.contentHash(forSecret: secret)
        XCTAssertEqual(h1, h2)
        XCTAssertNotEqual(h1, vault.contentHash(forSecret: "other"))
    }
}
