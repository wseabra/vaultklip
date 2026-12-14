import AppKit
import Foundation

@MainActor
final class AppIconProvider {
    static let shared = AppIconProvider()

    private var appIconCache: [String: NSImage] = [:]
    private var fileIconCache: [String: NSImage] = [:]

    func icon(forBundleID bundleID: String?) -> NSImage? {
        guard let bundleID, !bundleID.isEmpty else { return nil }
        if let cached = appIconCache[bundleID] {
            return cached
        }
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        let icon = NSWorkspace.shared.icon(forFile: appURL.path)
        icon.size = NSSize(width: 20, height: 20)
        appIconCache[bundleID] = icon
        return icon
    }

    func icon(forFilePath path: String) -> NSImage {
        if let cached = fileIconCache[path] {
            return cached
        }
        let icon = NSWorkspace.shared.icon(forFile: path)
        icon.size = NSSize(width: 24, height: 24)
        fileIconCache[path] = icon
        return icon
    }
}
