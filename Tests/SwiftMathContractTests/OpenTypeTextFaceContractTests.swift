import XCTest
import SwiftMathModel

final class OpenTypeTextFaceContractTests: XCTestCase {
    func testCandidateFacesAreDistinctAndNotTheFrozenMathFace() throws {
        let faces = try OpenTypeTextFace.allCases.map { try $0.resource() }
        XCTAssertEqual(faces.count, 4)
        XCTAssertEqual(Set(faces.map(\.id)).count, 4)
        XCTAssertEqual(Set(faces.map(\.binarySHA256)).count, 4)
        XCTAssertTrue(faces.allSatisfy { $0.unitsPerEm == 1000 && $0.faceIndex == 0 })
        XCTAssertFalse(faces.contains(try OpenTypeMathContract.stixFont()))
        XCTAssertEqual(OpenTypeTextFace.regular.upstreamGitBlob, "630bf714c11899702dae297fb320b1c97484f3c3")
    }
}
