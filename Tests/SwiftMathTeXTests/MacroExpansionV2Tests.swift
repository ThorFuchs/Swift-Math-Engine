import XCTest
import Foundation
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

final class MacroExpansionV2Tests: XCTestCase {
    func testSelectedExpansionUsesActualControlsAndConservesOldSelection() throws {
        let registry = try RegistrySnapshot.w24EverydaySource(), compiler = TeXCompiler(registry: try .w24EverydaySource())
        func request(_ text: String, _ selection: MacroSelection) throws -> MacroCompileRequest {
            let source = SourceDocument(key: .init(documentID: "expansion-v2", revision: 1), text: text, profile: W24Contract.sourceProfile)
            return try .init(compile: .init(sources: .init(primary: source), registry: registry.identity, mode: .inline), selection: selection)
        }
        let cases: [(String, [String])] = [
            (#"\edef\f{\frac{x}{y}}\f"#, ["x", "y"]),
            (#"\edef\f{\alpha}\f"#, ["α"]),
            (#"\def\a{x}\edef\f{\noexpand\a}\def\a{y}\f"#, ["y"]),
            (#"\edef\f#1#{#1}\f1^{23}"#, ["1", "2", "3"]),
            (#"\newcommand{\f}[10]{#1}\f1234567890"#, ["1"])
        ]
        for (source, expected) in cases {
            guard case .rejected = try compiler.compileMacro(request(source, .definitionsV1)) else { return XCTFail("Old definition selection broadened: \(source)") }
            guard case .compiled(let result) = try compiler.compileMacro(request(source, .definitionsV2)) else { return XCTFail("Selected expansion failed: \(source)") }
            let inspection = result.inspection
            let atoms = inspection.draft.nodes.compactMap { node -> String? in
                if case .atom(let text, _, _, _) = node.kind { return text }; return nil
            }
            XCTAssertEqual(atoms, expected, source)
            XCTAssertEqual(inspection.draft.producer, .compatibilityCompiler(revision: MacroCompilationContract.definitionsV2CompilerProducer))
            XCTAssertThrowsError(try ValidatedNotationDocument(inspection.draft))
            XCTAssertEqual(try JSONDecoder().decode(MacroCompilationInspection.self, from: JSONEncoder().encode(inspection)), inspection)
            if source.contains("\\noexpand") {
                let events = inspection.trace.events.compactMap { event -> (UInt32, UInt32)? in
                    if case .noExpand(let primitive, let target, _) = event { return (primitive, target) }; return nil
                }
                let event = try XCTUnwrap(events.first)
                XCTAssertEqual(events.count, 1)
                XCTAssertEqual(inspection.trace.originals[Int(event.0)].spelling, "\\noexpand")
                XCTAssertEqual(inspection.trace.originals[Int(event.1)].spelling, "\\a")
            }
            if source.contains("[10]") { XCTAssertEqual(inspection.trace.definitions.first?.declaredArity, 10) }
            if source.contains("#1#{") {
                let definition = try XCTUnwrap(inspection.trace.definitions.first)
                XCTAssertNotNil(definition.terminalHashID); XCTAssertNotNil(definition.insertedBraceID)
            }
        }
    }
    func testExpansionRefusesUnknownAndUnportedBuiltinAndChargesOutput() throws {
        let registry = try RegistrySnapshot.w24EverydaySource(), compiler = TeXCompiler(registry: try .w24EverydaySource())
        func compile(_ text: String) throws -> MacroCompileOutcome {
            let source = SourceDocument(key: .init(documentID: "expansion-v2-negative", revision: 1), text: text, profile: W24Contract.sourceProfile)
            return try compiler.compileMacro(.init(compile: .init(sources: .init(primary: source), registry: registry.identity, mode: .inline), selection: .definitionsV2))
        }
        for source in [#"\edef\f{\noexpand\unknown}\f"#, #"\edef\f{\expandafter}\f"#, #"\newcommand{\f}[999999999999999999999999999]{x}"#] {
            guard case .rejected = try compile(source) else { return XCTFail("Expected bounded rejection: \(source)") }
            guard case .compiled = try compile("x") else { return XCTFail("Fresh request failed after rejection") }
        }
        let oversized = "\\edef\\f{" + String(repeating: "x", count: 1001) + "}\\f"
        guard case .rejected(let diagnostics) = try compile(oversized) else { return XCTFail("Expanded output exceeded reference expansion accounting") }
        XCTAssertTrue(diagnostics.contains { $0.code == .resourceExhausted })
        guard case .compiled = try compile("x") else { return XCTFail("Fresh request failed after budget rejection") }
    }
}
