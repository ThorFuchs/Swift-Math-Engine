import XCTest
import RhoeMathModel

final class OpenTypeTextFaceContractTests: XCTestCase {
    func testCandidateFacesAreDistinctAndNotTheFrozenMathFace() throws {
        let faces = try OpenTypeTextFace.stixFaces.map { try $0.resource() }
        XCTAssertEqual(faces.count, 4)
        XCTAssertEqual(Set(faces.map(\.id)).count, 4)
        XCTAssertEqual(Set(faces.map(\.binarySHA256)).count, 4)
        XCTAssertTrue(faces.allSatisfy { $0.unitsPerEm == 1000 && $0.faceIndex == 0 })
        XCTAssertFalse(faces.contains(try OpenTypeMathContract.stixFont()))
        XCTAssertEqual(OpenTypeTextFace.regular.upstreamGitBlob, "630bf714c11899702dae297fb320b1c97484f3c3")
    }
    func testSharedTextFamilyClosureRequiresExactFaces() throws {
        let identity = try OpenTypeW26DotlessContract.resources
        let faces = try OpenTypeTextFace.allCases.map { try $0.resource() }
        XCTAssertEqual(faces.count, 8)
        XCTAssertEqual(Set(faces.map(\.id)).count, 8)
        XCTAssertEqual(try OpenTypeTextFace.sansItalic.resource().binarySHA256.hex, "3931dd81faed86ba021bb2bbdc36f5bed9a38d6b4f4077aca59b265aa1b02083")
        let closure = try FontClosure(resolution: .openTypeSharedTextFamilies(identity, styledDigits: false), fonts: [identity.font] + faces)
        XCTAssertEqual(closure.fonts.count, 9)
        XCTAssertThrowsError(try FontClosure(resolution: .openTypeSharedTextFamilies(identity, styledDigits: false), fonts: [identity.font] + faces.dropLast()))
    }

}
