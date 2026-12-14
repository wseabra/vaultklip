import AppKit
import VaultKlipCore
import Combine

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let controller: ClipboardController
    private let onOpenPanel: () -> Void
    private let onOpenSettings: () -> Void
    private let onPasteItem: (ClipItem) -> Void
    private var cancellables = Set<AnyCancellable>()

    init(
        controller: ClipboardController,
        onOpenPanel: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onPasteItem: @escaping (ClipItem) -> Void
    ) {
        self.controller = controller
        self.onOpenPanel = onOpenPanel
        self.onOpenSettings = onOpenSettings
        self.onPasteItem = onPasteItem
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        updateIcon()
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        controller.$isPaused
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateIcon()
            }
            .store(in: &cancellables)
    }

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        let symbolName = controller.isPaused ? "pause.circle" : "doc.on.clipboard"
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "VaultKlip")
        image?.isTemplate = true
        button.image = image
        button.toolTip = controller.isPaused ? "VaultKlip (Monitoring Paused)" : "VaultKlip (\(controller.settings.hotKey.displayString))"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let openItem = NSMenuItem(
            title: "Open VaultKlip (\(controller.settings.hotKey.displayString))",
            action: #selector(openPanelAction),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(openItem)

        let pauseTitle = controller.isPaused ? "Resume Monitoring" : "Pause Monitoring"
        let pauseItem = NSMenuItem(title: pauseTitle, action: #selector(togglePauseAction), keyEquivalent: "")
        pauseItem.target = self
        menu.addItem(pauseItem)

        menu.addItem(.separator())

        let recent = Array(controller.allItems.prefix(6))
        if recent.isEmpty {
            let empty = NSMenuItem(title: "No Clipboard History", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            let header = NSMenuItem(title: "Recent Clips", action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)

            for item in recent {
                let truncated = item.previewText.count > 44
                    ? String(item.previewText.prefix(44)) + "…"
                    : item.previewText
                let title = (item.isPinned ? "★ " : "") + truncated
                let menuItem = NSMenuItem(title: title, action: #selector(pasteRecentAction(_:)), keyEquivalent: "")
                menuItem.target = self
                menuItem.representedObject = item.id.uuidString
                menu.addItem(menuItem)
            }
        }

        menu.addItem(.separator())

        let clearItem = NSMenuItem(title: "Clear Unpinned History…", action: #selector(clearUnpinnedAction), keyEquivalent: "")
        clearItem.target = self
        menu.addItem(clearItem)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettingsAction), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit VaultKlip", action: #selector(quitAction), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func openPanelAction() { onOpenPanel() }
    @objc private func togglePauseAction() { controller.isPaused.toggle() }
    @objc private func openSettingsAction() { onOpenSettings() }
    @objc private func quitAction() { NSApp.terminate(nil) }

    @objc private func clearUnpinnedAction() {
        let alert = NSAlert()
        alert.messageText = "Clear Unpinned Clipboard History?"
        alert.informativeText = "Pinned items will be kept. This cannot be undone."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Clear Unpinned")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            controller.clearUnpinned()
        }
    }

    @objc private func pasteRecentAction(_ sender: NSMenuItem) {
        guard let idStr = sender.representedObject as? String,
              let id = UUID(uuidString: idStr),
              let item = controller.allItems.first(where: { $0.id == id }) else {
            return
        }
        onPasteItem(item)
    }
}
