import CoreGraphics
import Foundation
import XCTest
import SwiftMathNative
import SwiftMathModel

/// The single public profile: the one grammar and one layout per backend.
final class HeadlessLatestProfileTests: XCTestCase {
    func testStandardSourceTakesTheStandardRoute() throws {
        let engine = HeadlessEngine()
        let tex = #"x^2+\frac{1}{\sqrt{x}}"#
        let latest = try engine.render(HeadlessRequest(tex: tex, mode: .display, output: .presentationMathML))
        let standard = try engine.render(HeadlessRequest(source: tex, mode: .display, output: .presentationMathML))
        XCTAssertEqual(latest.mediaType, "application/mathml+xml")
        XCTAssertEqual(latest.data, standard.data)
        XCTAssertEqual(latest.compilerProducer, standard.compilerProducer)
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let pdf = try engine.render(HeadlessRequest(tex: tex, output: .pdf(backend)))
            XCTAssertNotNil(pdf.nativePDF)
            XCTAssertNotNil(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: pdf.data as CFData))))
        }
    }

    func testUserMacroRendersThroughTheOneRoute() throws {
        let engine = HeadlessEngine()
        let tex = #"\def\f{\neq}x\f y"#
        // Macro expansion runs before the one grammar, so the math route accepts it.
        let math = try engine.render(HeadlessRequest(source: tex, output: .presentationMathML))
        let latest = try engine.render(HeadlessRequest(tex: tex, output: .presentationMathML))
        XCTAssertEqual(latest.data, math.data)
        XCTAssertEqual(latest.compilerProducer, math.compilerProducer)
        XCTAssertTrue(String(decoding: latest.data, as: UTF8.self).contains("≠"))
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let pdf = try engine.render(HeadlessRequest(tex: tex, output: .pdf(backend)))
            XCTAssertNotNil(pdf.nativePDF)
        }
    }

    func testTextSourceRendersOnEveryBackend() throws {
        let engine = HeadlessEngine()
        let tex = #"\text{\'{a}}"#
        // Text is part of the one grammar, so the math route accepts it.
        XCTAssertTrue(String(decoding: try engine.render(HeadlessRequest(source: tex, output: .presentationMathML)).data,
                             as: UTF8.self).contains("<mover"))
        let mathML = try engine.render(HeadlessRequest(tex: tex, output: .presentationMathML))
        XCTAssertTrue(String(decoding: mathML.data, as: UTF8.self).contains("<mover"))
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
        let math = try engine.render(HeadlessRequest(source: tex, mode: .display, output: .presentationMathML))
        let latest = try engine.render(HeadlessRequest(tex: tex, mode: .display, output: .presentationMathML))
        XCTAssertEqual(latest.data, math.data)
        XCTAssertTrue(String(decoding: latest.data, as: UTF8.self).contains(#"class="swiftmath-gap-rows""#))
    }

    // WP6 and phase B: one OpenType layout draws generalized fractions and tables.
    func testOpenTypeDrawsStructuresWithTheOneLayout() throws {
        let engine = HeadlessEngine()
        for tex in [#"\binom{n}{k}"#, #"\begin{aligned}a&=b\\c&=d\end{aligned}"#, #"\substack{a\\b}"#] {
            for backend in [HeadlessBackend.openType, .ibmPlex] {
                let latest = try engine.render(HeadlessRequest(tex: tex, mode: .display, output: .pdf(backend)))
                XCTAssertNotNil(latest.nativePDF, tex)
                XCTAssertEqual(latest.layoutProfile, .openTypeSharedText, tex)
            }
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
