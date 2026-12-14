import AppKit
import VaultKlipCore
import SwiftUI

struct VisualEffectBlur: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

struct VaultKlipPanelView: View {
    @ObservedObject var controller: ClipboardController
    @ObservedObject var focusTrigger: PassthroughSubjectWrapper
    let onPasteSelected: (ClipItem, Bool, Bool) -> Void
    let onPasteCustomText: (String, Bool) -> Void
    let onDismiss: () -> Void
    let onOpenSettings: () -> Void
    let onRequestAccessibility: () -> Void

    @FocusState private var isSearchFocused: Bool
    @State private var isSecretRevealed: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            searchHeader
            categoryTabsBar
            if controller.showAccessibilityBanner {
                accessibilityBanner
            }
            Divider().opacity(0.45)
            splitBody
            Divider().opacity(0.45)
            footerLegend
        }
        .background(VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
        )
        .onChange(of: focusTrigger.focusTick) { _, _ in
            isSearchFocused = true
        }
        .onChange(of: focusTrigger.revealTick) { _, _ in
            isSecretRevealed.toggle()
        }
        .onChange(of: focusTrigger.resetRevealTick) { _, _ in
            isSecretRevealed = false
        }
        .onChange(of: controller.selectedItemID) { _, _ in
            isSecretRevealed = false
        }
        .onAppear {
            isSearchFocused = true
        }
    }

    private var searchHeader: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)

            TextField("Search clipboard history, OCR text, apps, colors…", text: $controller.searchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .focused($isSearchFocused)

            if !controller.searchQuery.isEmpty {
                Button {
                    controller.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Button {
                controller.isPaused.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: controller.isPaused ? "pause.circle.fill" : "record.circle")
                        .foregroundStyle(controller.isPaused ? .orange : .green)
                    Text(controller.isPaused ? "Paused" : "Live")
                        .font(.system(size: 11, weight: .medium))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.primary.opacity(0.07), in: Capsule())
            }
            .buttonStyle(.plain)
            .help(controller.isPaused ? "Resume Clipboard Monitoring" : "Pause Clipboard Monitoring")

            Button {
                onOpenSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13.5))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Settings (⌘,)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private var categoryTabsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(CategoryFilter.allCases) { category in
                    let isSelected = controller.selectedCategory == category
                    Button {
                        controller.selectedCategory = category
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: category.systemImage)
                                .font(.system(size: 10.5))
                            Text(category.title)
                                .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule()
                                .fill(isSelected ? Color.accentColor.opacity(0.24) : Color.primary.opacity(0.05))
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(isSelected ? Color.accentColor.opacity(0.55) : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
    }

    private var accessibilityBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "hand.raised.fill")
                .foregroundStyle(.orange)
            Text("Enable Accessibility permission for VaultKlip to auto-paste directly into apps (currently copying to clipboard).")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
            Button("Grant Access") {
                onRequestAccessibility()
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color.orange.opacity(0.12))
    }

    private var splitBody: some View {
        HStack(spacing: 0) {
            // Left Pane: Items List
            Group {
                if controller.filteredItems.isEmpty {
                    emptyState
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 3) {
                                ForEach(Array(controller.filteredItems.enumerated()), id: \.element.id) { index, item in
                                    ClipRowView(
                                        item: item,
                                        index: index,
                                        isSelected: controller.selectedItem?.id == item.id,
                                        blobStore: controller.blobStore,
                                        onPaste: { plainOnly, copyOnly in
                                            onPasteSelected(item, plainOnly, copyOnly)
                                        },
                                        onTogglePin: {
                                            controller.togglePin(id: item.id)
                                        },
                                        onDelete: {
                                            controller.deleteItem(id: item.id)
                                        }
                                    )
                                    .id(item.id)
                                    .onTapGesture(count: 2) {
                                        onPasteSelected(item, false, false)
                                    }
                                    .onTapGesture(count: 1) {
                                        controller.selectedItemID = item.id
                                    }
                                }
                            }
                            .padding(8)
                        }
                        .onChange(of: controller.selectedItemID) { _, newID in
                            if let newID {
                                withAnimation(.easeOut(duration: 0.12)) {
                                    proxy.scrollTo(newID, anchor: .center)
                                }
                            }
                        }
                    }
                }
            }
            .frame(width: 310)

            Divider().opacity(0.45)

            // Right Pane: Rich Preview & Actions
            Group {
                if let item = controller.selectedItem {
                    PreviewPaneView(
                        item: item,
                        controller: controller,
                        isSecretRevealed: $isSecretRevealed,
                        onPaste: { plainOnly, copyOnly in
                            onPasteSelected(item, plainOnly, copyOnly)
                        },
                        onPasteTransformed: { output, copyOnly in
                            onPasteCustomText(output, copyOnly)
                        },
                        onDelete: {
                            controller.deleteItem(id: item.id)
                        }
                    )
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "doc.on.clipboard")
                            .font(.system(size: 30))
                            .foregroundStyle(.tertiary)
                        Text("Select an item to preview")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: controller.searchQuery.isEmpty ? "clipboard" : "magnifyingglass")
                .font(.system(size: 28))
                .foregroundStyle(.tertiary)
            Text(controller.searchQuery.isEmpty ? "Clipboard history is empty" : "No matching clips")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            Text(controller.searchQuery.isEmpty ? "Copy text, images, files, links, or colors to capture them." : "Try a different search term or category.")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footerLegend: some View {
        HStack(spacing: 14) {
            shortcutBadge("↵", "Paste")
            shortcutBadge("⌥↵", "Plain Text")
            shortcutBadge("⌘↵", "Copy Only")
            shortcutBadge("⌘P", "Pin")
            shortcutBadge("⌘⌫", "Delete")
            shortcutBadge("⌘[ / ]", "Filter")
            Spacer()
            Text("\(controller.filteredItems.count) items")
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
    }

    private func shortcutBadge(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 4)
                .padding(.vertical, 1.5)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
        }
    }
}
