import AppKit
import VaultKlipCore
import SwiftUI

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class FloatingPanelController: NSObject, NSWindowDelegate {
    private let panel: FloatingPanel
    private let controller: ClipboardController
    private let onOpenSettings: () -> Void

    private var previousFrontmostApp: NSRunningApplication?
    private var keyMonitor: Any?
    private var focusSearchTrigger = PassthroughSubjectWrapper()
    var isRevealActive: Bool = false

    init(controller: ClipboardController, onOpenSettings: @escaping () -> Void) {
        self.controller = controller
        self.onOpenSettings = onOpenSettings

        let panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 500),
            styleMask: [.titled, .fullSizeContentView, .resizable],
            backing: .buffered,
            defer: false
        )
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.minSize = NSSize(width: 640, height: 400)
        panel.isMovableByWindowBackground = true

        self.panel = panel
        super.init()
        panel.delegate = self

        let rootView = VaultKlipPanelView(
            controller: controller,
            focusTrigger: focusSearchTrigger,
            onPasteSelected: { [weak self] item, plainTextOnly, copyOnly in
                self?.pasteItem(item, plainTextOnly: plainTextOnly, copyOnly: copyOnly)
            },
            onPasteCustomText: { [weak self] text, copyOnly in
                self?.pasteCustomText(text, copyOnly: copyOnly)
            },
            onDismiss: { [weak self] in
                self?.hide(restorePreviousApp: true)
            },
            onOpenSettings: { [weak self] in
                self?.hide(restorePreviousApp: false)
                self?.onOpenSettings()
            },
            onRequestAccessibility: { [weak self] in
                self?.hide(restorePreviousApp: false)
                NSApp.deactivate()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    PasteSimulator.resetAndRequestAccessibilityPermission()
                }
            }
        )
        panel.contentView = NSHostingView(rootView: rootView)
    }

    var isVisible: Bool {
        panel.isVisible
    }

    func toggle() {
        if panel.isVisible {
            hide(restorePreviousApp: true)
        } else {
            show()
        }
    }

    func show() {
        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousFrontmostApp = front
        }

        controller.purgeExpiredSecrets()
        controller.selectedItemID = controller.filteredItems.first?.id
        controller.showAccessibilityBanner = controller.settings.autoPaste && !PasteSimulator.isAccessibilityTrusted(prompt: false)

        positionOnActiveScreen()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        focusSearchTrigger.fire()
        installKeyMonitor()
    }

    func hide(restorePreviousApp: Bool) {
        removeKeyMonitor()
        panel.orderOut(nil)
        focusSearchTrigger.resetReveal()
        if restorePreviousApp {
            previousFrontmostApp?.activate()
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        if panel.isVisible {
            hide(restorePreviousApp: false)
        }
    }

    func pasteItem(_ item: ClipItem, plainTextOnly: Bool, copyOnly: Bool) {
        PasteSimulator.paste(
            item: item,
            plainTextOnly: plainTextOnly,
            copyOnly: copyOnly,
            targetApp: previousFrontmostApp,
            controller: controller,
            dismissPanel: { [weak self] in
                self?.hide(restorePreviousApp: false)
            }
        )
    }

    func pasteCustomText(_ text: String, copyOnly: Bool) {
        PasteSimulator.pasteCustomString(
            text,
            copyOnly: copyOnly,
            targetApp: previousFrontmostApp,
            controller: controller,
            dismissPanel: { [weak self] in
                self?.hide(restorePreviousApp: false)
            }
        )
    }

    private func positionOnActiveScreen() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        guard let visibleFrame = screen?.visibleFrame else { return }

        let size = panel.frame.size
        let x = visibleFrame.midX - size.width / 2
        let y = visibleFrame.minY + (visibleFrame.height - size.height) * 0.66
        panel.setFrameOrigin(NSPoint(x: x.rounded(), y: y.rounded()))
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isKeyWindow else { return event }
            return self.handleKeyDown(event) ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        switch event.keyCode {
        case 53: // Esc
            hide(restorePreviousApp: true)
            return true

        case 126: // Up arrow
            controller.moveSelection(delta: -1)
            return true

        case 125: // Down arrow
            controller.moveSelection(delta: 1)
            return true

        case 36, 76: // Return / Enter
            guard let item = controller.selectedItem else { return false }
            let copyOnly = mods.contains(.command)
            let plainOnly = mods.contains(.option) || mods.contains(.shift)
            pasteItem(item, plainTextOnly: plainOnly, copyOnly: copyOnly)
            return true

        default:
            break
        }

        if mods.contains(.command) {
            // Cmd+1..9 quick paste (with optional Option for plain text)
            let digitKeyCodes: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]
            if let idx = digitKeyCodes.firstIndex(of: event.keyCode),
               idx < controller.filteredItems.count {
                let item = controller.filteredItems[idx]
                let plainOnly = mods.contains(.option)
                pasteItem(item, plainTextOnly: plainOnly, copyOnly: false)
                return true
            }

            switch event.keyCode {
            case 35: // Cmd+P -> Pin
                if let id = controller.selectedItem?.id {
                    controller.togglePin(id: id)
                    return true
                }
            case 51: // Cmd+Backspace -> Delete
                if let id = controller.selectedItem?.id {
                    controller.deleteItem(id: id)
                    return true
                }
            case 15: // Cmd+R -> Toggle reveal secret
                if controller.selectedItem?.isMasked == true {
                    focusSearchTrigger.toggleReveal()
                    return true
                }
            case 33: // Cmd+[
                controller.selectNextCategory(delta: -1)
                return true
            case 30: // Cmd+]
                controller.selectNextCategory(delta: 1)
                return true
            case 43: // Cmd+, -> Settings
                hide(restorePreviousApp: false)
                onOpenSettings()
                return true
            default:
                break
            }
        }

        return false
    }
}

@MainActor
final class PassthroughSubjectWrapper: ObservableObject {
    @Published var focusTick: Int = 0
    @Published var revealTick: Int = 0
    @Published var resetRevealTick: Int = 0

    func fire() {
        focusTick &+= 1
    }

    func toggleReveal() {
        revealTick &+= 1
    }

    func resetReveal() {
        resetRevealTick &+= 1
    }
}
