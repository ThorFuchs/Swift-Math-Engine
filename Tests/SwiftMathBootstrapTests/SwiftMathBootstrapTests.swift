import XCTest
import SwiftMathBootstrap

final class SwiftMathBootstrapTests: XCTestCase {
    func testFixtureMatchAndChangedByte() throws {
        let expected = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        XCTAssertTrue(try FixtureIntegrity.matches(bytes: [0x61, 0x62, 0x63], expectedSHA256Hex: expected))
        XCTAssertFalse(try FixtureIntegrity.matches(bytes: [0x61, 0x62, 0x64], expectedSHA256Hex: expected))
    }

    func testMalformedDigestsAreRejected() throws {
        for value in ["", String(repeating: "0", count: 63), String(repeating: "0", count: 65), String(repeating: "g", count: 64), String(repeating: "A", count: 64), String(repeating: "é", count: 64), String(repeating: "0", count: 63) + "\n"] {
            XCTAssertThrowsError(try FixtureIntegrity.matches(bytes: [], expectedSHA256Hex: value)) { error in
                XCTAssertEqual(error as? FixtureIntegrity.Error, .malformedExpectedSHA256Hex)
            }
        }
        XCTAssertTrue(try FixtureIntegrity.matches(bytes: [], expectedSHA256Hex: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"))
    }
}
