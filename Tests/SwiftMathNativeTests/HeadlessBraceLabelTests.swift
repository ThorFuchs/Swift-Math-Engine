import XCTest
import CoreGraphics
import SwiftMathNative
import SwiftMathModel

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
    func testBraceLabelsDrawWithTheOneOpenTypeLayout() throws {
        let engine = HeadlessEngine()
        let cases = [#"\overbrace{x}^{n}"#, #"\underbrace{x}_{n}"#,
                     #"\overbracket{x}^{n}"#, #"\underbracket{x}_{n}"#,
                     #"\overbrace{x}^{abcdefgh}"#, #"\underbrace{x+y}_{n}"#]
        for source in cases {
            for backend in [HeadlessBackend.openType, .ibmPlex] {
                let output = try engine.render(.init(tex: source, mode: .display, output: .pdf(backend)))
                XCTAssertEqual(output.layoutProfile, .openTypeSharedText, source)
                XCTAssertEqual(output.sourceDocument.text, source)
                let provider = try XCTUnwrap(CGDataProvider(data: output.data as CFData))
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(provider)).numberOfPages, 1)
            }
        }
    }
}
