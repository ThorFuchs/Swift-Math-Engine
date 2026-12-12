import XCTest
import SwiftMathModel

final class HexColorTests: XCTestCase {
    func testOnlyASCIIHexDigitsAreColors() {
        XCTAssertEqual(RenderOptions.hexColor("#CC0000"), "#cc0000")
        XCTAssertEqual(RenderOptions.hexColor("#c00"), "#cc0000")
        XCTAssertNil(RenderOptions.hexColor("#ｃｃ0000")) // fullwidth letters
        XCTAssertNil(RenderOptions.hexColor("#１２３")) // fullwidth digits
        XCTAssertNil(RenderOptions.hexColor("cc0000"))
    }
}
