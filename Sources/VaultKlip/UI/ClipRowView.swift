import AppKit
import VaultKlipCore
import SwiftUI

struct ClipRowView: View {
    let item: ClipItem
    let index: Int
    let isSelected: Bool
    let blobStore: BlobStore
    let onPaste: (Bool, Bool) -> Void
    let onTogglePin: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            leadingBadge
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.orange)
                    }
                    if item.isMasked {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.yellow)
                    }
                    Text(item.previewText)
                        .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                HStack(spacing: 6) {
                    if let appName = item.sourceAppName {
                        Text(appName)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Text("•")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)

                    Text(relativeTimestamp(item.lastCopiedAt))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)

                    if item.isMasked, let kind = item.secretKind {
                        Text(kind.displayName)
                            .font(.system(size: 9.5, weight: .medium))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.yellow.opacity(0.18), in: Capsule())
                            .foregroundStyle(.yellow)
                    } else if item.hasRichFormatting {
                        Text("Rich")
                            .font(.system(size: 9.5, weight: .medium))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.16), in: Capsule())
                            .foregroundStyle(Color.accentColor)
                    } else if item.kind == .image, let ocr = item.ocrText, !ocr.isEmpty {
                        Text("OCR")
                            .font(.system(size: 9.5, weight: .medium))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.teal.opacity(0.18), in: Capsule())
                            .foregroundStyle(.teal)
                    }
                }
            }

            Spacer(minLength: 4)

            if index < 9 {
                Text("⌘\(index + 1)")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(isSelected ? .primary : .tertiary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.primary.opacity(isSelected ? 0.12 : 0.05))
                    )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.22) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .contextMenu {
            Button("Paste") { onPaste(false, false) }
            Button("Paste as Plain Text") { onPaste(true, false) }
            Button("Copy to Clipboard") { onPaste(false, true) }
            Divider()
            Button(item.isPinned ? "Unpin" : "Pin") { onTogglePin() }
            Button("Delete", role: .destructive) { onDelete() }
        }
    }

    @ViewBuilder
    private var leadingBadge: some View {
        switch item.kind {
        case .color:
            if let hex = item.colorHex, let parsed = ColorParser.parse(hex) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(red: parsed.red, green: parsed.green, blue: parsed.blue, opacity: parsed.alpha))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.22), lineWidth: 1)
                    )
            } else {
                iconCircle(systemName: "paintpalette.fill", color: .pink)
            }

        case .image:
            if let thumbName = item.thumbnailBlobName ?? item.imageBlobName,
               let data = blobStore.load(named: thumbName),
               let nsImg = NSImage(data: data) {
                Image(nsImage: nsImg)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.75)
                    )
            } else {
                iconCircle(systemName: "photo.fill", color: .purple)
            }

        case .file:
            if let first = item.filePaths.first {
                Image(nsImage: AppIconProvider.shared.icon(forFilePath: first))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 26, height: 26)
            } else {
                iconCircle(systemName: "folder.fill", color: .blue)
            }

        case .link:
            iconCircle(systemName: "link", color: .cyan)

        case .text:
            if let appIcon = AppIconProvider.shared.icon(forBundleID: item.sourceAppBundleID) {
                Image(nsImage: appIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
            } else {
                iconCircle(systemName: item.isMasked ? "lock.fill" : "doc.text", color: item.isMasked ? .yellow : .secondary)
            }
        }
    }

    private func iconCircle(systemName: String, color: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(color.opacity(0.16))
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(color)
        }
    }

    private func relativeTimestamp(_ date: Date) -> String {
        let interval = Date().timeIntervalSince(date)
        if interval < 10 { return "Just now" }
        if interval < 60 { return "\(Int(interval))s ago" }
        if interval < 3600 { return "\(Int(interval / 60))m ago" }
        if interval < 86400 { return "\(Int(interval / 3600))h ago" }
        return "\(Int(interval / 86400))d ago"
    }
}
