import XCTest
import RhoeMathFontData

final class FontDataPreflightTests: XCTestCase {
    func testEmptySFNTIsRejected() {
        XCTAssertThrowsError(try SFNTIdentity(bytes: []))
    }
}
