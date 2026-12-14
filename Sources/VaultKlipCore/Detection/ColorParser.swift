import Foundation

public enum ColorParser {
    private static let hexRegex = try! NSRegularExpression(
        pattern: #"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$"#
    )
    private static let rgbRegex = try! NSRegularExpression(
        pattern: #"^rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})(?:\s*,\s*([01](?:\.\d+)?|\.\d+))?\s*\)$"#,
        options: [.caseInsensitive]
    )
    private static let hslRegex = try! NSRegularExpression(
        pattern: #"^hsla?\(\s*(\d{1,3}(?:\.\d+)?)\s*,\s*(\d{1,3}(?:\.\d+)?)%\s*,\s*(\d{1,3}(?:\.\d+)?)%(?:\s*,\s*([01](?:\.\d+)?|\.\d+))?\s*\)$"#,
        options: [.caseInsensitive]
    )

    public static func parse(_ text: String) -> ParsedColor? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 64 else { return nil }
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)

        if let match = hexRegex.firstMatch(in: trimmed, range: range),
           let hexRange = Range(match.range(at: 1), in: trimmed) {
            return parseHex(String(trimmed[hexRange]))
        }

        if let match = rgbRegex.firstMatch(in: trimmed, range: range) {
            guard
                let rStr = extract(match, 1, in: trimmed), let rInt = Int(rStr), (0...255).contains(rInt),
                let gStr = extract(match, 2, in: trimmed), let gInt = Int(gStr), (0...255).contains(gInt),
                let bStr = extract(match, 3, in: trimmed), let bInt = Int(bStr), (0...255).contains(bInt)
            else { return nil }

            let alpha: Double
            if let aStr = extract(match, 4, in: trimmed), let aVal = Double(aStr) {
                guard (0.0...1.0).contains(aVal) else { return nil }
                alpha = aVal
            } else {
                alpha = 1.0
            }

            return buildColor(
                r: Double(rInt) / 255.0,
                g: Double(gInt) / 255.0,
                b: Double(bInt) / 255.0,
                a: alpha
            )
        }

        if let match = hslRegex.firstMatch(in: trimmed, range: range) {
            guard
                let hStr = extract(match, 1, in: trimmed), let hDeg = Double(hStr), (0.0...360.0).contains(hDeg),
                let sStr = extract(match, 2, in: trimmed), let sPct = Double(sStr), (0.0...100.0).contains(sPct),
                let lStr = extract(match, 3, in: trimmed), let lPct = Double(lStr), (0.0...100.0).contains(lPct)
            else { return nil }

            let alpha: Double
            if let aStr = extract(match, 4, in: trimmed), let aVal = Double(aStr) {
                guard (0.0...1.0).contains(aVal) else { return nil }
                alpha = aVal
            } else {
                alpha = 1.0
            }

            let (r, g, b) = hslToRGB(h: hDeg, s: sPct / 100.0, l: lPct / 100.0)
            return buildColor(r: r, g: g, b: b, a: alpha)
        }

        return nil
    }

    private static func parseHex(_ raw: String) -> ParsedColor? {
        let chars = Array(raw.uppercased())
        let r, g, b, a: UInt8
        switch chars.count {
        case 3:
            guard
                let rv = UInt8(String([chars[0], chars[0]]), radix: 16),
                let gv = UInt8(String([chars[1], chars[1]]), radix: 16),
                let bv = UInt8(String([chars[2], chars[2]]), radix: 16)
            else { return nil }
            r = rv; g = gv; b = bv; a = 255
        case 6:
            guard
                let rv = UInt8(String(chars[0...1]), radix: 16),
                let gv = UInt8(String(chars[2...3]), radix: 16),
                let bv = UInt8(String(chars[4...5]), radix: 16)
            else { return nil }
            r = rv; g = gv; b = bv; a = 255
        case 8:
            guard
                let rv = UInt8(String(chars[0...1]), radix: 16),
                let gv = UInt8(String(chars[2...3]), radix: 16),
                let bv = UInt8(String(chars[4...5]), radix: 16),
                let av = UInt8(String(chars[6...7]), radix: 16)
            else { return nil }
            r = rv; g = gv; b = bv; a = av
        default:
            return nil
        }

        return buildColor(
            r: Double(r) / 255.0,
            g: Double(g) / 255.0,
            b: Double(b) / 255.0,
            a: Double(a) / 255.0
        )
    }

    private static func buildColor(r: Double, g: Double, b: Double, a: Double) -> ParsedColor {
        let rInt = Int((r * 255.0).rounded())
        let gInt = Int((g * 255.0).rounded())
        let bInt = Int((b * 255.0).rounded())
        let aInt = Int((a * 255.0).rounded())

        let hex: String
        if aInt < 255 {
            hex = String(format: "#%02X%02X%02X%02X", rInt, gInt, bInt, aInt)
        } else {
            hex = String(format: "#%02X%02X%02X", rInt, gInt, bInt)
        }

        let rgbString: String
        if a < 0.999 {
            rgbString = String(format: "rgba(%d, %d, %d, %.2f)", rInt, gInt, bInt, a)
        } else {
            rgbString = "rgb(\(rInt), \(gInt), \(bInt))"
        }

        let (h, s, l) = rgbToHSL(r: r, g: g, b: b)
        let hslString: String
        if a < 0.999 {
            hslString = String(format: "hsla(%d, %d%%, %d%%, %.2f)", Int(h.rounded()), Int((s * 100).rounded()), Int((l * 100).rounded()), a)
        } else {
            hslString = "hsl(\(Int(h.rounded())), \(Int((s * 100).rounded()))%, \(Int((l * 100).rounded()))%)"
        }

        return ParsedColor(
            red: r,
            green: g,
            blue: b,
            alpha: a,
            hex: hex,
            rgbString: rgbString,
            hslString: hslString
        )
    }

    private static func hslToRGB(h: Double, s: Double, l: Double) -> (Double, Double, Double) {
        if s == 0 { return (l, l, l) }
        let q = l < 0.5 ? l * (1 + s) : l + s - l * s
        let p = 2 * l - q
        let hNorm = h.truncatingRemainder(dividingBy: 360.0) / 360.0
        func hueToRGB(_ tIn: Double) -> Double {
            var t = tIn
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1.0 / 6.0 { return p + (q - p) * 6 * t }
            if t < 1.0 / 2.0 { return q }
            if t < 2.0 / 3.0 { return p + (q - p) * (2.0 / 3.0 - t) * 6 }
            return p
        }
        return (hueToRGB(hNorm + 1.0 / 3.0), hueToRGB(hNorm), hueToRGB(hNorm - 1.0 / 3.0))
    }

    private static func rgbToHSL(r: Double, g: Double, b: Double) -> (Double, Double, Double) {
        let maxC = max(r, g, b)
        let minC = min(r, g, b)
        let l = (maxC + minC) / 2.0
        if maxC == minC {
            return (0, 0, l)
        }
        let d = maxC - minC
        let s = l > 0.5 ? d / (2.0 - maxC - minC) : d / (maxC + minC)
        var h: Double
        if maxC == r {
            h = (g - b) / d + (g < b ? 6 : 0)
        } else if maxC == g {
            h = (b - r) / d + 2
        } else {
            h = (r - g) / d + 4
        }
        h *= 60.0
        return (h, s, l)
    }

    private static func extract(_ match: NSTextCheckingResult, _ idx: Int, in str: String) -> String? {
        let nsRange = match.range(at: idx)
        guard nsRange.location != NSNotFound, let range = Range(nsRange, in: str) else { return nil }
        return String(str[range])
    }
}
