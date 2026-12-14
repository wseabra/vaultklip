import AppKit
import Foundation

public struct HotKeyCombo: Codable, Equatable, Sendable {
    public let keyCode: UInt32
    public let carbonModifiers: UInt32

    // Carbon modifier constants (from HIToolbox/Events.h) so VaultKlipCore needs no Carbon import
    public static let carbonCmdKey: UInt32 = 1 << 8       // 0x0100
    public static let carbonShiftKey: UInt32 = 1 << 9     // 0x0200
    public static let carbonOptionKey: UInt32 = 1 << 11   // 0x0800
    public static let carbonControlKey: UInt32 = 1 << 12  // 0x1000

    /// Default global shortcut: Option + Command + C (⌥⌘C)
    public static let defaultOptionCommandC = HotKeyCombo(
        keyCode: 0x08, // kVK_ANSI_C
        carbonModifiers: carbonOptionKey | carbonCmdKey
    )

    public init(keyCode: UInt32, carbonModifiers: UInt32) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
    }

    public static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.command) { result |= carbonCmdKey }
        if flags.contains(.option) { result |= carbonOptionKey }
        if flags.contains(.control) { result |= carbonControlKey }
        if flags.contains(.shift) { result |= carbonShiftKey }
        return result
    }

    public var displayString: String {
        var parts = ""
        if (carbonModifiers & Self.carbonControlKey) != 0 { parts += "⌃" }
        if (carbonModifiers & Self.carbonOptionKey) != 0 { parts += "⌥" }
        if (carbonModifiers & Self.carbonShiftKey) != 0 { parts += "⇧" }
        if (carbonModifiers & Self.carbonCmdKey) != 0 { parts += "⌘" }
        parts += Self.keyName(for: keyCode)
        return parts
    }

    public static func keyName(for keyCode: UInt32) -> String {
        let map: [UInt32: String] = [
            0x00: "A", 0x0B: "B", 0x08: "C", 0x02: "D", 0x0E: "E", 0x03: "F",
            0x05: "G", 0x04: "H", 0x22: "I", 0x26: "J", 0x28: "K", 0x25: "L",
            0x2E: "M", 0x2D: "N", 0x1F: "O", 0x23: "P", 0x0C: "Q", 0x0F: "R",
            0x01: "S", 0x11: "T", 0x20: "U", 0x09: "V", 0x0D: "W", 0x07: "X",
            0x10: "Y", 0x06: "Z",
            0x12: "1", 0x13: "2", 0x14: "3", 0x15: "4", 0x17: "5",
            0x16: "6", 0x1A: "7", 0x1C: "8", 0x19: "9", 0x1D: "0",
            0x31: "Space", 0x24: "↩", 0x30: "⇥", 0x33: "⌫",
            0x2B: ",", 0x2F: ".", 0x2C: "/", 0x29: ";", 0x27: "'",
            0x21: "[", 0x1E: "]", 0x2A: "\\", 0x1B: "-", 0x18: "=", 0x32: "`"
        ]
        return map[keyCode] ?? "Key(\(keyCode))"
    }
}
