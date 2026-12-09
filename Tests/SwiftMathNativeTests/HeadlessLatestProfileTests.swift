import CoreGraphics
import Foundation
import XCTest
import SwiftMathNative

/// The single public profile: every internal route in a fixed order, the
/// standard grammar first.
final class HeadlessLatestProfileTests: XCTestCase {
    func testStandardSourceTakesTheStandardRoute() throws {
        let engine = HeadlessEngine()
        let tex = #"x^2+\frac{1}{\sqrt{x}}"#
        let latest = try engine.render(HeadlessRequest(tex: tex, mode: .display, output: .presentationMathML))
        let standard = try engine.render(HeadlessRequest(source: tex, input: .math, mode: .display, output: .presentationMathML))
        XCTAssertEqual(latest.mediaType, "application/mathml+xml")
        XCTAssertEqual(latest.data, standard.data)
        XCTAssertEqual(latest.compilerProducer, standard.compilerProducer)
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let pdf = try engine.render(HeadlessRequest(tex: tex, output: .pdf(backend)))
            XCTAssertNotNil(pdf.nativePDF)
            XCTAssertNotNil(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: pdf.data as CFData))))
        }
    }

    func testRejectedStandardSourceFallsBackToTheSharedRoute() throws {
        let engine = HeadlessEngine()
        let tex = #"\def\f{\neq}x\f y"#
        XCTAssertThrowsError(try engine.render(HeadlessRequest(source: tex, input: .math, output: .presentationMathML))) { error in
            XCTAssertEqual((error as? HeadlessFailure)?.stage, .source, "fixture no longer exercises the fallback")
        }
        let latest = try engine.render(HeadlessRequest(tex: tex, output: .presentationMathML))
        let shared = try engine.render(HeadlessRequest(source: tex, input: .sharedV15, output: .presentationMathML))
        XCTAssertEqual(latest.data, shared.data)
        XCTAssertEqual(latest.compilerProducer, shared.compilerProducer)
        XCTAssertTrue(String(decoding: latest.data, as: UTF8.self).contains("≠"))
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let pdf = try engine.render(HeadlessRequest(tex: tex, output: .pdf(backend)))
            XCTAssertNotNil(pdf.nativePDF)
        }
    }

    func testTextOnlySourceFallsBackToTheTextRoutes() throws {
        let engine = HeadlessEngine()
        let tex = #"\text{\'{a}}"#
        XCTAssertThrowsError(try engine.render(HeadlessRequest(source: tex, input: .math, output: .presentationMathML)))
        XCTAssertThrowsError(try engine.render(HeadlessRequest(source: tex, input: .sharedV15, output: .presentationMathML)))
        let mathML = try engine.render(HeadlessRequest(tex: tex, output: .presentationMathML))
        XCTAssertTrue(String(decoding: mathML.data, as: UTF8.self).contains("<mover"))
        // V4 text has no KaTeX-font layout, so that backend reaches the V3 text route.
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let pdf = try engine.render(HeadlessRequest(tex: tex, output: .pdf(backend)))
            XCTAssertNotNil(pdf.nativePDF, "\(backend)")
        }
    }

    func testMathMLExportFailureFallsBackToTheNextRoute() throws {
        let engine = HeadlessEngine()
        let tex = #"\begin{array}{lc}a&b\\[2pt]c&d\end{array}"#
        XCTAssertThrowsError(try engine.render(HeadlessRequest(source: tex, input: .math, mode: .display, output: .presentationMathML))) { error in
            XCTAssertEqual((error as? HeadlessFailure)?.stage, .mathML, "fixture no longer exercises the export fallback")
        }
        let latest = try engine.render(HeadlessRequest(tex: tex, mode: .display, output: .presentationMathML))
        XCTAssertTrue(String(decoding: latest.data, as: UTF8.self).contains("<mtable"))
    }

    func testSourceRejectedByBothRoutesReportsBoth() {
        XCTAssertThrowsError(try HeadlessEngine().render(HeadlessRequest(tex: #"\frac{"#, output: .presentationMathML))) { error in
            guard let failure = error as? HeadlessFailure else { return XCTFail("unexpected error \(error)") }
            XCTAssertEqual(failure.stage, .source)
            XCTAssertFalse(failure.diagnostics.isEmpty)
        }
    }

    func testRequestFailuresDoNotFallBack() {
        XCTAssertThrowsError(try HeadlessEngine().render(HeadlessRequest(tex: "x", output: .pdf(.openType), pointSize: 0))) { error in
            XCTAssertEqual((error as? HeadlessFailure)?.stage, .request)
        }
    }
}
