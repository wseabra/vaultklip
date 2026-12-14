import AppKit
import Combine
import Foundation

@MainActor
public final class ClipboardController: ObservableObject {
    @Published public private(set) var allItems: [ClipItem] = []
    @Published public private(set) var filteredItems: [ClipItem] = []
    @Published public var searchQuery: String = "" {
        didSet { recomputeFiltered() }
    }
    @Published public var selectedCategory: CategoryFilter = .all {
        didSet { recomputeFiltered() }
    }
    @Published public var selectedItemID: UUID?
    @Published public var isPaused: Bool = false
    @Published public var showAccessibilityBanner: Bool = false
    @Published public var statusMessage: String?

    public let settings: AppSettings
    public let store: SQLiteClipStore
    public let blobStore: BlobStore
    public let vault: SecretVault
    public let storageDirectory: URL

    private var lastChangeCount: Int
    private var pollTimer: Timer?
    private var expiryTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    public init(storageDirectory: URL? = nil, settings: AppSettings = AppSettings()) throws {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = storageDirectory ?? appSupport.appendingPathComponent("VaultKlip", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        self.storageDirectory = dir
        self.settings = settings
        self.blobStore = try BlobStore(storageDirectory: dir)
        self.vault = try SecretVault(storageDirectory: dir)
        self.store = try SQLiteClipStore(storageDirectory: dir, blobStore: blobStore)
        self.lastChangeCount = NSPasteboard.general.changeCount

        _ = try? store.purgeExpiredSecrets()
        try? store.prune(maxItems: settings.maxItems, retentionDays: settings.retentionDays)
        reloadFromStore()
    }

    public func startMonitoring() {
        guard pollTimer == nil else { return }
        lastChangeCount = NSPasteboard.general.changeCount

        let poll = Timer(timeInterval: 0.35, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkPasteboard()
            }
        }
        poll.tolerance = 0.08
        RunLoop.main.add(poll, forMode: .common)
        pollTimer = poll

        let expiry = Timer(timeInterval: 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.purgeExpiredSecrets()
            }
        }
        expiry.tolerance = 5.0
        RunLoop.main.add(expiry, forMode: .common)
        expiryTimer = expiry
    }

    public func stopMonitoring() {
        pollTimer?.invalidate()
        pollTimer = nil
        expiryTimer?.invalidate()
        expiryTimer = nil
    }

    public func reloadFromStore() {
        allItems = (try? store.fetchAll()) ?? []
        recomputeFiltered()
    }

    public func recomputeFiltered() {
        filteredItems = FuzzySearch.filter(
            items: allItems,
            query: searchQuery,
            category: selectedCategory
        )
        if let currentID = selectedItemID, filteredItems.contains(where: { $0.id == currentID }) {
            return
        }
        selectedItemID = filteredItems.first?.id
    }

    public var selectedItem: ClipItem? {
        guard let selectedItemID else { return filteredItems.first }
        return filteredItems.first(where: { $0.id == selectedItemID }) ?? filteredItems.first
    }

    public func moveSelection(delta: Int) {
        guard !filteredItems.isEmpty else {
            selectedItemID = nil
            return
        }
        guard let currentID = selectedItemID,
              let idx = filteredItems.firstIndex(where: { $0.id == currentID }) else {
            selectedItemID = filteredItems.first?.id
            return
        }
        let nextIdx = max(0, min(filteredItems.count - 1, idx + delta))
        selectedItemID = filteredItems[nextIdx].id
    }

    public func selectNextCategory(delta: Int) {
        let all = CategoryFilter.allCases
        guard let idx = all.firstIndex(of: selectedCategory) else { return }
        let next = (idx + delta + all.count) % all.count
        selectedCategory = all[next]
    }

    public func togglePin(id: UUID) {
        guard let _ = try? store.togglePin(id: id) else { return }
        reloadFromStore()
    }

    public func deleteItem(id: UUID) {
        let currentIdx = filteredItems.firstIndex(where: { $0.id == id })
        try? store.delete(id: id)
        reloadFromStore()
        if let currentIdx, !filteredItems.isEmpty {
            let nextIdx = min(currentIdx, filteredItems.count - 1)
            selectedItemID = filteredItems[nextIdx].id
        }
    }

    public func clearUnpinned() {
        try? store.clearUnpinned()
        reloadFromStore()
    }

    public func clearAll() {
        try? store.clearAll()
        reloadFromStore()
    }

    public func revealSecret(for item: ClipItem) -> String? {
        guard item.isMasked, let encrypted = item.encryptedPayload else {
            return item.plainText
        }
        return try? vault.decrypt(encrypted)
    }

    public func purgeExpiredSecrets() {
        if let purged = try? store.purgeExpiredSecrets(), purged > 0 {
            reloadFromStore()
        }
    }

    public func applyRetentionPolicy() {
        try? store.prune(maxItems: settings.maxItems, retentionDays: settings.retentionDays)
        reloadFromStore()
    }

    public func totalDiskUsageBytes() -> Int64 {
        blobStore.totalDiskUsageBytes() + store.databaseFileSizeBytes()
    }

    private func checkPasteboard() {
        guard !isPaused else {
            lastChangeCount = NSPasteboard.general.changeCount
            return
        }

        let pb = NSPasteboard.general
        let currentCount = pb.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        let frontApp = NSWorkspace.shared.frontmostApplication
        let bundleID = frontApp?.bundleIdentifier
        let appName = frontApp?.localizedName

        if PasteboardExtractor.shouldIgnore(
            pasteboard: pb,
            frontmostBundleID: bundleID,
            settings: settings
        ) {
            return
        }

        guard let captured = PasteboardExtractor.extract(
            from: pb,
            sourceAppBundleID: bundleID,
            sourceAppName: appName,
            settings: settings,
            blobStore: blobStore,
            vault: vault
        ) else {
            return
        }

        guard let saved = try? store.upsert(
            captured,
            maxItems: settings.maxItems,
            retentionDays: settings.retentionDays
        ) else {
            return
        }

        if settings.playSoundOnCopy {
            NSSound(named: "Tink")?.play()
        }

        reloadFromStore()

        // Async OCR for newly captured images without existing OCR text
        if saved.kind == .image, saved.ocrText == nil,
           let imageBlobName = saved.imageBlobName,
           let imageData = blobStore.load(named: imageBlobName) {
            let itemID = saved.id
            Task {
                if let text = await OCRService.recognizeText(fromImageData: imageData) {
                    try? self.store.updateOCRText(id: itemID, ocrText: text)
                    self.reloadFromStore()
                }
            }
        }
    }
}
