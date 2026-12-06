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

    func testSourceMacroStateIsRequestLocalAndBudgeted() throws {
        let engine = MathEngine()
        let source = #"\def\f#1{\frac{#1}{2}}\f{x}"#
        XCTAssertTrue(try engine.presentationMathML(engine.compile(source)).markup.contains("<mfrac"))
        XCTAssertThrowsError(try engine.compile(#"\f{x}"#), "A source definition must not leak to the next request")
        XCTAssertNoThrow(try engine.compile("x+1"), "A rejected request must not poison later requests")
        var limited = MathCompileOptions(); limited.limits.expansionSteps = 2
        XCTAssertThrowsError(try engine.compile(#"\def\f{\f}\f"#, options: limited)) { error in
            let diagnostics = (error as? MathCompilationError)?.diagnostics ?? []
            XCTAssertTrue(diagnostics.contains { $0.code.rawValue == "resourceExhausted" })
        }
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

    func testPublicConsumerReusesOneCompilationAcrossOutputs() throws {
        let engine = MathEngine()
        let expression = try engine.compile(#"\frac{x}{2}"#)
        let presentation = try engine.presentationMathML(expression)
        XCTAssertTrue(presentation.markup.contains("<mfrac"))
        // Core policy may intentionally refuse this authenticated macro profile.
        XCTAssertThrowsError(try engine.mathMLCore(expression)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
        }
        XCTAssertTrue(try engine.pdf(expression).starts(with: Array("%PDF".utf8)))
        XCTAssertEqual(Array(try engine.png(expression).prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
        let outputs = try engine.withLayout(expression, outputs: [.pdf, .png(pixelsPerPoint: 2)]) { $0 }
        XCTAssertEqual(outputs.map(\.mediaType), ["application/pdf", "image/png"])
        XCTAssertEqual(try engine.presentationMathML(expression).markup, presentation.markup)
    }

    func testCoreRefusesCurrentPlainProfile() throws {
        var options = MathCompileOptions(); options.macros = .disabled
        let engine = MathEngine()
        let expression = try engine.compile("x+1", options: options)
        XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<math"))
        XCTAssertThrowsError(try engine.mathMLCore(expression)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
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
