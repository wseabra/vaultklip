# VaultKlip

A fast, native macOS clipboard manager with **AES-GCM secret protection**, **Apple Vision OCR**, smart type detection, and a Spotlight-style floating HUD. Built purely with Swift, SwiftUI, AppKit, SQLite3, CryptoKit, and Vision (macOS 14+).

## Features

- **Spotlight-style Floating Panel (`⌥⌘C`) + Menu Bar Icon**: Instant fuzzy & multi-token search across your clipboard history with a split two-pane preview.
- **Direct Auto-Paste**: Press `Return` (or double-click) to paste directly into the active app, `⌥Return` for plain text, or `⌘Return` to copy without pasting.
- **Rich Content & Smart Detections**:
  - Plain text & Rich text (`.rtf` / `.html` preserved)
  - Images with background **Apple Vision OCR** (searchable & copyable text inside screenshots)
  - Finder file references with native icons and **Reveal in Finder**
  - HTTP/HTTPS URLs with **Open in Browser**
  - `HEX` / `RGB` / `HSL` color swatches with one-click format copy
- **Quick Text Transforms**: Trim whitespace, `UPPERCASE`, `lowercase`, `Title Case`, Pretty/Minify JSON, URL Encode/Decode, and Base64 Encode/Decode.
- **Privacy & Secret Vault**:
  - Automatically ignores concealed/transient password manager entries (`org.nspasteboard.ConcealedType`, etc.)
  - Customizable Excluded Apps list (pre-seeded with Apple Passwords, Keychain Access, 1Password, Bitwarden, Dashlane)
  - Heuristic secret detection (API keys, JWTs, PEM private keys, Bearer tokens, Luhn-validated credit cards) encrypted at rest with **AES-GCM**, masked in the UI (`⌘R` to reveal in memory), and auto-expired after 15 minutes by default.

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌥⌘C` | Toggle VaultKlip floating panel (customizable in Settings) |
| `↑` / `↓` | Navigate clipboard history |
| `↵` | Paste selected item into active app |
| `⌥↵` / `⇧↵` | Paste as plain text (or OCR text for images) |
| `⌘↵` | Copy to clipboard without auto-pasting |
| `⌘1` – `⌘9` | Quick-paste visible item 1–9 (`⌥⌘1`–`⌥⌘9` for plain text) |
| `⌘P` | Pin / unpin selected item |
| `⌘R` | Reveal / hide masked secret |
| `⌘⌫` | Delete selected item |
| `⌘[` / `⌘]` | Switch category filter tabs |
| `⌘,` | Open Settings |

## Installation (DMG)

1. Download `VaultKlip-1.0.0.dmg` from the [GitHub Releases](../../releases) page.
2. Open the `.dmg` and drag **VaultKlip.app** into **Applications**.
3. Because the app is ad-hoc signed (not notarized with a paid Apple Developer ID), clear the quarantine attribute before first launch if macOS Gatekeeper blocks it:
   ```bash
   xattr -cr /Applications/VaultKlip.app
   ```
4. Launch **VaultKlip** and grant **Accessibility** permission when prompted to enable direct auto-paste (`⌘V` simulation). Clicking **Grant Access** automatically resets any stale ad-hoc Accessibility signature after app updates (or run `tccutil reset Accessibility com.waldomiro.vaultklip`).

## Build from Source

```bash
make test     # Run unit & integration tests
make app      # Build & ad-hoc sign ./dist/VaultKlip.app
make dmg      # Package ./dist/VaultKlip-1.0.0.dmg
make run      # Build & launch ./dist/VaultKlip.app
make install  # Copy ./dist/VaultKlip.app to /Applications/VaultKlip.app
```
