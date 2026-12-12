import XCTest
import SwiftMathModel
import SwiftMathFontData

final class FeatureMetricTests: XCTestCase {
    func testFiniteAccentRoutesKeepPhysicalFacesSeparateFromRequestedAlphabet() throws {
        XCTAssertEqual(try KaTeXFeatureMetrics.accent(.hat,alphabet:.normal).face,.main)
        XCTAssertEqual(try KaTeXFeatureMetrics.accent(.hat,alphabet:.fraktur).face,.fraktur)
        XCTAssertEqual(try KaTeXFeatureMetrics.accent(.acute,alphabet:.fraktur).face,.main)
        XCTAssertEqual(try KaTeXFeatureMetrics.accent(.acute,alphabet:.textItalic).face,.mainItalic)
        XCTAssertEqual(try KaTeXFeatureMetrics.accent(.acute,alphabet:.boldSymbol).face,.mainBold)
        XCTAssertEqual(try KaTeXFeatureMetrics.accent(.acute,alphabet:.sansItalic).face,.sansSerifItalic)
        XCTAssertEqual(try KaTeXFeatureMetrics.accent(.dot,alphabet:.typewriter).face,.main)
        XCTAssertEqual(try KaTeXFeatureMetrics.accent(.hat,alphabet:.typewriter).face,.typewriter)
        XCTAssertThrowsError(try KaTeXFeatureMetrics.accent(.vec,alphabet:nil))
        XCTAssertTrue(KaTeXFeatureMetrics.scalars(face:.mathItalic).isEmpty)
    }
}
