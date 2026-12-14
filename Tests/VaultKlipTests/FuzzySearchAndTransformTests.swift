import XCTest
@testable import VaultKlipCore

final class FuzzySearchAndTransformTests: XCTestCase {
    func testFuzzySearchAndCategoryFilter() {
        let items = [
            ClipItem(kind: .text, plainText: "Swift Package Manager", previewText: "Swift Package Manager", sourceAppName: "Xcode", contentHash: "1"),
            ClipItem(kind: .image, previewText: "Image", ocrText: "Quarterly Revenue Report", sourceAppName: "Preview", contentHash: "2"),
            ClipItem(kind: .color, plainText: "#10B981", previewText: "#10B981", colorHex: "#10B981", contentHash: "3", isPinned: true)
        ]

        let ocrMatch = FuzzySearch.filter(items: items, query: "revenue", category: .all)
        XCTAssertEqual(ocrMatch.count, 1)
        XCTAssertEqual(ocrMatch.first?.kind, .image)

        let pinnedOnly = FuzzySearch.filter(items: items, query: "", category: .pinned)
        XCTAssertEqual(pinnedOnly.count, 1)
        XCTAssertEqual(pinnedOnly.first?.colorHex, "#10B981")

        let fuzzy = FuzzySearch.filter(items: items, query: "swpkg", category: .text)
        XCTAssertEqual(fuzzy.count, 1)
    }

    func testTextTransformers() {
        XCTAssertEqual(TextTransform.trimWhitespace.apply("  hello \n "), "hello")
        XCTAssertEqual(TextTransform.uppercase.apply("hello"), "HELLO")
        XCTAssertEqual(TextTransform.lowercase.apply("HELLO"), "hello")
        XCTAssertEqual(TextTransform.minifyJSON.apply("{\n  \"b\": 1,\n  \"a\": 2\n}"), "{\"a\":2,\"b\":1}")
        XCTAssertNil(TextTransform.prettyPrintJSON.apply("not json"))

        let encoded = TextTransform.base64Encode.apply("vaultklip")
        XCTAssertEqual(encoded, "dmF1bHRrbGlw")
        XCTAssertEqual(TextTransform.base64Decode.apply(encoded!), "vaultklip")
    }
}
