import XCTest
import SwiftMathModel

final class TextAccentCommandTests: XCTestCase {
    func testPinnedTextAccentRegistrationAndCombiningMap() {
        XCTAssertEqual(TextAccentCommand.allCases.count, 13)
        XCTAssertEqual(Set(TextAccentCommand.allCases.map(\.rawValue)).count, 13)
        XCTAssertEqual(Set(TextAccentCommand.allCases.compactMap(\.combiningScalar)).count, 12)
        XCTAssertNil(TextAccentCommand.circled.combiningScalar)
        XCTAssertEqual(TextAccentCommand.acute.combiningScalar, 0x0301)
        XCTAssertEqual(TextAccentCommand.cedilla.combiningScalar, 0x0327)
        XCTAssertEqual(TextAccentCommand.diaeresis.presentationScalar, 0x00a8)
        XCTAssertEqual(TextAccentCommand.circled.presentationScalar, 0x25ef)
    }
}
