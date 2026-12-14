import Foundation

public struct SecretMatch: Equatable, Sendable {
    public let kind: SecretKind
    public let redactedPreview: String

    public init(kind: SecretKind, redactedPreview: String) {
        self.kind = kind
        self.redactedPreview = redactedPreview
    }
}

public enum SecretDetector {
    private static let privateKeyRegex = try! NSRegularExpression(
        pattern: #"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----"#
    )
    private static let jwtRegex = try! NSRegularExpression(
        pattern: #"\beyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\b"#
    )
    private static let apiKeyPatterns: [NSRegularExpression] = [
        try! NSRegularExpression(pattern: #"\bsk-(?:proj-|ant-|live_|test_)?[A-Za-z0-9_-]{20,}\b"#),
        try! NSRegularExpression(pattern: #"\brk_(?:live|test)_[A-Za-z0-9]{20,}\b"#),
        try! NSRegularExpression(pattern: #"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b"#),
        try! NSRegularExpression(pattern: #"\b(?:gh[pousr]_[A-Za-z0-9_]{24,}|github_pat_[A-Za-z0-9_]{24,})\b"#),
        try! NSRegularExpression(pattern: #"\bxox[baprs]-[0-9A-Za-z-]{20,}\b"#),
        try! NSRegularExpression(pattern: #"\bAIza[0-9A-Za-z_-]{35}\b"#)
    ]
    private static let bearerRegex = try! NSRegularExpression(
        pattern: #"^\s*(?:Authorization:\s*)?Bearer\s+[A-Za-z0-9._~+/-]{20,}=*\s*$"#,
        options: [.caseInsensitive]
    )
    private static let assignmentRegex = try! NSRegularExpression(
        pattern: #"\b(?:api[_-]?key|api[_-]?secret|client[_-]?secret|access[_-]?token|auth[_-]?token|password|passwd|secret[_-]?key)\s*[:=]\s*["']?([^\s"']{12,})["']?"#,
        options: [.caseInsensitive]
    )
    private static let creditCardCandidateRegex = try! NSRegularExpression(
        pattern: #"(?<![A-Za-z0-9])(?:\d[ -]?){12,18}\d(?![A-Za-z0-9])"#
    )

    public static func detect(_ text: String) -> SecretMatch? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 20_000 else { return nil }
        let nsRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)

        if privateKeyRegex.firstMatch(in: trimmed, range: nsRange) != nil {
            return SecretMatch(kind: .privateKey, redactedPreview: redact(trimmed, kind: .privateKey))
        }

        if jwtRegex.firstMatch(in: trimmed, range: nsRange) != nil {
            return SecretMatch(kind: .jwt, redactedPreview: redact(trimmed, kind: .jwt))
        }

        for regex in apiKeyPatterns {
            if regex.firstMatch(in: trimmed, range: nsRange) != nil {
                return SecretMatch(kind: .apiKey, redactedPreview: redact(trimmed, kind: .apiKey))
            }
        }

        if bearerRegex.firstMatch(in: trimmed, range: nsRange) != nil {
            return SecretMatch(kind: .bearerToken, redactedPreview: redact(trimmed, kind: .bearerToken))
        }

        if assignmentRegex.firstMatch(in: trimmed, range: nsRange) != nil {
            return SecretMatch(kind: .genericSecret, redactedPreview: redact(trimmed, kind: .genericSecret))
        }

        // Check credit card only for compact strings (avoids false positives in huge logs)
        if trimmed.count <= 64 {
            let matches = creditCardCandidateRegex.matches(in: trimmed, range: nsRange)
            for match in matches {
                if let range = Range(match.range, in: trimmed) {
                    let candidate = String(trimmed[range])
                    let digits = candidate.filter(\.isNumber)
                    if (13...19).contains(digits.count), passesLuhn(digits) {
                        return SecretMatch(kind: .creditCard, redactedPreview: redact(digits, kind: .creditCard))
                    }
                }
            }
        }

        return nil
    }

    public static func redact(_ text: String, kind: SecretKind) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .privateKey:
            if let firstLine = trimmed.components(separatedBy: .newlines).first {
                return "\(firstLine) ••••••••"
            }
            return "-----BEGIN PRIVATE KEY----- ••••••••"

        case .creditCard:
            let digits = trimmed.filter(\.isNumber)
            let last4 = digits.suffix(4)
            return "•••• •••• •••• \(last4)"

        case .jwt:
            let suffix = trimmed.count >= 8 ? String(trimmed.suffix(4)) : ""
            return "eyJ••••••••\(suffix)"

        case .bearerToken:
            let suffix = trimmed.count >= 12 ? String(trimmed.suffix(4)) : ""
            return "Bearer ••••••••\(suffix)"

        case .apiKey, .genericSecret:
            if trimmed.count < 14 || trimmed.contains("\n") {
                return "••••••••••••"
            }
            let prefixLen = min(6, max(3, trimmed.count / 5))
            let prefix = String(trimmed.prefix(prefixLen))
            let suffix = String(trimmed.suffix(4))
            return "\(prefix)••••••••\(suffix)"
        }
    }

    public static func passesLuhn(_ digits: String) -> Bool {
        guard !digits.isEmpty, digits.allSatisfy(\.isNumber) else { return false }
        // Reject trivial all-zeros
        if digits.allSatisfy({ $0 == "0" }) { return false }

        var sum = 0
        let reversed = digits.reversed().compactMap { Int(String($0)) }
        for (index, digit) in reversed.enumerated() {
            if index % 2 == 1 {
                let doubled = digit * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += digit
            }
        }
        return sum % 10 == 0
    }
}
