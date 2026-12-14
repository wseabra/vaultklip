import AppKit
import ApplicationServices
import VaultKlipCore
import Foundation

@MainActor
enum PasteSimulator {
    static func isAccessibilityTrusted(prompt: Bool = false) -> Bool {
        if prompt {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            return AXIsProcessTrustedWithOptions(options)
        }
        return AXIsProcessTrusted()
    }

    private static let pendingPromptKey = "vaultklip.pendingAccessibilityPrompt"

    static func promptAccessibilityDirectly() {
        _ = isAccessibilityTrusted(prompt: true)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    static func consumePendingAccessibilityPromptIfNeeded() {
        guard UserDefaults.standard.bool(forKey: pendingPromptKey) else { return }
        UserDefaults.standard.set(false, forKey: pendingPromptKey)
        if !isAccessibilityTrusted(prompt: false) {
            promptAccessibilityDirectly()
        }
    }

    static func resetAndRequestAccessibilityPermission() {
        guard !isAccessibilityTrusted(prompt: false) else { return }
        UserDefaults.standard.set(true, forKey: pendingPromptKey)

        let bundleID = Bundle.main.bundleIdentifier ?? "com.waldomiro.vaultklip"
        let appPath = Bundle.main.bundleURL.path

        // Reset stale ad-hoc cdhash row in TCC; if tccd terminates VaultKlip, reopen it automatically
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = [
            "-c",
            "(/usr/bin/tccutil reset Accessibility \"$1\" >/dev/null 2>&1; sleep 0.35; /usr/bin/open \"$2\" >/dev/null 2>&1) &",
            "sh",
            bundleID,
            appPath
        ]
        try? proc.run()

        // Fallback if tccd did not terminate the running process (e.g. first-time grant)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
            consumePendingAccessibilityPromptIfNeeded()
        }
    }

    static func writeToPasteboard(
        item: ClipItem,
        plainTextOnly: Bool,
        controller: ClipboardController
    ) {
        let pb = NSPasteboard.general
        pb.clearContents()

        if plainTextOnly {
            let text: String
            if item.isMasked {
                text = controller.revealSecret(for: item) ?? ""
            } else if item.kind == .image {
                text = item.ocrText ?? item.previewText
            } else if item.kind == .file {
                text = item.filePaths.joined(separator: "\n")
            } else {
                text = item.plainText ?? item.previewText
            }
            pb.setString(text, forType: .string)
            pb.setData(Data("1".utf8), forType: PasteboardMarker.internalType)
            if item.isMasked {
                pb.setData(Data("1".utf8), forType: PasteboardMarker.transientType)
            }
            return
        }

        switch item.kind {
        case .file:
            let urls = item.filePaths.map { URL(fileURLWithPath: $0) as NSURL }
            pb.writeObjects(urls)
            pb.setString(item.filePaths.joined(separator: "\n"), forType: .string)

        case .image:
            if let blobName = item.imageBlobName,
               let pngData = controller.blobStore.load(named: blobName) {
                pb.setData(pngData, forType: .png)
                if let img = NSImage(data: pngData), let tiff = img.tiffRepresentation {
                    pb.setData(tiff, forType: .tiff)
                }
            }

        case .text, .link, .color:
            let text: String
            if item.isMasked {
                text = controller.revealSecret(for: item) ?? ""
            } else {
                text = item.plainText ?? item.previewText
            }
            pb.setString(text, forType: .string)

            if !item.isMasked {
                if let rtfName = item.rtfBlobName,
                   let rtfData = controller.blobStore.load(named: rtfName) {
                    pb.setData(rtfData, forType: .rtf)
                }
                if let htmlName = item.htmlBlobName,
                   let htmlData = controller.blobStore.load(named: htmlName) {
                    pb.setData(htmlData, forType: .html)
                }
            }
        }

        pb.setData(Data("1".utf8), forType: PasteboardMarker.internalType)
        if item.isMasked {
            pb.setData(Data("1".utf8), forType: PasteboardMarker.transientType)
        }
    }

    static func writePlainString(_ string: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(string, forType: .string)
        pb.setData(Data("1".utf8), forType: PasteboardMarker.internalType)
    }

    static func paste(
        item: ClipItem,
        plainTextOnly: Bool,
        copyOnly: Bool,
        targetApp: NSRunningApplication?,
        controller: ClipboardController,
        dismissPanel: () -> Void
    ) {
        writeToPasteboard(item: item, plainTextOnly: plainTextOnly, controller: controller)
        dismissPanel()

        if copyOnly || !controller.settings.autoPaste {
            targetApp?.activate()
            return
        }

        performAutoPaste(targetApp: targetApp, controller: controller)
    }

    static func pasteCustomString(
        _ string: String,
        copyOnly: Bool,
        targetApp: NSRunningApplication?,
        controller: ClipboardController,
        dismissPanel: () -> Void
    ) {
        writePlainString(string)
        dismissPanel()

        if copyOnly || !controller.settings.autoPaste {
            targetApp?.activate()
            return
        }

        performAutoPaste(targetApp: targetApp, controller: controller)
    }

    private static func performAutoPaste(
        targetApp: NSRunningApplication?,
        controller: ClipboardController
    ) {
        targetApp?.activate()

        guard isAccessibilityTrusted(prompt: false) else {
            controller.showAccessibilityBanner = true
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.065) {
            let source = CGEventSource(stateID: .hidSystemState)
            let vKeyCode: CGKeyCode = 0x09 // kVK_ANSI_V

            let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true)
            keyDown?.flags = .maskCommand

            let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
            keyUp?.flags = .maskCommand

            keyDown?.post(tap: .cghidEventTap)
            keyUp?.post(tap: .cghidEventTap)
        }
    }
}
