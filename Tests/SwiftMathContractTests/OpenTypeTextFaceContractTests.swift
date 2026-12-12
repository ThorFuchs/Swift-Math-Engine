import XCTest
import SwiftMathModel

final class OpenTypeTextFaceContractTests: XCTestCase {
    func testCandidateFacesAreDistinctAndNotTheFrozenMathFace() throws {
        let faces = try OpenTypeTextFace.allCases.map { try $0.resource() }
        XCTAssertEqual(faces.count, 16)
        XCTAssertEqual(Set(faces.map(\.id)).count, 16)
        XCTAssertEqual(Set(faces.map(\.binarySHA256)).count, 16)
        XCTAssertEqual(Set(faces.map(\.postScriptName)).count, 16)
        for math in [OpenTypeMathFace.stixTwo, .ibmPlex] {
            XCTAssertEqual(math.textFaces.count, 12)
            XCTAssertEqual(math.textFaces.filter { $0.family == .roman }.count, 4)
        }
        XCTAssertFalse(faces.contains(try OpenTypeMathFace.ibmPlex.font()))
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
        XCTAssertEqual(try OpenTypeTextFace.selecting(.init(), math: .ibmPlex), .serifRegular)
        XCTAssertEqual(try OpenTypeTextFace.selecting(.init(family: .roman, weight: .bold, shape: .italic), math: .ibmPlex), .serifBoldItalic)
        XCTAssertEqual(try OpenTypeTextFace.selecting(.init(family: .sans), math: .ibmPlex), .sansRegular)
        XCTAssertEqual(try OpenTypeTextFace.serifItalic.resource().id.rawValue, "ibm-plex-serif/3.006/italic")
        for face in OpenTypeMathFace.stixTwo.textFaces { XCTAssertEqual(try OpenTypeTextFace.selecting(.init(family: face.family,
            weight: face.fileName.contains("Bold") ? .bold : nil, shape: face.fileName.contains("Italic") ? .italic : nil)), face) }
    }
}
