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
        let shared = try engine.render(HeadlessRequest(source: tex, input: .macroLatest, output: .presentationMathML))
        XCTAssertEqual(latest.data, shared.data)
        XCTAssertEqual(latest.compilerProducer, shared.compilerProducer)
        // The evolving grammar draws what the frozen sharedV15 draws.
        let frozen = try engine.render(HeadlessRequest(source: tex, input: .sharedV15, output: .presentationMathML))
        XCTAssertEqual(latest.data, frozen.data)
        XCTAssertNotEqual(latest.compilerProducer, frozen.compilerProducer)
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
        XCTAssertThrowsError(try engine.render(HeadlessRequest(source: tex, input: .macroLatest, output: .presentationMathML)))
        let mathML = try engine.render(HeadlessRequest(tex: tex, output: .presentationMathML))
        XCTAssertTrue(String(decoding: mathML.data, as: UTF8.self).contains("<mover"))
        // V4 text has no KaTeX-font layout, so that backend reaches the V3 text route.
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let pdf = try engine.render(HeadlessRequest(tex: tex, output: .pdf(backend)))
            XCTAssertNotNil(pdf.nativePDF, "\(backend)")
        }
    }

    // The standard route now exports row distances (WP1); before, latest fell
    // back to a shared macro route that printed "[2pt]" as cell text.
    func testRowDistanceStaysOnTheStandardRoute() throws {
        let engine = HeadlessEngine()
        let tex = #"\begin{array}{lc}a&b\\[2pt]c&d\end{array}"#
        let math = try engine.render(HeadlessRequest(source: tex, input: .math, mode: .display, output: .presentationMathML))
        let latest = try engine.render(HeadlessRequest(tex: tex, mode: .display, output: .presentationMathML))
        XCTAssertEqual(latest.data, math.data)
        XCTAssertTrue(String(decoding: latest.data, as: UTF8.self).contains(#"class="rhoe-w26-gap-rows""#))
    }

    // WP6: the established W24 OpenType layout has no generalized fractions or
    // tables; latest reaches them through the structural OpenType selection.
    func testOpenTypeMathFallsBackToTheStructuralLayout() throws {
        let engine = HeadlessEngine()
        for tex in [#"\binom{n}{k}"#, #"\begin{aligned}a&=b\\c&=d\end{aligned}"#, #"\substack{a\\b}"#] {
            XCTAssertThrowsError(try engine.render(HeadlessRequest(source: tex, input: .math, mode: .display, output: .pdf(.openType))),
                                 "fixture no longer exercises the structural fallback: \(tex)")
            let structural = try engine.render(HeadlessRequest(source: tex, input: .math, mode: .display, output: .pdf(.openType),
                                                               openTypeMathSelection: .structural))
            let latest = try engine.render(HeadlessRequest(tex: tex, mode: .display, output: .pdf(.openType)))
            XCTAssertNotNil(latest.nativePDF, tex)
            XCTAssertEqual(latest.viewport?.width, structural.viewport?.width, tex)
        }
    }

    // WP6: lone ordinary delimiters such as \lceil are Main-Regular glyphs.
    func testOrdinaryDelimitersDrawWithKaTeXFonts() throws {
        for tex in [#"\lceil x\rceil"#, #"\lfloor x\rfloor"#, #"\lvert x\rvert"#, #"\lVert x\rVert"#,
                    #"\lgroup x\rgroup"#, #"\lmoustache x\rmoustache"#, "⌈x⌉"] {
            let pdf = try HeadlessEngine().render(HeadlessRequest(tex: tex, output: .pdf(.kaTeXFonts)))
            XCTAssertNotNil(pdf.nativePDF, tex)
        }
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
