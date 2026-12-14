import Foundation

public enum FuzzySearch {
    public static func filter(
        items: [ClipItem],
        query: String,
        category: CategoryFilter
    ) -> [ClipItem] {
        let categoryFiltered = items.filter { category.matches($0) }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return categoryFiltered.sorted { $0.lastCopiedAt > $1.lastCopiedAt }
        }

        let tokens = trimmed
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
        guard !tokens.isEmpty else {
            return categoryFiltered.sorted { $0.lastCopiedAt > $1.lastCopiedAt }
        }

        var scored: [(item: ClipItem, score: Int)] = []
        scored.reserveCapacity(categoryFiltered.count)

        for item in categoryFiltered {
            let haystack = searchableText(for: item)
            var totalScore = 0
            var allMatched = true

            for token in tokens {
                if let tokenScore = score(token: token, in: haystack) {
                    totalScore += tokenScore
                } else {
                    allMatched = false
                    break
                }
            }

            if allMatched {
                if item.isPinned { totalScore += 15 }
                scored.append((item, totalScore))
            }
        }

        scored.sort {
            if $0.score != $1.score {
                return $0.score > $1.score
            }
            return $0.item.lastCopiedAt > $1.item.lastCopiedAt
        }
        return scored.map(\.item)
    }

    public static func searchableText(for item: ClipItem) -> String {
        var parts: [String] = []
        if !item.isMasked, let plain = item.plainText {
            parts.append(plain)
        } else {
            parts.append(item.previewText)
        }
        if let ocr = item.ocrText, !ocr.isEmpty {
            parts.append(ocr)
        }
        if let url = item.urlString {
            parts.append(url)
        }
        if let hex = item.colorHex {
            parts.append(hex)
        }
        if !item.filePaths.isEmpty {
            parts.append(item.filePaths.joined(separator: " "))
        }
        if let appName = item.sourceAppName {
            parts.append(appName)
        }
        if let secretKind = item.secretKind {
            parts.append(secretKind.displayName)
        }
        return parts.joined(separator: "\n").lowercased()
    }

    public static func score(token: String, in haystack: String) -> Int? {
        if let range = haystack.range(of: token) {
            var bonus = 120
            if range.lowerBound == haystack.startIndex {
                bonus += 40
            } else {
                let prevIndex = haystack.index(before: range.lowerBound)
                let prevChar = haystack[prevIndex]
                if prevChar.isWhitespace || prevChar == "/" || prevChar == "." || prevChar == "_" || prevChar == "-" {
                    bonus += 25
                }
            }
            return bonus
        }

        // Subsequence fuzzy match (limit to reasonable length for performance)
        let boundedHaystack = haystack.count > 1200 ? String(haystack.prefix(1200)) : haystack
        let needleChars = Array(token)
        var needleIdx = 0
        var score = 0
        var consecutive = 0

        for ch in boundedHaystack {
            if ch == needleChars[needleIdx] {
                consecutive += 1
                score += 10 + (consecutive * 4)
                needleIdx += 1
                if needleIdx == needleChars.count {
                    return score
                }
            } else {
                consecutive = 0
            }
        }
        return nil
    }
}
