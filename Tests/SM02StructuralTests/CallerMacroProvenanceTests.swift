import XCTest
import RhoeMathModel
import RhoeMathCatalog
import SwiftMathStructural

final class CallerMacroProvenanceTests: XCTestCase {
    func testDefinitionAndInvocationAreDistinctAuthenticatedSources() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let expression = SourceDocument(key: .init(documentID: "expression", revision: 3), text: #"\f{x}"#, profile: W24Contract.sourceProfile)
        let definition = SourceDocument(key: .init(documentID: "definition", revision: 7), text: #"\def\f#1{\frac{#1}{2}}"#, profile: W24Contract.sourceProfile)
        let sources = SourceArchive(primary: expression, definitions: [definition])
        let request = try CompileRequest(sources: sources, registry: registry.identity, mode: .inline)
        XCTAssertThrowsError(try MacroCompileRequest(compile: request, selection: .sharedV14),
                             "Earlier compiler selections must continue to reject external definitions")
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        guard case .compiled(let compilation) = try engine.compileMacro(.init(compile: request, selection: .sharedV15)) else {
            return XCTFail("Caller definition should compile")
        }
        XCTAssertEqual(compilation.request.compile.sources.primary, expression)
        XCTAssertEqual(compilation.request.compile.sources.definitions, [definition])
        let trace = compilation.inspection.trace
        XCTAssertTrue(trace.originals.contains { $0.span.source == definition.key && $0.spelling == #"\def"# })
        XCTAssertTrue(trace.originals.contains { $0.span.source == expression.key && $0.spelling == #"\f"# })
        XCTAssertFalse(trace.generated.isEmpty)
        let allSpans = compilation.inspection.draft.nodes.flatMap(\.origin.spans)
        XCTAssertTrue(allSpans.contains { $0.source == expression.key && $0.start == 0 })
        XCTAssertTrue(allSpans.contains { $0.source == definition.key })
        for node in compilation.inspection.draft.nodes { try sources.validate(node.origin) }
        XCTAssertThrowsError(try ValidatedNotationDocument(compilation.inspection.draft))
        guard case .exported(let result) = try engine.exportMacro(compilation) else { return XCTFail("Presentation export failed") }
        XCTAssertTrue(result.markup.contains(expression.text))
        XCTAssertFalse(result.markup.contains(definition.text))
    }
}
