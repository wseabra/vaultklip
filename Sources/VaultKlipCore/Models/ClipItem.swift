import Foundation

public enum ClipKind: String, Codable, CaseIterable, Sendable {
    case text
    case image
    case link
    case file
    case color

    public var displayName: String {
        switch self {
        case .text: return "Text"
        case .image: return "Image"
        case .link: return "Link"
        case .file: return "File"
        case .color: return "Color"
        }
    }
}

public enum CategoryFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case text
    case images
    case links
    case files
    case colors
    case pinned

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .all: return "All"
        case .text: return "Text"
        case .images: return "Images"
        case .links: return "Links"
        case .files: return "Files"
        case .colors: return "Colors"
        case .pinned: return "Pinned"
        }
    }

    public var systemImage: String {
        switch self {
        case .all: return "tray.full"
        case .text: return "doc.text"
        case .images: return "photo"
        case .links: return "link"
        case .files: return "folder"
        case .colors: return "paintpalette"
        case .pinned: return "pin.fill"
        }
    }

    public func matches(_ item: ClipItem) -> Bool {
        switch self {
        case .all: return true
        case .text: return item.kind == .text
        case .images: return item.kind == .image
        case .links: return item.kind == .link
        case .files: return item.kind == .file
        case .colors: return item.kind == .color
        case .pinned: return item.isPinned
        }
    }
}

public enum SecretKind: String, Codable, CaseIterable, Sendable {
    case apiKey
    case jwt
    case privateKey
    case creditCard
    case bearerToken
    case genericSecret

    public var displayName: String {
        switch self {
        case .apiKey: return "API Key"
        case .jwt: return "JWT Token"
        case .privateKey: return "Private Key"
        case .creditCard: return "Credit Card"
        case .bearerToken: return "Bearer Token"
        case .genericSecret: return "Secret"
        }
    }
}

public enum SecretHandlingMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case captureMasked
    case skipCompletely
    case captureNormally

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .captureMasked: return "Capture Masked & Auto-Expire"
        case .skipCompletely: return "Skip Completely (Never Store)"
        case .captureNormally: return "Capture Normally"
        }
    }
}

public struct ParsedColor: Codable, Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double
    public let hex: String
    public let rgbString: String
    public let hslString: String

    public init(
        red: Double,
        green: Double,
        blue: Double,
        alpha: Double,
        hex: String,
        rgbString: String,
        hslString: String
    ) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
        self.hex = hex
        self.rgbString = rgbString
        self.hslString = hslString
    }
}

public struct ClipItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let kind: ClipKind
    public var plainText: String?
    public var previewText: String
    public var ocrText: String?
    public var rtfBlobName: String?
    public var htmlBlobName: String?
    public var imageBlobName: String?
    public var thumbnailBlobName: String?
    public var filePaths: [String]
    public var colorHex: String?
    public var urlString: String?
    public var imageWidth: Int?
    public var imageHeight: Int?
    public var byteSize: Int
    public var sourceAppBundleID: String?
    public var sourceAppName: String?
    public let contentHash: String
    public let createdAt: Date
    public var lastCopiedAt: Date
    public var copyCount: Int
    public var isPinned: Bool
    public var isMasked: Bool
    public var secretKind: SecretKind?
    public var encryptedPayload: Data?
    public var expiresAt: Date?

    public init(
        id: UUID = UUID(),
        kind: ClipKind,
        plainText: String? = nil,
        previewText: String,
        ocrText: String? = nil,
        rtfBlobName: String? = nil,
        htmlBlobName: String? = nil,
        imageBlobName: String? = nil,
        thumbnailBlobName: String? = nil,
        filePaths: [String] = [],
        colorHex: String? = nil,
        urlString: String? = nil,
        imageWidth: Int? = nil,
        imageHeight: Int? = nil,
        byteSize: Int = 0,
        sourceAppBundleID: String? = nil,
        sourceAppName: String? = nil,
        contentHash: String,
        createdAt: Date = Date(),
        lastCopiedAt: Date = Date(),
        copyCount: Int = 1,
        isPinned: Bool = false,
        isMasked: Bool = false,
        secretKind: SecretKind? = nil,
        encryptedPayload: Data? = nil,
        expiresAt: Date? = nil
    ) {
        self.id = id
        self.kind = kind
        self.plainText = plainText
        self.previewText = previewText
        self.ocrText = ocrText
        self.rtfBlobName = rtfBlobName
        self.htmlBlobName = htmlBlobName
        self.imageBlobName = imageBlobName
        self.thumbnailBlobName = thumbnailBlobName
        self.filePaths = filePaths
        self.colorHex = colorHex
        self.urlString = urlString
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.byteSize = byteSize
        self.sourceAppBundleID = sourceAppBundleID
        self.sourceAppName = sourceAppName
        self.contentHash = contentHash
        self.createdAt = createdAt
        self.lastCopiedAt = lastCopiedAt
        self.copyCount = copyCount
        self.isPinned = isPinned
        self.isMasked = isMasked
        self.secretKind = secretKind
        self.encryptedPayload = encryptedPayload
        self.expiresAt = expiresAt
    }

    public var hasRichFormatting: Bool {
        rtfBlobName != nil || htmlBlobName != nil
    }
}

public final class AppSettings: ObservableObject, @unchecked Sendable {
    public static let defaultExcludedBundleIDs: [String] = [
        "com.apple.Passwords",
        "com.apple.keychainaccess",
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.bitwarden.desktop",
        "com.dashlane.dashlanephonefinal"
    ]

    private enum Keys {
        static let maxItems = "vaultklip.maxItems"
        static let retentionDays = "vaultklip.retentionDays"
        static let ignoreConcealed = "vaultklip.ignoreConcealed"
        static let secretHandlingMode = "vaultklip.secretHandlingMode"
        static let secretTTLMinutes = "vaultklip.secretTTLMinutes"
        static let autoPaste = "vaultklip.autoPaste"
        static let playSoundOnCopy = "vaultklip.playSoundOnCopy"
        static let excludedBundleIDs = "vaultklip.excludedBundleIDs"
        static let hotKeyCode = "vaultklip.hotKeyCode"
        static let hotKeyModifiers = "vaultklip.hotKeyModifiers"
    }

    private let defaults: UserDefaults

    @Published public var maxItems: Int {
        didSet { defaults.set(maxItems, forKey: Keys.maxItems) }
    }

    @Published public var retentionDays: Int {
        didSet { defaults.set(retentionDays, forKey: Keys.retentionDays) }
    }

    @Published public var ignoreConcealed: Bool {
        didSet { defaults.set(ignoreConcealed, forKey: Keys.ignoreConcealed) }
    }

    @Published public var secretHandlingMode: SecretHandlingMode {
        didSet { defaults.set(secretHandlingMode.rawValue, forKey: Keys.secretHandlingMode) }
    }

    @Published public var secretTTLMinutes: Int {
        didSet { defaults.set(secretTTLMinutes, forKey: Keys.secretTTLMinutes) }
    }

    @Published public var autoPaste: Bool {
        didSet { defaults.set(autoPaste, forKey: Keys.autoPaste) }
    }

    @Published public var playSoundOnCopy: Bool {
        didSet { defaults.set(playSoundOnCopy, forKey: Keys.playSoundOnCopy) }
    }

    @Published public var excludedBundleIDs: [String] {
        didSet { defaults.set(excludedBundleIDs, forKey: Keys.excludedBundleIDs) }
    }

    @Published public var hotKey: HotKeyCombo {
        didSet {
            defaults.set(Int(hotKey.keyCode), forKey: Keys.hotKeyCode)
            defaults.set(Int(hotKey.carbonModifiers), forKey: Keys.hotKeyModifiers)
        }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let storedMax = defaults.object(forKey: Keys.maxItems) as? Int
        self.maxItems = storedMax ?? 500

        let storedDays = defaults.object(forKey: Keys.retentionDays) as? Int
        self.retentionDays = storedDays ?? 30

        let storedIgnore = defaults.object(forKey: Keys.ignoreConcealed) as? Bool
        self.ignoreConcealed = storedIgnore ?? true

        if let modeRaw = defaults.string(forKey: Keys.secretHandlingMode),
           let mode = SecretHandlingMode(rawValue: modeRaw) {
            self.secretHandlingMode = mode
        } else {
            self.secretHandlingMode = .captureMasked
        }

        let storedTTL = defaults.object(forKey: Keys.secretTTLMinutes) as? Int
        self.secretTTLMinutes = storedTTL ?? 15

        let storedAutoPaste = defaults.object(forKey: Keys.autoPaste) as? Bool
        self.autoPaste = storedAutoPaste ?? true

        let storedSound = defaults.object(forKey: Keys.playSoundOnCopy) as? Bool
        self.playSoundOnCopy = storedSound ?? false

        if let excluded = defaults.stringArray(forKey: Keys.excludedBundleIDs) {
            self.excludedBundleIDs = excluded
        } else {
            self.excludedBundleIDs = Self.defaultExcludedBundleIDs
        }

        if let code = defaults.object(forKey: Keys.hotKeyCode) as? Int,
           let mods = defaults.object(forKey: Keys.hotKeyModifiers) as? Int {
            self.hotKey = HotKeyCombo(keyCode: UInt32(code), carbonModifiers: UInt32(mods))
        } else {
            self.hotKey = HotKeyCombo.defaultOptionCommandC
        }
    }
}
