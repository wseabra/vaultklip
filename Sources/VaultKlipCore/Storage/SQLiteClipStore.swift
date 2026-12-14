import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public enum SQLiteStoreError: Error, LocalizedError {
    case openFailed(String)
    case executeFailed(String)
    case prepareFailed(String)
    case stepFailed(String)

    public var errorDescription: String? {
        switch self {
        case .openFailed(let msg): return "SQLite open failed: \(msg)"
        case .executeFailed(let msg): return "SQLite execute failed: \(msg)"
        case .prepareFailed(let msg): return "SQLite prepare failed: \(msg)"
        case .stepFailed(let msg): return "SQLite step failed: \(msg)"
        }
    }
}

public final class SQLiteClipStore: @unchecked Sendable {
    public let databaseURL: URL
    public let blobStore: BlobStore
    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "com.waldomiro.vaultklip.sqlite")

    public init(storageDirectory: URL, blobStore: BlobStore) throws {
        try FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
        self.databaseURL = storageDirectory.appendingPathComponent("vaultklip.sqlite")
        self.blobStore = blobStore

        var handle: OpaquePointer?
        if sqlite3_open_v2(
            databaseURL.path,
            &handle,
            SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX,
            nil
        ) != SQLITE_OK {
            let err = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
            sqlite3_close(handle)
            throw SQLiteStoreError.openFailed(err)
        }
        self.db = handle

        try execute("PRAGMA journal_mode=WAL;")
        try execute("PRAGMA synchronous=NORMAL;")
        try createSchema()
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    private func createSchema() throws {
        let sql = """
        CREATE TABLE IF NOT EXISTS clips (
            id TEXT PRIMARY KEY,
            kind TEXT NOT NULL,
            plain_text TEXT,
            preview_text TEXT NOT NULL,
            ocr_text TEXT,
            rtf_blob TEXT,
            html_blob TEXT,
            image_blob TEXT,
            thumb_blob TEXT,
            file_paths_json TEXT NOT NULL DEFAULT '[]',
            color_hex TEXT,
            url_string TEXT,
            image_width INTEGER,
            image_height INTEGER,
            byte_size INTEGER NOT NULL DEFAULT 0,
            source_app_bundle_id TEXT,
            source_app_name TEXT,
            content_hash TEXT NOT NULL,
            created_at REAL NOT NULL,
            last_copied_at REAL NOT NULL,
            copy_count INTEGER NOT NULL DEFAULT 1,
            is_pinned INTEGER NOT NULL DEFAULT 0,
            is_masked INTEGER NOT NULL DEFAULT 0,
            secret_kind TEXT,
            encrypted_payload BLOB,
            expires_at REAL
        );
        CREATE INDEX IF NOT EXISTS idx_clips_last_copied ON clips(last_copied_at DESC);
        CREATE INDEX IF NOT EXISTS idx_clips_content_hash ON clips(content_hash);
        CREATE INDEX IF NOT EXISTS idx_clips_pinned ON clips(is_pinned);
        CREATE INDEX IF NOT EXISTS idx_clips_expires_at ON clips(expires_at);
        """
        try execute(sql)
    }

    public func upsert(_ item: ClipItem, maxItems: Int, retentionDays: Int) throws -> ClipItem {
        try queue.sync {
            if let existing = try fetchByContentHashUnsafe(item.contentHash) {
                // Deduplicate: bump timestamp, increment copyCount, preserve pin & OCR
                let updatedCopyCount = existing.copyCount + 1
                let newExpiresAt = existing.isPinned ? nil : item.expiresAt

                let sql = """
                UPDATE clips
                SET last_copied_at = ?,
                    copy_count = ?,
                    source_app_bundle_id = ?,
                    source_app_name = ?,
                    expires_at = ?
                WHERE id = ?;
                """
                let stmt = try prepare(sql)
                defer { sqlite3_finalize(stmt) }
                sqlite3_bind_double(stmt, 1, item.lastCopiedAt.timeIntervalSince1970)
                sqlite3_bind_int(stmt, 2, Int32(updatedCopyCount))
                bindOptionalText(stmt, 3, item.sourceAppBundleID ?? existing.sourceAppBundleID)
                bindOptionalText(stmt, 4, item.sourceAppName ?? existing.sourceAppName)
                bindOptionalDouble(stmt, 5, newExpiresAt?.timeIntervalSince1970)
                bindText(stmt, 6, existing.id.uuidString)

                guard sqlite3_step(stmt) == SQLITE_DONE else {
                    throw SQLiteStoreError.stepFailed(lastErrorMessage())
                }

                // Remove any newly created duplicate blobs from the incoming item
                if item.rtfBlobName != existing.rtfBlobName { blobStore.delete(named: item.rtfBlobName) }
                if item.htmlBlobName != existing.htmlBlobName { blobStore.delete(named: item.htmlBlobName) }
                if item.imageBlobName != existing.imageBlobName { blobStore.delete(named: item.imageBlobName) }
                if item.thumbnailBlobName != existing.thumbnailBlobName { blobStore.delete(named: item.thumbnailBlobName) }

                var merged = existing
                merged.lastCopiedAt = item.lastCopiedAt
                merged.copyCount = updatedCopyCount
                merged.sourceAppBundleID = item.sourceAppBundleID ?? existing.sourceAppBundleID
                merged.sourceAppName = item.sourceAppName ?? existing.sourceAppName
                merged.expiresAt = newExpiresAt
                try pruneUnsafe(maxItems: maxItems, retentionDays: retentionDays)
                return merged
            } else {
                try insertUnsafe(item)
                try pruneUnsafe(maxItems: maxItems, retentionDays: retentionDays)
                return item
            }
        }
    }

    public func fetchAll() throws -> [ClipItem] {
        try queue.sync {
            let sql = "SELECT * FROM clips ORDER BY last_copied_at DESC;"
            let stmt = try prepare(sql)
            defer { sqlite3_finalize(stmt) }
            var items: [ClipItem] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                if let item = decodeRow(stmt) {
                    items.append(item)
                }
            }
            return items
        }
    }

    public func togglePin(id: UUID) throws -> Bool {
        try queue.sync {
            let selectStmt = try prepare("SELECT is_pinned FROM clips WHERE id = ?;")
            defer { sqlite3_finalize(selectStmt) }
            bindText(selectStmt, 1, id.uuidString)
            guard sqlite3_step(selectStmt) == SQLITE_ROW else {
                return false
            }
            let newPinned = sqlite3_column_int(selectStmt, 0) == 0

            let updateStmt = try prepare("UPDATE clips SET is_pinned = ? WHERE id = ?;")
            defer { sqlite3_finalize(updateStmt) }
            sqlite3_bind_int(updateStmt, 1, newPinned ? 1 : 0)
            bindText(updateStmt, 2, id.uuidString)
            guard sqlite3_step(updateStmt) == SQLITE_DONE else {
                throw SQLiteStoreError.stepFailed(lastErrorMessage())
            }
            return newPinned
        }
    }

    public func updateOCRText(id: UUID, ocrText: String) throws {
        try queue.sync {
            let stmt = try prepare("UPDATE clips SET ocr_text = ? WHERE id = ?;")
            defer { sqlite3_finalize(stmt) }
            bindOptionalText(stmt, 1, ocrText)
            bindText(stmt, 2, id.uuidString)
            guard sqlite3_step(stmt) == SQLITE_DONE else {
                throw SQLiteStoreError.stepFailed(lastErrorMessage())
            }
        }
    }

    public func delete(id: UUID) throws {
        try queue.sync {
            if let existing = try fetchByIDUnsafe(id) {
                blobStore.deleteBlobs(for: existing)
            }
            let stmt = try prepare("DELETE FROM clips WHERE id = ?;")
            defer { sqlite3_finalize(stmt) }
            bindText(stmt, 1, id.uuidString)
            guard sqlite3_step(stmt) == SQLITE_DONE else {
                throw SQLiteStoreError.stepFailed(lastErrorMessage())
            }
        }
    }

    public func clearUnpinned() throws {
        try queue.sync {
            let stmt = try prepare("SELECT * FROM clips WHERE is_pinned = 0;")
            defer { sqlite3_finalize(stmt) }
            while sqlite3_step(stmt) == SQLITE_ROW {
                if let item = decodeRow(stmt) {
                    blobStore.deleteBlobs(for: item)
                }
            }
            try execute("DELETE FROM clips WHERE is_pinned = 0;")
        }
    }

    public func clearAll() throws {
        try queue.sync {
            try execute("DELETE FROM clips;")
            blobStore.deleteAll()
        }
    }

    @discardableResult
    public func purgeExpiredSecrets(now: Date = Date()) throws -> Int {
        try queue.sync {
            let stmt = try prepare("SELECT * FROM clips WHERE is_pinned = 0 AND expires_at IS NOT NULL AND expires_at <= ?;")
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_double(stmt, 1, now.timeIntervalSince1970)
            var expired: [ClipItem] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                if let item = decodeRow(stmt) {
                    expired.append(item)
                }
            }
            guard !expired.isEmpty else { return 0 }
            for item in expired {
                blobStore.deleteBlobs(for: item)
            }
            let delStmt = try prepare("DELETE FROM clips WHERE is_pinned = 0 AND expires_at IS NOT NULL AND expires_at <= ?;")
            defer { sqlite3_finalize(delStmt) }
            sqlite3_bind_double(delStmt, 1, now.timeIntervalSince1970)
            guard sqlite3_step(delStmt) == SQLITE_DONE else {
                throw SQLiteStoreError.stepFailed(lastErrorMessage())
            }
            return expired.count
        }
    }

    public func prune(maxItems: Int, retentionDays: Int, now: Date = Date()) throws {
        try queue.sync {
            try pruneUnsafe(maxItems: maxItems, retentionDays: retentionDays, now: now)
        }
    }

    public func databaseFileSizeBytes() -> Int64 {
        let attrs = try? FileManager.default.attributesOfItem(atPath: databaseURL.path)
        return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
    }

    // MARK: - Internal Helpers

    private func insertUnsafe(_ item: ClipItem) throws {
        let sql = """
        INSERT INTO clips (
            id, kind, plain_text, preview_text, ocr_text,
            rtf_blob, html_blob, image_blob, thumb_blob,
            file_paths_json, color_hex, url_string,
            image_width, image_height, byte_size,
            source_app_bundle_id, source_app_name, content_hash,
            created_at, last_copied_at, copy_count,
            is_pinned, is_masked, secret_kind, encrypted_payload, expires_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }

        bindText(stmt, 1, item.id.uuidString)
        bindText(stmt, 2, item.kind.rawValue)
        bindOptionalText(stmt, 3, item.isMasked ? nil : item.plainText)
        bindText(stmt, 4, item.previewText)
        bindOptionalText(stmt, 5, item.ocrText)
        bindOptionalText(stmt, 6, item.rtfBlobName)
        bindOptionalText(stmt, 7, item.htmlBlobName)
        bindOptionalText(stmt, 8, item.imageBlobName)
        bindOptionalText(stmt, 9, item.thumbnailBlobName)

        let pathsData = (try? JSONEncoder().encode(item.filePaths)) ?? Data("[]".utf8)
        let pathsJSON = String(data: pathsData, encoding: .utf8) ?? "[]"
        bindText(stmt, 10, pathsJSON)

        bindOptionalText(stmt, 11, item.colorHex)
        bindOptionalText(stmt, 12, item.urlString)
        bindOptionalInt(stmt, 13, item.imageWidth)
        bindOptionalInt(stmt, 14, item.imageHeight)
        sqlite3_bind_int64(stmt, 15, Int64(item.byteSize))
        bindOptionalText(stmt, 16, item.sourceAppBundleID)
        bindOptionalText(stmt, 17, item.sourceAppName)
        bindText(stmt, 18, item.contentHash)
        sqlite3_bind_double(stmt, 19, item.createdAt.timeIntervalSince1970)
        sqlite3_bind_double(stmt, 20, item.lastCopiedAt.timeIntervalSince1970)
        sqlite3_bind_int(stmt, 21, Int32(item.copyCount))
        sqlite3_bind_int(stmt, 22, item.isPinned ? 1 : 0)
        sqlite3_bind_int(stmt, 23, item.isMasked ? 1 : 0)
        bindOptionalText(stmt, 24, item.secretKind?.rawValue)
        bindOptionalBlob(stmt, 25, item.encryptedPayload)
        bindOptionalDouble(stmt, 26, item.expiresAt?.timeIntervalSince1970)

        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw SQLiteStoreError.stepFailed(lastErrorMessage())
        }
    }

    private func pruneUnsafe(maxItems: Int, retentionDays: Int, now: Date = Date()) throws {
        if retentionDays > 0 {
            let cutoff = now.addingTimeInterval(-Double(retentionDays) * 86_400).timeIntervalSince1970
            let selectStmt = try prepare("SELECT * FROM clips WHERE is_pinned = 0 AND last_copied_at < ?;")
            defer { sqlite3_finalize(selectStmt) }
            sqlite3_bind_double(selectStmt, 1, cutoff)
            while sqlite3_step(selectStmt) == SQLITE_ROW {
                if let item = decodeRow(selectStmt) {
                    blobStore.deleteBlobs(for: item)
                }
            }
            let delStmt = try prepare("DELETE FROM clips WHERE is_pinned = 0 AND last_copied_at < ?;")
            defer { sqlite3_finalize(delStmt) }
            sqlite3_bind_double(delStmt, 1, cutoff)
            guard sqlite3_step(delStmt) == SQLITE_DONE else {
                throw SQLiteStoreError.stepFailed(lastErrorMessage())
            }
        }

        if maxItems > 0 {
            let overflowStmt = try prepare("""
                SELECT * FROM clips
                WHERE is_pinned = 0
                ORDER BY last_copied_at DESC
                LIMIT -1 OFFSET ?;
                """)
            defer { sqlite3_finalize(overflowStmt) }
            sqlite3_bind_int(overflowStmt, 1, Int32(maxItems))
            var idsToDelete: [UUID] = []
            while sqlite3_step(overflowStmt) == SQLITE_ROW {
                if let item = decodeRow(overflowStmt) {
                    blobStore.deleteBlobs(for: item)
                    idsToDelete.append(item.id)
                }
            }
            for id in idsToDelete {
                let delStmt = try prepare("DELETE FROM clips WHERE id = ?;")
                defer { sqlite3_finalize(delStmt) }
                bindText(delStmt, 1, id.uuidString)
                guard sqlite3_step(delStmt) == SQLITE_DONE else {
                    throw SQLiteStoreError.stepFailed(lastErrorMessage())
                }
            }
        }
    }

    private func fetchByContentHashUnsafe(_ hash: String) throws -> ClipItem? {
        let stmt = try prepare("SELECT * FROM clips WHERE content_hash = ? LIMIT 1;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, hash)
        if sqlite3_step(stmt) == SQLITE_ROW {
            return decodeRow(stmt)
        }
        return nil
    }

    private func fetchByIDUnsafe(_ id: UUID) throws -> ClipItem? {
        let stmt = try prepare("SELECT * FROM clips WHERE id = ? LIMIT 1;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, id.uuidString)
        if sqlite3_step(stmt) == SQLITE_ROW {
            return decodeRow(stmt)
        }
        return nil
    }

    private func decodeRow(_ stmt: OpaquePointer?) -> ClipItem? {
        guard
            let idStr = colText(stmt, 0), let id = UUID(uuidString: idStr),
            let kindStr = colText(stmt, 1), let kind = ClipKind(rawValue: kindStr),
            let previewText = colText(stmt, 3),
            let contentHash = colText(stmt, 17)
        else { return nil }

        let plainText = colText(stmt, 2)
        let ocrText = colText(stmt, 4)
        let rtfBlob = colText(stmt, 5)
        let htmlBlob = colText(stmt, 6)
        let imageBlob = colText(stmt, 7)
        let thumbBlob = colText(stmt, 8)
        let filePathsJSON = colText(stmt, 9) ?? "[]"
        let filePaths = (try? JSONDecoder().decode([String].self, from: Data(filePathsJSON.utf8))) ?? []
        let colorHex = colText(stmt, 10)
        let urlString = colText(stmt, 11)
        let imageWidth = colOptionalInt(stmt, 12)
        let imageHeight = colOptionalInt(stmt, 13)
        let byteSize = Int(sqlite3_column_int64(stmt, 14))
        let sourceBundle = colText(stmt, 15)
        let sourceName = colText(stmt, 16)
        let createdAt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 18))
        let lastCopiedAt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 19))
        let copyCount = Int(sqlite3_column_int(stmt, 20))
        let isPinned = sqlite3_column_int(stmt, 21) != 0
        let isMasked = sqlite3_column_int(stmt, 22) != 0
        let secretKind = colText(stmt, 23).flatMap(SecretKind.init(rawValue:))
        let encryptedPayload = colOptionalBlob(stmt, 24)
        let expiresAt = colOptionalDouble(stmt, 25).map { Date(timeIntervalSince1970: $0) }

        return ClipItem(
            id: id,
            kind: kind,
            plainText: plainText,
            previewText: previewText,
            ocrText: ocrText,
            rtfBlobName: rtfBlob,
            htmlBlobName: htmlBlob,
            imageBlobName: imageBlob,
            thumbnailBlobName: thumbBlob,
            filePaths: filePaths,
            colorHex: colorHex,
            urlString: urlString,
            imageWidth: imageWidth,
            imageHeight: imageHeight,
            byteSize: byteSize,
            sourceAppBundleID: sourceBundle,
            sourceAppName: sourceName,
            contentHash: contentHash,
            createdAt: createdAt,
            lastCopiedAt: lastCopiedAt,
            copyCount: copyCount,
            isPinned: isPinned,
            isMasked: isMasked,
            secretKind: secretKind,
            encryptedPayload: encryptedPayload,
            expiresAt: expiresAt
        )
    }

    private func execute(_ sql: String) throws {
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            let msg = errMsg.map { String(cString: $0) } ?? lastErrorMessage()
            sqlite3_free(errMsg)
            throw SQLiteStoreError.executeFailed(msg)
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer? {
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) != SQLITE_OK {
            throw SQLiteStoreError.prepareFailed(lastErrorMessage())
        }
        return stmt
    }

    private func lastErrorMessage() -> String {
        db.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown SQLite error"
    }

    private func bindText(_ stmt: OpaquePointer?, _ index: Int32, _ value: String) {
        _ = value.withCString { cStr in
            sqlite3_bind_text(stmt, index, cStr, -1, SQLITE_TRANSIENT)
        }
    }

    private func bindOptionalText(_ stmt: OpaquePointer?, _ index: Int32, _ value: String?) {
        if let value {
            bindText(stmt, index, value)
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    private func bindOptionalInt(_ stmt: OpaquePointer?, _ index: Int32, _ value: Int?) {
        if let value {
            sqlite3_bind_int(stmt, index, Int32(value))
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    private func bindOptionalDouble(_ stmt: OpaquePointer?, _ index: Int32, _ value: Double?) {
        if let value {
            sqlite3_bind_double(stmt, index, value)
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    private func bindOptionalBlob(_ stmt: OpaquePointer?, _ index: Int32, _ data: Data?) {
        guard let data else {
            sqlite3_bind_null(stmt, index)
            return
        }
        _ = data.withUnsafeBytes { rawBuffer in
            sqlite3_bind_blob(stmt, index, rawBuffer.baseAddress, Int32(data.count), SQLITE_TRANSIENT)
        }
    }

    private func colText(_ stmt: OpaquePointer?, _ index: Int32) -> String? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let cStr = sqlite3_column_text(stmt, index) else {
            return nil
        }
        return String(cString: cStr)
    }

    private func colOptionalInt(_ stmt: OpaquePointer?, _ index: Int32) -> Int? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL else { return nil }
        return Int(sqlite3_column_int(stmt, index))
    }

    private func colOptionalDouble(_ stmt: OpaquePointer?, _ index: Int32) -> Double? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL else { return nil }
        return sqlite3_column_double(stmt, index)
    }

    private func colOptionalBlob(_ stmt: OpaquePointer?, _ index: Int32) -> Data? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let bytes = sqlite3_column_blob(stmt, index) else {
            return nil
        }
        let count = Int(sqlite3_column_bytes(stmt, index))
        return Data(bytes: bytes, count: count)
    }
}
