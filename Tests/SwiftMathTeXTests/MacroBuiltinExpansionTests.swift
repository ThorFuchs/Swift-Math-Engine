import XCTest
import Foundation
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

final class MacroBuiltinExpansionTests: XCTestCase {
    func testSelectedBuiltinsAndExpandafterRetainRequestOwnedEvents() throws {
        let registry = try RegistrySnapshot.w24EverydaySource(), compiler = TeXCompiler(registry: try .w24EverydaySource())
        func request(_ text: String, _ selection: MacroSelection) throws -> MacroCompileRequest {
            let source = SourceDocument(key: .init(documentID: "builtin-macro", revision: 1), text: text, profile: W24Contract.sourceProfile)
            return try .init(compile: .init(sources: .init(primary: source), registry: registry.identity, mode: .inline), selection: selection)
        }
        let cases: [(String, [String])] = [
            (#"\TextOrMath{q}{\frac{x}{y}}"#, ["x", "y"]),
            (#"\@firstoftwo{x}{y}"#, ["x"]),
            (#"\@secondoftwo{x}{y}"#, ["y"]),
            (#"\def\a{\b}\def\b{x}\expandafter\def\a{y}\b"#, ["y"]),
            (#"\def\a{\b}\def\b{x}\expandafter\expandafter\expandafter\def\a{y}\b"#, ["y"]),
            (#"\edef\f{\TextOrMath{x}{\frac{x}{y}}}\f"#, ["x", "y"]),
            (#"\def\a{\b}\def\b{x}\edef\f{\expandafter\a\b}\f"#, ["x", "x"]),
            (#"\expandafter x\TextOrMath{a}{b}"#, ["x", "b"]),
            (#"\expandafter x\frac{1}{2}"#, ["x", "1", "2"]),
            (#"\renewcommand{\TextOrMath}[2]{#1}\TextOrMath{x}{y}"#, ["x"])
        ]
        for (source, expected) in cases {
            if !source.contains("\\renewcommand") {
                guard case .rejected = try compiler.compileMacro(request(source, .definitionsV2)) else { return XCTFail("Frozen profile accepted selected builtins: \(source)") }
            } else {
                guard case .compiled = try compiler.compileMacro(request(source, .definitionsV2)) else { return XCTFail("Frozen authored override stopped compiling") }
            }
            guard case .compiled(let result) = try compiler.compileMacro(request(source, .builtinsV1)) else { return XCTFail("Selected builtins failed: \(source)") }
            let inspection = result.inspection
            let atoms = inspection.draft.nodes.compactMap { node -> String? in if case .atom(let text, _, _, _) = node.kind { text } else { nil } }
            XCTAssertEqual(atoms, expected, source)
            XCTAssertEqual(inspection.draft.producer, .compatibilityCompiler(revision: MacroCompilationContract.builtinsCompilerProducer))
            XCTAssertThrowsError(try ValidatedNotationDocument(inspection.draft))
            XCTAssertEqual(try JSONDecoder().decode(MacroCompilationInspection.self, from: JSONEncoder().encode(inspection)), inspection)
            if source.contains("\\expandafter") {
                XCTAssertTrue(inspection.trace.events.contains { if case .expandAfter = $0 { true } else { false } }, source)
            }
            if source.contains("\\TextOrMath") && !source.contains("\\renewcommand") {
                XCTAssertTrue(inspection.trace.events.contains { if case .builtinChoice(_, _, _, 2, _) = $0 { true } else { false } }, source)
            }
        }
    }
    func testUnsupportedAndMalformedBuiltinsRejectAndRecover() throws {
        let registry = try RegistrySnapshot.w24EverydaySource(), compiler = TeXCompiler(registry: try .w24EverydaySource())
        func compile(_ text: String) throws -> MacroCompileOutcome {
            let source = SourceDocument(key: .init(documentID: "builtin-macro-negative", revision: 1), text: text, profile: W24Contract.sourceProfile)
            return try compiler.compileMacro(.init(compile: .init(sources: .init(primary: source), registry: registry.identity, mode: .inline), selection: .builtinsV1))
        }
        for source in [#"\TextOrMath{x}"#, #"\expandafter x\undefined"#, #"\expandafter"#, #"\expandafter x\noexpand\a"#, #"\edef\f{\iff}\f"#] {
            guard case .rejected = try compile(source) else { return XCTFail("Expected bounded rejection: \(source)") }
            guard case .compiled = try compile("x") else { return XCTFail("Fresh request failed after rejection") }
        }
        let recursive = SourceDocument(key: .init(documentID: "builtin-macro-budget", revision: 1), text: #"\def\f{\expandafter a\f}\f"#, profile: W24Contract.sourceProfile)
        let bounded = try MacroCompileRequest(compile: .init(sources: .init(primary: recursive), registry: registry.identity, mode: .inline, budgets: .init(expansionSteps: 12)), selection: .builtinsV1)
        guard case .rejected(let diagnostics) = try compiler.compileMacro(bounded) else { return XCTFail("Recursive expandafter must exhaust its budget") }
        XCTAssertTrue(diagnostics.contains { $0.code == .resourceExhausted })
        guard case .compiled = try compile("x") else { return XCTFail("Fresh request failed after budget rejection") }
    }
}
