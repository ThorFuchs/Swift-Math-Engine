import XCTest
import CoreGraphics
import SwiftMathNative
import SwiftMathModel
import SwiftMathOpenTypeResources

final class HeadlessStructuralMathTests: XCTestCase {
    func testExplicitStructuralMathUsesOnePublicRoute() throws {
        let engine = HeadlessEngine()
        for (index, source) in [#"\hat{x}"#, #"\binom{n}{k}"#,
                                #"\begin{pmatrix}a&b\\c&d\end{pmatrix}"#,
                                #"\left\{x\middle|x>0\right\}"#].enumerated() {
            let result = try engine.render(.init(source: source, mode: .display,
                output: .pdf(.openType), openTypeMathSelection: .structural))
            XCTAssertEqual(result.layoutProfile, .openTypeW25V5)
            XCTAssertEqual(result.backend, .openType)
            XCTAssertEqual(result.sourceDocument.text, source)
            XCTAssertEqual(result.registry, try W24Contract.sourceRegistry)
            XCTAssertEqual(result.fontResources.first?.binarySHA256.hex,
                           "3a5f3f26f40d5698b3c62dd085d48d6663696a3f80825aab8b553d5097518e8c")
            let provider = try XCTUnwrap(CGDataProvider(data: result.data as CFData))
            XCTAssertGreaterThan(try XCTUnwrap(CGPDFDocument(provider)).numberOfPages, 0)
            if let directory = ProcessInfo.processInfo.environment["RHOE_HEADLESS_STRUCTURAL_EVIDENCE_DIR"] {
                try result.data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("case-\(index).pdf"), options: .withoutOverwriting)
            }
        }
        XCTAssertThrowsError(try engine.render(.init(source: #"\binom{n}{k}"#,
            mode: .display, output: .pdf(.openType)))) { error in
            XCTAssertEqual((error as? HeadlessFailure)?.stage, .layout)
        }
        XCTAssertThrowsError(try engine.render(.init(source: #"\widehat{x+y+z}"#,
            mode: .display, output: .pdf(.openType), openTypeMathSelection: .structural))) { error in
            XCTAssertEqual((error as? HeadlessFailure)?.stage, .layout)
        }
    }

    func testStructuralSelectionDoesNotSilentlyChangeOtherRoutesOrFallback() throws {
        let engine = HeadlessEngine()
        for request in [HeadlessRequest(source: "x", output: .pdf(.kaTeXFonts), openTypeMathSelection: .structural),
                        HeadlessRequest(source: "x", output: .presentationMathML, openTypeMathSelection: .structural),
                        HeadlessRequest(source: "x", input: .macroBuiltinsV1, output: .pdf(.openType), openTypeMathSelection: .structural)] {
            XCTAssertThrowsError(try engine.render(request)) { error in
                XCTAssertEqual((error as? HeadlessFailure)?.stage, .request)
            }
        }
        let supplied = HeadlessEngine(openTypeResources: .supplied(.init(math: nil)))
        XCTAssertThrowsError(try supplied.render(.init(source: "x", output: .pdf(.openType),
            openTypeMathSelection: .structural))) { error in
            XCTAssertEqual((error as? HeadlessFailure)?.stage, .resources)
        }
        let exact = try OpenTypeMathResources.stixW26DotlessData()
        let owner = HeadlessEngine(openTypeResources: .supplied(.init(math: exact)))
        let result = try owner.render(.init(source: "x", output: .pdf(.openType), openTypeMathSelection: .structural))
        XCTAssertEqual(result.layoutProfile, .openTypeW25V5)
    }
}
