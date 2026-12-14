import XCTest
@testable import VaultKlipCore

final class SQLiteClipStoreTests: XCTestCase {
    private func makeTempStore() throws -> (URL, BlobStore, SQLiteClipStore, SecretVault) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("vaultklip-store-test-\(UUID().uuidString)", isDirectory: true)
        let blobs = try BlobStore(storageDirectory: dir)
        let store = try SQLiteClipStore(storageDirectory: dir, blobStore: blobs)
        let vault = try SecretVault(storageDirectory: dir)
        return (dir, blobs, store, vault)
    }

    func testDeduplicationPreservesPinAndOCR() throws {
        let (dir, _, store, _) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let t1 = Date(timeIntervalSince1970: 1_000_000)
        let item1 = ClipItem(
            kind: .text,
            plainText: "Hello VaultKlip",
            previewText: "Hello VaultKlip",
            ocrText: "OCR note",
            contentHash: "hash-1",
            createdAt: t1,
            lastCopiedAt: t1,
            isPinned: true
        )
        _ = try store.upsert(item1, maxItems: 500, retentionDays: 30)

        let t2 = Date(timeIntervalSince1970: 1_000_500)
        let item2 = ClipItem(
            kind: .text,
            plainText: "Hello VaultKlip",
            previewText: "Hello VaultKlip",
            contentHash: "hash-1",
            createdAt: t2,
            lastCopiedAt: t2,
            isPinned: false
        )
        let merged = try store.upsert(item2, maxItems: 500, retentionDays: 30)
        XCTAssertEqual(merged.copyCount, 2)
        XCTAssertTrue(merged.isPinned)
        XCTAssertEqual(merged.ocrText, "OCR note")
        XCTAssertEqual(try store.fetchAll().count, 1)
    }

    func testRetentionPruningDeletesUnpinnedAndBlobs() throws {
        let (dir, blobs, store, _) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        for i in 0..<5 {
            let blobName = "img-\(i).png"
            try blobs.save(Data([1, 2, 3]), named: blobName)
            let date = Date().addingTimeInterval(Double(i) * 10)
            let item = ClipItem(
                kind: .image,
                previewText: "Image \(i)",
                imageBlobName: blobName,
                contentHash: "img-hash-\(i)",
                createdAt: date,
                lastCopiedAt: date,
                isPinned: i == 0 // pin the oldest one
            )
            _ = try store.upsert(item, maxItems: 2, retentionDays: 30)
        }

        let remaining = try store.fetchAll()
        // 1 pinned + 2 newest unpinned = 3 total
        XCTAssertEqual(remaining.count, 3)
        XCTAssertTrue(remaining.contains(where: { $0.isPinned }))
        // Blob for pruned unpinned item 1 should be deleted
        XCTAssertNil(blobs.load(named: "img-1.png"))
    }

    func testMaskedSecretDoesNotStorePlaintextInSQLite() throws {
        let (dir, _, store, vault) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let plaintext = "sk-proj-verySecretTokenValue9876543210"
        let encrypted = try vault.encrypt(plaintext)
        let expired = ClipItem(
            kind: .text,
            plainText: nil,
            previewText: "sk-pro••••••••3210",
            contentHash: vault.contentHash(forSecret: plaintext),
            isMasked: true,
            secretKind: .apiKey,
            encryptedPayload: encrypted,
            expiresAt: Date().addingTimeInterval(-60)
        )
        _ = try store.upsert(expired, maxItems: 500, retentionDays: 30)

        let rawSQLiteData = try Data(contentsOf: store.databaseURL)
        let rawString = String(decoding: rawSQLiteData, as: UTF8.self)
        XCTAssertFalse(rawString.contains("verySecretTokenValue"))

        let purged = try store.purgeExpiredSecrets(now: Date())
        XCTAssertEqual(purged, 1)
        XCTAssertTrue(try store.fetchAll().isEmpty)
    }
}
