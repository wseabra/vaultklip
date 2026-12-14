import AppKit
import VaultKlipCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: ClipboardController!
    private var hotKeyManager: GlobalHotKeyManager!
    private var panelController: FloatingPanelController!
    private var menuBarController: MenuBarController!
    private var settingsController: SettingsWindowController!
    private var accessibilityTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        do {
            controller = try ClipboardController()
        } catch {
            let alert = NSAlert()
            alert.messageText = "Failed to initialize VaultKlip storage"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .critical
            alert.runModal()
            NSApp.terminate(nil)
            return
        }

        hotKeyManager = GlobalHotKeyManager()

        settingsController = SettingsWindowController(
            controller: controller,
            onHotKeyChanged: { [weak self] newCombo in
                self?.registerHotKey(newCombo)
            }
        )

        panelController = FloatingPanelController(
            controller: controller,
            onOpenSettings: { [weak self] in
                self?.settingsController.show()
            }
        )

        menuBarController = MenuBarController(
            controller: controller,
            onOpenPanel: { [weak self] in
                self?.panelController.show()
            },
            onOpenSettings: { [weak self] in
                self?.settingsController.show()
            },
            onPasteItem: { [weak self] item in
                self?.panelController.pasteItem(item, plainTextOnly: false, copyOnly: false)
            }
        )

        registerHotKey(controller.settings.hotKey)
        controller.startMonitoring()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            PasteSimulator.consumePendingAccessibilityPromptIfNeeded()
        }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshAccessibilityBanner()
            }
        }

        let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshAccessibilityBanner()
            }
        }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        accessibilityTimer = timer
    }

    func applicationWillTerminate(_ notification: Notification) {
        accessibilityTimer?.invalidate()
        accessibilityTimer = nil
        controller?.stopMonitoring()
        hotKeyManager?.unregister()
    }

    private func refreshAccessibilityBanner() {
        let shouldShow = controller.settings.autoPaste && !PasteSimulator.isAccessibilityTrusted(prompt: false)
        if controller.showAccessibilityBanner != shouldShow {
            controller.showAccessibilityBanner = shouldShow
        }
    }

    private func registerHotKey(_ combo: HotKeyCombo) {
        hotKeyManager.register(combo) { [weak self] in
            self?.panelController.toggle()
        }
    }
}
