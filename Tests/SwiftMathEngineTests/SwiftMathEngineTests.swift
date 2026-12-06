import XCTest
import SwiftMathEngine

final class SwiftMathEngineTests: XCTestCase {
    func testCompileOnceAndExportPresentation() throws {
        let engine = MathEngine()
        let compiled = try engine.compile(#"\def\f#1{\frac{#1}{2}}\f{x}"#)
        XCTAssertEqual(compiled.source, #"\def\f#1{\frac{#1}{2}}\f{x}"#)
        let first = try engine.presentationMathML(compiled)
        XCTAssertTrue(first.markup.contains("<mfrac"))
        XCTAssertEqual(first.markup, try engine.presentationMathML(compiled).markup)
    }

    func testDiagnosticAndExplicitMacroPolicy() throws {
        let engine = MathEngine()
        XCTAssertThrowsError(try engine.compile(#"x^"#)) { error in
            guard let failure = error as? MathCompilationError else { return XCTFail("Expected typed compilation error") }
            XCTAssertFalse(failure.diagnostics.isEmpty)
            XCTAssertFalse(failure.diagnostics[0].code.rawValue.isEmpty)
        }
        var options = MathCompileOptions()
        options.macros = .disabled
        XCTAssertThrowsError(try engine.compile(#"\def\x{a}\x"#, options: options))
        XCTAssertNoThrow(try engine.compile("x+1", options: options))
    }

    func testExplicitCoreAndUnsupportedPhysicalRoutes() throws {
        let engine = MathEngine()
        let compiled = try engine.compile("x+1")
        do { _ = try engine.mathMLCore(compiled) }
        catch let error as MathOutputError { XCTAssertFalse(error.message.isEmpty) }
        XCTAssertThrowsError(try engine.svg(compiled)) { XCTAssertTrue($0 is MathOutputError) }
    }
}

#if os(macOS)
extension SwiftMathEngineTests {
    func testOneLayoutProducesPDFAndPNG() throws {
        let engine = MathEngine()
        let expression = try engine.compile(#"\frac{x}{2}"#)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let artifacts = try engine.withLayout(expression, options: options, outputs: [.pdf, .png(pixelsPerPoint: 2)]) { $0 }
            XCTAssertEqual(artifacts.count, 2)
            XCTAssertTrue(artifacts[0].data.starts(with: Array("%PDF".utf8)))
            XCTAssertEqual(Array(artifacts[1].data.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
            XCTAssertEqual(artifacts[0].width, artifacts[1].width)
            XCTAssertEqual(artifacts[0].height, artifacts[1].height)
            XCTAssertEqual(artifacts[0].baseline, artifacts[1].baseline)
        }
    }

    func testSuppliedInvalidFontDoesNotFallBack() throws {
        struct BadFont: MathFontProvider { func mathFontData() throws -> Data { Data([0, 1, 2]) } }
        let engine = MathEngine()
        let expression = try engine.compile("x")
        var options = MathLayoutOptions(); options.fontProvider = BadFont()
        XCTAssertThrowsError(try engine.pdf(expression, options: options))
    }
}
#endif
