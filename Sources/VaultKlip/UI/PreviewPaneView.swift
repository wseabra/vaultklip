import AppKit
import VaultKlipCore
import SwiftUI

struct PreviewPaneView: View {
    let item: ClipItem
    @ObservedObject var controller: ClipboardController
    @Binding var isSecretRevealed: Bool
    let onPaste: (Bool, Bool) -> Void
    let onPasteTransformed: (String, Bool) -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            contentArea
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().opacity(0.4)

            metadataAndActionsBar
        }
    }

    @ViewBuilder
    private var contentArea: some View {
        if item.isMasked {
            maskedSecretPreview
        } else {
            switch item.kind {
            case .image:
                imagePreview
            case .color:
                colorPreview
            case .file:
                filePreview
            case .link:
                linkPreview
            case .text:
                textPreview
            }
        }
    }

    private var maskedSecretPreview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(.yellow)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Protected \(item.secretKind?.displayName ?? "Secret")")
                            .font(.system(size: 14, weight: .semibold))
                        if let expiresAt = item.expiresAt {
                            Text(item.isPinned ? "Pinned (auto-expiry paused)" : expiryString(expiresAt))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button(isSecretRevealed ? "Hide (⌘R)" : "Reveal (⌘R)") {
                        isSecretRevealed.toggle()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.yellow.opacity(0.10))
                )

                if isSecretRevealed, let decrypted = controller.revealSecret(for: item) {
                    Text(decrypted)
                        .font(.system(size: 12.5, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.05))
                        )
                } else {
                    Text(item.previewText)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.05))
                        )
                }

                Text("Stored with AES-GCM encryption. Pasting marks the clipboard as transient so password/history tools ignore it.")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .padding(16)
        }
    }

    private var textPreview: some View {
        let text = item.plainText ?? item.previewText
        return ScrollView {
            Text(text)
                .font(.system(size: 12.5, design: looksLikeCode(text) ? .monospaced : .default))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
        }
    }

    private var imagePreview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let blobName = item.imageBlobName,
                   let data = controller.blobStore.load(named: blobName),
                   let nsImg = NSImage(data: data) {
                    Image(nsImage: nsImg)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 240)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
                        )
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("Extracted Text (OCR)", systemImage: "text.viewfinder")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let ocr = item.ocrText, !ocr.isEmpty {
                            Button("Copy OCR Text") {
                                onPasteTransformed(ocr, true)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                    }

                    if let ocr = item.ocrText, !ocr.isEmpty {
                        Text(ocr)
                            .font(.system(size: 11.5, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.primary.opacity(0.05))
                            )
                    } else {
                        Text("No text recognized in image.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .padding(16)
        }
    }

    private var colorPreview: some View {
        let raw = item.plainText ?? item.colorHex ?? ""
        let parsed = ColorParser.parse(raw)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let parsed {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(red: parsed.red, green: parsed.green, blue: parsed.blue, opacity: parsed.alpha))
                        .frame(height: 120)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.2), lineWidth: 1)
                        )

                    VStack(spacing: 8) {
                        colorValueRow(label: "HEX", value: parsed.hex)
                        colorValueRow(label: "RGB", value: parsed.rgbString)
                        colorValueRow(label: "HSL", value: parsed.hslString)
                    }
                } else {
                    Text(raw)
                        .font(.system(size: 13, design: .monospaced))
                }
            }
            .padding(16)
        }
    }

    private func colorValueRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 38, alignment: .leading)
            Text(value)
                .font(.system(size: 12.5, design: .monospaced))
                .textSelection(.enabled)
            Spacer()
            Button("Copy") {
                onPasteTransformed(value, true)
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }

    private var linkPreview: some View {
        let urlStr = item.urlString ?? item.plainText ?? ""
        let url = URL(string: urlStr)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "safari.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(.cyan)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(url?.host ?? "Web Link")
                            .font(.system(size: 14, weight: .semibold))
                        Text("HTTP/HTTPS URL")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let url {
                        Button("Open in Browser") {
                            NSWorkspace.shared.open(url)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.cyan.opacity(0.10))
                )

                Text(urlStr)
                    .font(.system(size: 12.5, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )
            }
            .padding(16)
        }
    }

    private var filePreview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(item.filePaths, id: \.self) { path in
                    let exists = FileManager.default.fileExists(atPath: path)
                    HStack(spacing: 10) {
                        Image(nsImage: AppIconProvider.shared.icon(forFilePath: path))
                            .resizable()
                            .scaledToFit()
                            .frame(width: 28, height: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(URL(fileURLWithPath: path).lastPathComponent)
                                .font(.system(size: 12.5, weight: .medium))
                                .lineLimit(1)
                            Text(path)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(exists ? Color.secondary : Color.red)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        if exists {
                            Button("Reveal") {
                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        } else {
                            Text("Missing")
                                .font(.system(size: 10))
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(9)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )
                }
            }
            .padding(16)
        }
    }

    private var metadataAndActionsBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                if let app = item.sourceAppName {
                    Label(app, systemImage: "app.badge")
                }
                if let w = item.imageWidth, let h = item.imageHeight {
                    Label("\(w)×\(h) px", systemImage: "aspectratio")
                } else if let text = item.plainText, !item.isMasked {
                    Label("\(text.count) chars", systemImage: "character.cursor.ibeam")
                }
                Label(formatBytes(item.byteSize), systemImage: "internaldrive")
                if item.copyCount > 1 {
                    Label("\(item.copyCount)× copied", systemImage: "arrow.triangle.2.circlepath")
                }
                Spacer()
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button("Paste") {
                    onPaste(false, false)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button("Plain Text") {
                    onPaste(true, false)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                if !item.isMasked, let text = item.plainText, !text.isEmpty {
                    Menu("Transform") {
                        ForEach(TextTransform.allCases) { transform in
                            if let output = transform.apply(text) {
                                Button(transform.title) {
                                    onPasteTransformed(output, false)
                                }
                            }
                        }
                    }
                    .menuStyle(.borderedButton)
                    .controlSize(.small)
                    .fixedSize()
                }

                Spacer()

                Button {
                    controller.togglePin(id: item.id)
                } label: {
                    Image(systemName: item.isPinned ? "pin.slash.fill" : "pin")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(item.isPinned ? "Unpin (⌘P)" : "Pin (⌘P)")

                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Delete (⌘⌫)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func looksLikeCode(_ text: String) -> Bool {
        text.contains("{") || text.contains("func ") || text.contains("const ") || text.contains("import ") || text.contains("\n")
    }

    private func formatBytes(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    private func expiryString(_ date: Date) -> String {
        let remaining = Int(date.timeIntervalSinceNow)
        if remaining <= 0 { return "Expiring now…" }
        let mins = remaining / 60
        let secs = remaining % 60
        return String(format: "Auto-expires in %dm %02ds", mins, secs)
    }
}
