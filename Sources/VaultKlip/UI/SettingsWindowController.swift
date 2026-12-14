import AppKit
import VaultKlipCore
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class SettingsWindowController: NSObject {
    private var window: NSWindow?
    private let controller: ClipboardController
    private let onHotKeyChanged: (HotKeyCombo) -> Void

    init(controller: ClipboardController, onHotKeyChanged: @escaping (HotKeyCombo) -> Void) {
        self.controller = controller
        self.onHotKeyChanged = onHotKeyChanged
    }

    func show() {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let view = SettingsView(
            controller: controller,
            settings: controller.settings,
            onHotKeyChanged: onHotKeyChanged
        )
        let hosting = NSHostingView(rootView: view)
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 420),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = "VaultKlip Settings"
        win.contentView = hosting
        win.center()
        win.isReleasedWhenClosed = false
        self.window = win

        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }
}

private struct SettingsView: View {
    @ObservedObject var controller: ClipboardController
    @ObservedObject var settings: AppSettings
    let onHotKeyChanged: (HotKeyCombo) -> Void

    var body: some View {
        TabView {
            GeneralSettingsTab(settings: settings, onHotKeyChanged: onHotKeyChanged)
                .tabItem { Label("General", systemImage: "gearshape") }

            StorageSettingsTab(controller: controller, settings: settings)
                .tabItem { Label("Storage", systemImage: "externaldrive") }

            PrivacySettingsTab(settings: settings)
                .tabItem { Label("Privacy & Security", systemImage: "lock.shield") }
        }
        .padding(16)
        .frame(width: 540, height: 420)
    }
}

private struct GeneralSettingsTab: View {
    @ObservedObject var settings: AppSettings
    let onHotKeyChanged: (HotKeyCombo) -> Void

    @State private var isRecordingHotKey = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var isAccessibilityTrusted = PasteSimulator.isAccessibilityTrusted(prompt: false)

    var body: some View {
        Form {
            Section("Global Shortcut") {
                HStack {
                    Text("Open VaultKlip Panel")
                    Spacer()
                    HotKeyRecorderButton(
                        combo: $settings.hotKey,
                        isRecording: $isRecordingHotKey,
                        onRecorded: onHotKeyChanged
                    )
                }
            }

            Section("Paste Behavior") {
                Toggle("Auto-paste into active app on Return", isOn: $settings.autoPaste)
                Toggle("Play subtle sound on capture", isOn: $settings.playSoundOnCopy)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Accessibility Permission")
                        Text(isAccessibilityTrusted ? "Granted — auto-paste is active." : "Required to simulate ⌘V into other apps.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isAccessibilityTrusted {
                        Label("Granted", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Grant Access…") {
                            PasteSimulator.resetAndRequestAccessibilityPermission()
                        }
                    }
                }
            }

            Section("Startup") {
                Toggle("Launch VaultKlip at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            isAccessibilityTrusted = PasteSimulator.isAccessibilityTrusted(prompt: false)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isAccessibilityTrusted = PasteSimulator.isAccessibilityTrusted(prompt: false)
        }
        .onReceive(Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()) { _ in
            isAccessibilityTrusted = PasteSimulator.isAccessibilityTrusted(prompt: false)
        }
    }
}

private struct StorageSettingsTab: View {
    @ObservedObject var controller: ClipboardController
    @ObservedObject var settings: AppSettings
    @State private var confirmClearAll = false

    var body: some View {
        Form {
            Section("Retention Policy") {
                Stepper("Keep up to \(settings.maxItems) unpinned items", value: $settings.maxItems, in: 50...5000, step: 50)
                    .onChange(of: settings.maxItems) { _, _ in
                        controller.applyRetentionPolicy()
                    }

                Stepper("Delete unpinned items older than \(settings.retentionDays) days", value: $settings.retentionDays, in: 1...365, step: 1)
                    .onChange(of: settings.retentionDays) { _, _ in
                        controller.applyRetentionPolicy()
                    }
            }

            Section("Usage") {
                HStack {
                    Text("Stored Items")
                    Spacer()
                    Text("\(controller.allItems.count) (\(controller.allItems.filter(\.isPinned).count) pinned)")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Disk Footprint")
                    Spacer()
                    Text(ByteCountFormatter.string(fromByteCount: controller.totalDiskUsageBytes(), countStyle: .file))
                        .foregroundStyle(.secondary)
                }
            }

            Section("Maintenance") {
                HStack {
                    Button("Clear Unpinned History") {
                        controller.clearUnpinned()
                    }
                    Spacer()
                    Button("Clear All (Including Pinned)", role: .destructive) {
                        confirmClearAll = true
                    }
                }
            }
        }
        .formStyle(.grouped)
        .alert("Clear All Clipboard History?", isPresented: $confirmClearAll) {
            Button("Clear All", role: .destructive) {
                controller.clearAll()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will permanently delete all captured items, images, and pinned clips.")
        }
    }
}

private struct PrivacySettingsTab: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section("Password Managers & Concealed Data") {
                Toggle("Ignore concealed & transient pasteboard items", isOn: $settings.ignoreConcealed)
            }

            Section("Heuristic Secret Detection") {
                Picker("When an API key, JWT, private key, or card is copied", selection: $settings.secretHandlingMode) {
                    ForEach(SecretHandlingMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }

                if settings.secretHandlingMode == .captureMasked {
                    Picker("Auto-expire masked secrets after", selection: $settings.secretTTLMinutes) {
                        Text("5 minutes").tag(5)
                        Text("15 minutes").tag(15)
                        Text("30 minutes").tag(30)
                        Text("60 minutes").tag(60)
                    }
                }
            }

            Section("Excluded Applications") {
                List {
                    ForEach(settings.excludedBundleIDs, id: \.self) { bundleID in
                        HStack {
                            if let icon = AppIconProvider.shared.icon(forBundleID: bundleID) {
                                Image(nsImage: icon)
                                    .resizable()
                                    .frame(width: 18, height: 18)
                            }
                            Text(bundleID)
                                .font(.system(size: 12, design: .monospaced))
                            Spacer()
                            Button {
                                settings.excludedBundleIDs.removeAll { $0 == bundleID }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(height: 110)

                Button("Add Application…") {
                    pickApplicationToExclude()
                }
            }
        }
        .formStyle(.grouped)
    }

    private func pickApplicationToExclude() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK,
           let url = panel.url,
           let bundle = Bundle(url: url),
           let bundleID = bundle.bundleIdentifier,
           !settings.excludedBundleIDs.contains(bundleID) {
            settings.excludedBundleIDs.append(bundleID)
        }
    }
}

private struct HotKeyRecorderButton: View {
    @Binding var combo: HotKeyCombo
    @Binding var isRecording: Bool
    let onRecorded: (HotKeyCombo) -> Void

    @State private var monitor: Any?

    var body: some View {
        Button {
            toggleRecording()
        } label: {
            Text(isRecording ? "Press Shortcut… (Esc to cancel)" : combo.displayString)
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
        }
        .buttonStyle(.bordered)
        .onDisappear { stopRecording() }
    }

    private func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            isRecording = true
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                if event.keyCode == 53 { // Esc
                    stopRecording()
                    return nil
                }
                let mods = HotKeyCombo.carbonModifiers(from: event.modifierFlags)
                guard mods != 0 else { return nil } // require at least one modifier
                let newCombo = HotKeyCombo(keyCode: UInt32(event.keyCode), carbonModifiers: mods)
                combo = newCombo
                onRecorded(newCombo)
                stopRecording()
                return nil
            }
        }
    }

    private func stopRecording() {
        isRecording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}
