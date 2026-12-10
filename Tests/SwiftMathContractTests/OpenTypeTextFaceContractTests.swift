import XCTest
import SwiftMathModel

final class OpenTypeTextFaceContractTests: XCTestCase {
    func testCandidateFacesAreDistinctAndNotTheFrozenMathFace() throws {
        let faces = try OpenTypeTextFace.allCases.map { try $0.resource() }
        XCTAssertEqual(faces.count, 12)
        XCTAssertEqual(Set(faces.map(\.id)).count, 12)
        XCTAssertEqual(Set(faces.map(\.binarySHA256)).count, 12)
        XCTAssertEqual(Set(faces.map(\.postScriptName)).count, 12)
        XCTAssertTrue(faces.allSatisfy { $0.unitsPerEm == 1000 && $0.faceIndex == 0 })
        XCTAssertFalse(faces.contains(try OpenTypeMathContract.stixFont()))
        XCTAssertEqual(OpenTypeTextFace.regular.upstreamGitBlob, "630bf714c11899702dae297fb320b1c97484f3c3")
    }

    func testFamilyWeightAndShapeSelectExactlyOneFace() throws {
        XCTAssertEqual(try OpenTypeTextFace.selecting(.init()), .regular)
        XCTAssertEqual(try OpenTypeTextFace.selecting(.init(family: .roman, weight: .bold, shape: .italic)), .boldItalic)
        XCTAssertEqual(try OpenTypeTextFace.selecting(.init(family: .sans)), .sansRegular)
        XCTAssertEqual(try OpenTypeTextFace.selecting(.init(family: .sans, weight: .bold)), .sansBold)
        XCTAssertEqual(try OpenTypeTextFace.selecting(.init(family: .monospace, shape: .italic)), .monoItalic)
        XCTAssertEqual(try OpenTypeTextFace.selecting(.init(family: .monospace, weight: .bold, shape: .italic)), .monoBoldItalic)
        XCTAssertEqual(try OpenTypeTextFace.selecting(.init(family: .sans, weight: .medium, shape: .upright)), .sansRegular)
        XCTAssertThrowsError(try OpenTypeTextFace.selecting(.init(inheritedMathFont: .bold)))
        XCTAssertEqual(try OpenTypeTextFace.sansRegular.resource().id.rawValue, "ibm-plex-sans/3.006/regular")
        XCTAssertEqual(OpenTypeTextFace.monoBoldItalic.fileName, "IBMPlexMono-BoldItalic.otf")
        XCTAssertNil(OpenTypeTextFace.sansBold.upstreamGitBlob)
        for face in OpenTypeTextFace.allCases { XCTAssertEqual(try OpenTypeTextFace.selecting(.init(family: face.family,
            weight: face.fileName.contains("Bold") ? .bold : nil, shape: face.fileName.contains("Italic") ? .italic : nil)), face) }
    }
}
