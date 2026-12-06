import XCTest
import SwiftMathEngine

final class CallerMacroTests: XCTestCase {
    func options(_ definitions: [(String, String)]) -> MathCompileOptions {
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet(definitions.map { MathMacroDefinition(source: $0.1, documentID: $0.0) })
        return options
    }

    func testCallerMacrosComposeAndKeepExpressionAnnotation() throws {
        let engine = MathEngine()
        let opts = options([("square", #"\def\sq#1{#1^2}"#), ("fraction", #"\def\half#1{\frac{\sq{#1}}{2}}"#)])
        for source in [#"\half{x}"#, #"\sqrt{\half{x}}"#, #"x^\half{y}"#, #"\frac{\half{x}}{y}"#] {
            let compiled = try engine.compile(source, options: opts)
            XCTAssertEqual(compiled.source, source)
            let result = try engine.presentationMathML(compiled)
            XCTAssertTrue(result.markup.contains("<mfrac"))
            XCTAssertTrue(result.markup.contains(source))
            XCTAssertFalse(result.markup.contains(#"\def\sq"#))
        }
    }

    func testDefinitionDiagnosticsDuplicatesAndRecovery() throws {
        let engine = MathEngine()
        let malformed = options([("invalid-definition", #"\def\f#2{x}"#)])
        XCTAssertThrowsError(try engine.compile(#"\f"#, options: malformed)) { error in
            let ranges = (error as? MathCompilationError)?.diagnostics.flatMap(\.ranges) ?? []
            XCTAssertTrue(ranges.contains { $0.documentID == "invalid-definition" })
        }
        for source in [#"\def x{y}"#, #"\def\f{x"#, #"\def\f{x}\def\g{y}"#] {
            let bad = options([("bad-source", source)])
            XCTAssertThrowsError(try engine.compile("x", options: bad)) { error in
                let ranges = (error as? MathCompilationError)?.diagnostics.flatMap(\.ranges) ?? []
                XCTAssertTrue(ranges.contains { $0.documentID == "bad-source" }, "\(source): \(error)")
            }
        }
        let duplicate = options([("first", #"\def\f{x}"#), ("second", #"\def\f{y}"#)])
        XCTAssertThrowsError(try engine.compile(#"\f"#, options: duplicate)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.flatMap(\.ranges).contains { $0.documentID == "second" } == true)
        }
        var disabled = options([("caller", #"\def\f{x}"#)]); disabled.macros = .disabled
        XCTAssertThrowsError(try engine.compile("x", options: disabled))
        XCTAssertNoThrow(try engine.compile("x+1"))
    }

    func testRequestIsolationRecursionAndBuiltinPrecedence() throws {
        let engine = MathEngine()
        let opts = options([("custom", #"\def\f{x}"#)])
        XCTAssertNoThrow(try engine.compile(#"\f"#, options: opts))
        XCTAssertThrowsError(try engine.compile(#"\f"#))
        var recursive = options([("recursive", #"\def\f{\f}"#)])
        recursive.limits.expansionSteps = 2
        XCTAssertThrowsError(try engine.compile(#"\f"#, options: recursive)) { error in
            let diagnostics = (error as? MathCompilationError)?.diagnostics ?? []
            XCTAssertTrue(diagnostics.contains { $0.code.rawValue == "resourceExhausted" })
            let ranges = diagnostics.flatMap(\.ranges)
            XCTAssertTrue(ranges.contains { $0.documentID == "math" && $0.start == 0 })
            XCTAssertTrue(ranges.contains { $0.documentID == "recursive" && $0.start == 0 })
        }
        let builtin = options([("shadow", #"\def\frac{x}"#)])
        let output = try engine.presentationMathML(engine.compile(#"\frac"#, options: builtin))
        XCTAssertTrue(output.markup.contains(">x</mi>"))
        let selectedBuiltin = options([("shadow-builtin", #"\def\TextOrMath{z}"#)])
        let builtinOutput = try engine.presentationMathML(engine.compile(#"\TextOrMath"#, options: selectedBuiltin))
        XCTAssertTrue(builtinOutput.markup.contains(">z</mi>"))
    }
}

extension CallerMacroTests {
    func testInvalidBodyAndInvocationDiagnostics() throws {
        let engine = MathEngine()
        let invalid = options([("bad-body", #"\def\f#1{#2}"#)])
        XCTAssertThrowsError(try engine.compile("x", options: invalid)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.flatMap(\.ranges).contains { $0.documentID == "bad-body" } == true)
        }
        let opts = options([("macro", #"\def\f#1{#1}"#)])
        var invocation = opts; invocation.documentID = "expression"; invocation.revision = 42
        XCTAssertThrowsError(try engine.compile(#"\f"#, options: invocation)) { error in
            let ranges = (error as? MathCompilationError)?.diagnostics.flatMap(\.ranges) ?? []
            XCTAssertTrue(ranges.contains { $0.documentID == "expression" && $0.revision == 42 && $0.start == 0 && $0.end == 2 }, "\(error)")
            XCTAssertTrue(ranges.contains { $0.documentID == "macro" && $0.start == 0 }, "\(error)")
        }
    }

    func testLocalDefinitionShadowsCallerAndScopeRestoresIt() throws {
        let engine = MathEngine()
        let opts = options([("caller", #"\def\f{x}"#)])
        let result = try engine.presentationMathML(engine.compile(#"{\def\f{y}\f}\f"#, options: opts))
        XCTAssertTrue(result.markup.contains(">y</mi>"))
        XCTAssertTrue(result.markup.contains(">x</mi>"))
        XCTAssertThrowsError(try engine.compile(#"\newcommand\f{z}"#, options: opts))
        let renewed = try engine.presentationMathML(engine.compile(#"\renewcommand\f{z}\f"#, options: opts))
        XCTAssertTrue(renewed.markup.contains(">z</mi>"))
        let text = options([("text-macro", #"\def\word#1{\text{#1}}"#)])
        XCTAssertTrue(try engine.presentationMathML(engine.compile(#"\word{hi}"#, options: text)).markup.contains("hi"))
    }

    func testIndependentConcurrentCompilations() async throws {
        let values = try await withThrowingTaskGroup(of: String.self) { group in
            for source in [#"\def\f{x}"#, #"\def\f{y}"#] {
                group.addTask {
                    var opts = MathCompileOptions()
                    opts.macroSet = MathMacroSet([MathMacroDefinition(source: source, documentID: "caller")])
                    let engine = MathEngine()
                    return try engine.presentationMathML(engine.compile(#"\f"#, options: opts)).markup
                }
            }
            var results: [String] = []
            for try await value in group { results.append(value) }
            return results
        }
        XCTAssertEqual(values.count, 2)
        XCTAssertTrue(values.contains { $0.contains(">x</mi>") && !$0.contains(">y</mi>") })
        XCTAssertTrue(values.contains { $0.contains(">y</mi>") && !$0.contains(">x</mi>") })
    }
}

#if os(macOS)
extension CallerMacroTests {
    func testRetainedCallerMacroPhysicalOutputs() throws {
        let engine = MathEngine()
        let opts = options([("caller", #"\def\half#1{\frac{#1}{2}}"#)])
        let expression = try engine.compile(#"\half{x}"#, options: opts)
        XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<mfrac"))
        let core = try engine.mathMLCore(expression)
        XCTAssertTrue(core.markup.contains("<mfrac"))
        XCTAssertTrue(core.stylesheet.isEmpty)
        XCTAssertTrue(try engine.pdf(expression).starts(with: Array("%PDF".utf8)))
        XCTAssertEqual(Array(try engine.png(expression).prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let artifacts = try engine.withLayout(expression, options: layout, outputs: [.pdf, .png(pixelsPerPoint: 2)]) { $0 }
            XCTAssertEqual(artifacts.map(\.mediaType), ["application/pdf", "image/png"])
        }
    }
}
#endif
