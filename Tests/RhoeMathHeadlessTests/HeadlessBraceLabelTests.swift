import XCTest
import CoreGraphics
import RhoeMathHeadless
import RhoeMathModel

final class HeadlessBraceLabelTests: XCTestCase {
    func testSharedSourceAlsoProducesCompatibilityPDFAndMathML() throws {
        let engine = HeadlessEngine()
        for source in [#"\overbrace{x}^{n}"#, #"\underbrace{x}_{n}"#,
                       #"\overbracket{x}^{n}"#, #"\underbracket{x}_{n}"#] {
            let pdf = try engine.render(.init(source: source, mode: .display, output: .pdf(.kaTeXFonts)))
            let provider = try XCTUnwrap(CGDataProvider(data: pdf.data as CFData))
            XCTAssertEqual(try XCTUnwrap(CGPDFDocument(provider)).numberOfPages, 1)
            let math = try engine.render(.init(source: source, mode: .display, output: .presentationMathML))
            let markup = String(decoding: math.data, as: UTF8.self)
            XCTAssertTrue(markup.contains("<mover") || markup.contains("<munder"), source)
            XCTAssertEqual(math.sourceDocument.text, source)
        }
    }
    func testExplicitBraceLabelsKeepOldProfileFrozen() throws {
        let engine = HeadlessEngine()
        let cases = [#"\overbrace{x}^{n}"#, #"\underbrace{x}_{n}"#,
                     #"\overbracket{x}^{n}"#, #"\underbracket{x}_{n}"#,
                     #"\overbrace{x}^{abcdefgh}"#, #"\underbrace{x+y}_{n}"#]
        for (index, source) in cases.enumerated() {
            XCTAssertThrowsError(try engine.render(.init(source: source, mode: .display,
                output: .pdf(.openType), openTypeMathSelection: .structural))) { error in
                XCTAssertEqual((error as? HeadlessFailure)?.stage, .layout, source)
            }
            let output = try engine.render(.init(source: source, mode: .display,
                output: .pdf(.openType), openTypeMathSelection: .braceLabels))
            XCTAssertEqual(output.layoutProfile, .openTypeRC1BraceLabelsV1)
            XCTAssertEqual(output.sourceDocument.text, source)
            XCTAssertEqual(output.fontResources.first?.binarySHA256.hex,
                "3a5f3f26f40d5698b3c62dd085d48d6663696a3f80825aab8b553d5097518e8c")
            let provider = try XCTUnwrap(CGDataProvider(data: output.data as CFData))
            XCTAssertEqual(try XCTUnwrap(CGPDFDocument(provider)).numberOfPages, 1)
            if let path = ProcessInfo.processInfo.environment["RHOE_BRACE_LABEL_ARTIFACTS"] {
                try output.data.write(to: URL(fileURLWithPath:path).appendingPathComponent("case-\(index)-opentype.pdf"), options:.withoutOverwriting)
            }
        }
        let control = try engine.render(.init(source: "x_i^2", output: .pdf(.openType), openTypeMathSelection: .braceLabels))
        XCTAssertEqual(control.layoutProfile, .openTypeRC1BraceLabelsV1)
    }
}
