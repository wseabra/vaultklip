import XCTest
@testable import VaultKlipCore

final class ColorAndURLDetectorTests: XCTestCase {
    func testColorParser() {
        let hex6 = ColorParser.parse("#ff5733")
        XCTAssertEqual(hex6?.hex, "#FF5733")
        XCTAssertEqual(hex6?.rgbString, "rgb(255, 87, 51)")

        let hex3 = ColorParser.parse("#0af")
        XCTAssertEqual(hex3?.hex, "#00AAFF")

        let rgb = ColorParser.parse("rgb(16, 185, 129)")
        XCTAssertEqual(rgb?.hex, "#10B981")

        let hsl = ColorParser.parse("hsl(0, 100%, 50%)")
        XCTAssertEqual(hsl?.hex, "#FF0000")

        XCTAssertNil(ColorParser.parse("not a color"))
        XCTAssertNil(ColorParser.parse("rgb(300, 0, 0)"))
    }

    func testURLDetector() {
        XCTAssertEqual(URLDetector.detectSingleURL("https://apple.com/macos")?.host, "apple.com")
        XCTAssertEqual(URLDetector.detectSingleURL("  http://localhost:8080/health  ")?.host, "localhost")
        XCTAssertNil(URLDetector.detectSingleURL("ftp://example.com/file"))
        XCTAssertNil(URLDetector.detectSingleURL("hello world https://apple.com"))
        XCTAssertNil(URLDetector.detectSingleURL("just some text"))
    }
}
