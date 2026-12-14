import XCTest
@testable import VaultKlipCore

final class SecretDetectorTests: XCTestCase {
    func testDetectsAPIKeys() {
        let openAI = "sk-proj-abc1234567890XYZabcdef123456"
        let match = SecretDetector.detect(openAI)
        XCTAssertEqual(match?.kind, .apiKey)
        XCTAssertFalse(match?.redactedPreview.contains("XYZabcdef") ?? true)

        let aws = "AKIAIOSFODNN7EXAMPLE"
        XCTAssertEqual(SecretDetector.detect(aws)?.kind, .apiKey)

        let github = "ghp_1234567890abcdefghijklmnopqrstuvwxyz"
        XCTAssertEqual(SecretDetector.detect(github)?.kind, .apiKey)
    }

    func testDetectsJWT() {
        let jwt = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIiwibmFtZSI6IkpvaG4ifQ.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"
        let match = SecretDetector.detect(jwt)
        XCTAssertEqual(match?.kind, .jwt)
        XCTAssertTrue(match?.redactedPreview.hasPrefix("eyJ") ?? false)
    }

    func testDetectsPrivateKey() {
        let pem = """
        -----BEGIN RSA PRIVATE KEY-----
        MIIEowIBAAKCAQEA1234567890
        -----END RSA PRIVATE KEY-----
        """
        XCTAssertEqual(SecretDetector.detect(pem)?.kind, .privateKey)
    }

    func testDetectsBearerToken() {
        let header = "Authorization: Bearer abcdef1234567890abcdef1234567890"
        XCTAssertEqual(SecretDetector.detect(header)?.kind, .bearerToken)
    }

    func testDetectsLuhnValidCreditCardAndRejectsInvalid() {
        let validVisa = "4532 0151 1283 0366"
        let match = SecretDetector.detect(validVisa)
        XCTAssertEqual(match?.kind, .creditCard)
        XCTAssertEqual(match?.redactedPreview, "•••• •••• •••• 0366")

        let invalidCard = "4532 0151 1283 0367"
        XCTAssertNil(SecretDetector.detect(invalidCard))
    }

    func testNoFalsePositivesOnNormalTextAndUUIDs() {
        XCTAssertNil(SecretDetector.detect("Hello world, this is a regular clipboard note."))
        XCTAssertNil(SecretDetector.detect("550e8400-e29b-41d4-a716-446655440000"))
        XCTAssertNil(SecretDetector.detect("https://github.com/apple/swift-package-manager"))
        XCTAssertNil(SecretDetector.detect("0000 0000 0000 0000"))
    }
}
