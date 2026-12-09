import Foundation
import XCTest
import SwiftMathModel
import SwiftMathFontData

final class FontStyleRawDataTests: XCTestCase {
    func testAll2038RawTuplesMatchIndependentPinnedObservationsWithoutActivatingFaces() throws {
        struct Reference: Decodable { let faces: [Face]; let observations: [Observation] }
        struct Face: Decodable { let face: String; let rawMetricFamily: Bool }
        struct Observation: Decodable { let face: String; let scalar: UInt32; let raw: [Double]? }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let reference = try JSONDecoder().decode(Reference.self, from: Data(contentsOf: root.appendingPathComponent(
            "Coordination/W01/Outbox/C/C08/Reference/font-planes.json")))
        XCTAssertEqual(reference.faces.count, 20)
        XCTAssertEqual(reference.faces.filter(\.rawMetricFamily).count, 18)
        XCTAssertEqual(KaTeXFace.allCases.count, 20)
        var count = 0
        for row in reference.observations {
            guard let expected = row.raw else { continue }
            let face = try XCTUnwrap(KaTeXFace(rawValue: row.face))
            let actual = try XCTUnwrap(KaTeXMetrics.character(row.scalar, face: face))
            XCTAssertEqual([actual.depth,actual.height,actual.italic,actual.skew,actual.advance],expected)
            count += 1
        }
        XCTAssertEqual(count, 2038)
        XCTAssertNil(KaTeXMetrics.character(65, face: .frakturBold))
        XCTAssertNil(KaTeXMetrics.character(65, face: .caligraphicBold))
        XCTAssertEqual(KaTeXPreparationContext.legacy.faces.count, 6)
        XCTAssertEqual(KaTeXPreparationContext.symbolsAll.faces.count, 8)
        XCTAssertTrue(KaTeXMetrics.preparationScalars(face: .mainBold).isEmpty)
        XCTAssertEqual(KaTeXMetrics.preparationGap(scalar: 176, face: .main, context: .symbolsAll),
            "Unresolved pinned degree: raw TeX advance 0.75em differs from exact Main-Regular native hmtx 0.5em")
    }
}
