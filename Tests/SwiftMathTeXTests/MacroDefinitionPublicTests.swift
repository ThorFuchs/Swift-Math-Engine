import XCTest
import Foundation
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

final class MacroDefinitionPublicTests: XCTestCase {
    func testDefinitionsRetainRealTokensAndFrozenSelection() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let compiler = TeXCompiler(registry: registry)
        let source = SourceDocument(key: .init(documentID: "definitions-origin", revision: 1), text: #"\newcommand{\f}[1]{#1^2}\f{x}"#, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .inline)
        guard case .rejected = try compiler.compileMacro(.init(compile: compile, selection: .structuresV2)) else { return XCTFail("Old selection must remain closed") }
        guard case .compiled(let value) = try compiler.compileMacro(.init(compile: compile, selection: .definitionsV1)) else { return XCTFail("Declaration failed") }
        let trace = value.inspection.trace
        let definition = try XCTUnwrap(trace.definitions.first)
        XCTAssertEqual(definition.declaredArity, 1)
        XCTAssertEqual(definition.markerIDs, [])
        XCTAssertEqual(definition.numberIDs, [])
        XCTAssertEqual(try XCTUnwrap(definition.arityTokenIDs).map { trace.originals[Int($0)].spelling }, ["[", "1", "]"])
        XCTAssertEqual(trace.generated.map(\.spelling), ["x", "^", "2"])
        XCTAssertEqual(value.inspection.draft.producer, .compatibilityCompiler(revision: MacroCompilationContract.definitionsCompilerProducer))
        XCTAssertThrowsError(try ValidatedNotationDocument(value.inspection.draft))
        XCTAssertEqual(try JSONDecoder().decode(MacroCompilationInspection.self, from: JSONEncoder().encode(value.inspection)), value.inspection)
    }
    func testDefinitionScopeExpandedCaptureAndRecovery() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let compiler = TeXCompiler(registry: registry)
        func compile(_ text: String) throws -> MacroCompileOutcome {
            let source = SourceDocument(key: .init(documentID: "definitions-scope", revision: 1), text: text, profile: W24Contract.sourceProfile)
            return try compiler.compileMacro(.init(compile: .init(sources: .init(primary: source), registry: registry.identity, mode: .inline), selection: .definitionsV1))
        }
        let positives: [(String, [String])] = [
            (#"\newcommand{\f}{x}{\renewcommand{\f}{y}\f}\f"#, ["y", "x"]),
            (#"\newcommand{\f}{x}\providecommand{\f}{y}\f"#, ["x"]),
            (#"\def\a{x}\edef\f{\a}\def\a{y}\f"#, ["x"]),
            (#"{\xdef\f{x}}\f"#, ["x"]),
            (#"\newcommand{\f}[1]{\frac{#1}{2}}\f{x}"#, ["x", "2"])
        ]
        for (text, expected) in positives {
            guard case .compiled(let value) = try compile(text) else { return XCTFail("Expected selected definition: \(text)") }
            let atoms = value.inspection.draft.nodes.compactMap { node -> String? in
                if case .atom(let value, _, _, _) = node.kind { return value }; return nil
            }
            XCTAssertEqual(atoms, expected, text)
            if text.contains("\\edef") {
                let definition = try XCTUnwrap(value.inspection.trace.definitions.first(where: { $0.unexpandedBody != nil }))
                XCTAssertEqual(definition.unexpandedBody?.tokenIDs.count, 1)
                XCTAssertNotEqual(definition.body.tokenIDs, definition.unexpandedBody?.tokenIDs)
                XCTAssertGreaterThan(value.inspection.trace.expansions.count, 1)
            }
        }
        for text in [#"\newcommand{\frac}{x}"#, #"\renewcommand{\notreal}{x}"#,
                     #"\newcommand{\f}{x}\newcommand{\f}{y}"#, #"\newcommand{\f}[10]{x}"#,
                     #"\edef\f{\notreal}"#, #"\edef\f{\frac{x}{y}}"#] {
            guard case .rejected = try compile(text) else { return XCTFail("Must reject: \(text)") }
            guard case .compiled = try compile("x") else { return XCTFail("Fresh request did not recover") }
        }
    }
}
