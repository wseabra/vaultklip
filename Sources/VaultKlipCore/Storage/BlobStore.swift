import Foundation

public final class BlobStore: @unchecked Sendable {
    public let directoryURL: URL

    public init(storageDirectory: URL) throws {
        self.directoryURL = storageDirectory.appendingPathComponent("blobs", isDirectory: true)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }

    public func url(for blobName: String) -> URL {
        directoryURL.appendingPathComponent(blobName)
    }

    @discardableResult
    public func save(_ data: Data, named blobName: String) throws -> URL {
        let target = url(for: blobName)
        try data.write(to: target, options: .atomic)
        return target
    }

    public func load(named blobName: String) -> Data? {
        try? Data(contentsOf: url(for: blobName))
    }

    public func delete(named blobName: String?) {
        guard let blobName, !blobName.isEmpty else { return }
        try? FileManager.default.removeItem(at: url(for: blobName))
    }

    public func deleteBlobs(for item: ClipItem) {
        delete(named: item.rtfBlobName)
        delete(named: item.htmlBlobName)
        delete(named: item.imageBlobName)
        delete(named: item.thumbnailBlobName)
    }

    public func deleteAll() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil) else { return }
        for file in files {
            try? fm.removeItem(at: file)
        }
    }

    public func totalDiskUsageBytes() -> Int64 {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.fileSizeKey]
        ) else { return 0 }
        var total: Int64 = 0
        for file in files {
            if let values = try? file.resourceValues(forKeys: [.fileSizeKey]),
               let size = values.fileSize {
                total += Int64(size)
            }
        }
        return total
    }
}
