import XCTest
import CoreGraphics
import SwiftMathNative
import SwiftMathModel
import SwiftMathOpenTypeResources

final class HeadlessStructuralMathTests: XCTestCase {
    /// Generalized fractions, tables, stretchy delimiters and wide accents draw
    /// with the one OpenType layout (ADR 0001, phase B).
    func testStructuralMathUsesTheOneOpenTypeLayout() throws {
        let engine = HeadlessEngine()
        for source in [#"\hat{x}"#, #"\binom{n}{k}"#, #"\begin{pmatrix}a&b\\c&d\end{pmatrix}"#,
                       #"\left\{x\middle|x>0\right\}"#, #"\widehat{x+y+z}"#, #"\substack{a\\b}"#] {
            let result = try engine.render(.init(tex: source, mode: .display, output: .pdf(.openType)))
            XCTAssertEqual(result.layoutProfile, .openTypeSharedText)
            XCTAssertEqual(result.backend, .openType)
            XCTAssertEqual(result.sourceDocument.text, source)
            XCTAssertEqual(result.registry, try W24Contract.sourceRegistry)
            XCTAssertEqual(result.fontResources.first?.binarySHA256.hex,
                           "3a5f3f26f40d5698b3c62dd085d48d6663696a3f80825aab8b553d5097518e8c")
            let provider = try XCTUnwrap(CGDataProvider(data: result.data as CFData))
            XCTAssertGreaterThan(try XCTUnwrap(CGPDFDocument(provider)).numberOfPages, 0)
        }
    }

    func testMissingSuppliedMathFontIsAResourceFailure() throws {
        let supplied = HeadlessEngine(openTypeResources: .supplied(.init(math: nil)))
        XCTAssertThrowsError(try supplied.render(.init(tex: "x", output: .pdf(.openType)))) { error in
            XCTAssertEqual((error as? HeadlessFailure)?.stage, .resources)
        }
    }
}
