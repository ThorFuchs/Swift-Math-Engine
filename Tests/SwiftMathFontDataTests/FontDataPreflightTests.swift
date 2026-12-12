import XCTest
import SwiftMathFontData

final class FontDataPreflightTests: XCTestCase {
    func testEmptySFNTIsRejected() {
        XCTAssertThrowsError(try SFNTIdentity(bytes: []))
    }
}
