import XCTest
import RhoeMathModel
import RhoeMathCatalog
import SwiftMathStructural

final class MacroNamedOperatorTests: XCTestCase {
    private func request(_ text: String, registry: RegistrySnapshot, selection: MacroSelection = .sharedV15,
                         budgets: EngineBudgets = .init()) throws -> MacroCompileRequest {
        let source = SourceDocument(key: .init(documentID: "operator-test", revision: 1),
                                    text: text, profile: W24Contract.sourceProfile)
        return try .init(compile: .init(sources: .init(primary: source), registry: registry.identity,
                                        mode: .display, budgets: budgets), selection: selection)
    }

    func testNamedOperatorsBindRealCommandsStarsAndSources() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let source = #"\def\N#1{\operatorname{#1}}\frac{\N{rank}}{\operatorname*{argmax}\nolimits_{i}}z"#
        let input = try request(source, registry: registry)
        guard case .compiled(let compilation) = try engine.compileMacro(input) else {
            return XCTFail("Expected nested named operators from the live macro parse")
        }
        let nodes = compilation.inspection.draft.nodes
        let names = nodes.filter { $0.operatorIntent?.definition?.kind == .operatorNameBody }
        XCTAssertEqual(Set(names.compactMap { $0.operatorIntent?.definitionID }), [#"\operatorname"#, #"\operatorname*"#])
        let trace = compilation.inspection.trace
        let originals = Dictionary(uniqueKeysWithValues: trace.originals.map { ($0.id, $0.spelling) })
        let generated = Dictionary(uniqueKeysWithValues: trace.generated.map { ($0.id, $0.spelling) })
        let bindings = trace.events.compactMap { event -> (NodeID, UInt32, UInt32?)? in
            if case .namedOperator(let node, let command, let star, _) = event { return (node, command, star) }
            return nil
        }
        XCTAssertEqual(bindings.count, 2)
        XCTAssertTrue(bindings.contains { generated[$0.1] == #"\operatorname"# })
        XCTAssertTrue(bindings.contains { binding in binding.2.flatMap { originals[$0] ?? generated[$0] } == "*" })
        for name in names {
            XCTAssertTrue(bindings.contains { $0.0 == name.id })
            XCTAssertEqual(name.origin.expansions.first?.operatorDefinition?.macroName, #"\operatorname"#)
            for span in name.origin.spans { try input.compile.sources.primary.validate(span) }
            for expansion in name.origin.expansions { try input.compile.sources.primary.validate(expansion.invocation) }
        }
        XCTAssertEqual(names.first { $0.operatorIntent?.definitionID == #"\operatorname*"# }?.operatorIntent?.controls.map(\.kind), [.nolimits])
        XCTAssertTrue(nodes.contains { if case .atom(let text, _, _, _) = $0.kind { text == "z" } else { false } })
        XCTAssertThrowsError(try ValidatedNotationDocument(compilation.inspection.draft))
        guard case .exported(let output) = try engine.exportMacro(compilation) else { return XCTFail("Expected Presentation MathML") }
        XCTAssertTrue(output.markup.contains("<mfrac"))
        XCTAssertTrue(output.markup.contains(source))
    }

    func testNamedOperatorRefusalsAndRecovery() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for source in [#"\operatorname{rank"#, #"\operatorname*{"#, #"\operatorname{rank}^"#,
                       #"x^\operatorname{rank}"#, #"\operatorname{\neq}"#, #"{\def\N{\operatorname{rank}}}\N"#] {
            guard case .rejected = try engine.compileMacro(request(source, registry: registry)) else {
                XCTFail("Expected refusal: \(source)"); continue
            }
        }
        guard case .rejected = try engine.compileMacro(request(#"\operatorname{rank}"#, registry: registry, selection: .sharedV14)) else {
            return XCTFail("Historical selection must retain its original boundary")
        }
        guard case .rejected = try engine.compileMacro(request(#"\operatorname{rank}"#, registry: registry, budgets: .init(expansionSteps: 1))) else {
            return XCTFail("Named-operator builtin work must obey expansion budget")
        }
        guard case .compiled = try engine.compileMacro(request(#"\operatorname{rank}\limits_i"#, registry: registry)) else {
            return XCTFail("Valid request should recover after refusals")
        }
    }
    func testGeneratedStarAndGroupedBodyPreserveComposition() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for source in [#"\def\N#1{\operatorname*{#1}}\N{rank}_{i}z"#, #"\operatorname{{rank}}+\operatorname{r-*}"#] {
            guard case .compiled(let compilation) = try engine.compileMacro(request(source, registry: registry)) else {
                XCTFail("Expected named operator to compose: \(source)"); continue
            }
            guard case .exported(let output) = try engine.exportMacro(compilation) else {
                XCTFail("Expected Presentation MathML: \(source)"); continue
            }
            XCTAssertTrue(output.markup.contains(source))
            if source.hasPrefix(#"\def"#) {
                let generated = Dictionary(uniqueKeysWithValues: compilation.inspection.trace.generated.map { ($0.id, $0.spelling) })
                XCTAssertTrue(compilation.inspection.trace.events.contains { event in
                    if case .namedOperator(_, let command, let star, _) = event {
                        return generated[command] == #"\operatorname"# && star.flatMap { generated[$0] } == "*"
                    }
                    return false
                })
            }
        }
    }

    func testStructuredNamesMatchExistingOwnerAndLeafContracts() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let source = #"\mathbf{\operatorname{a{b-c}\frac{x}{y}d\,e}}"#
        guard case .compiled(let compilation) = try engine.compileMacro(request(source, registry: registry)) else {
            return XCTFail("Expected a structured name inside a font scope")
        }
        let nodes = compilation.inspection.draft.nodes
        let owner = try XCTUnwrap(nodes.first { $0.operatorIntent?.definitionID == #"\operatorname"# })
        let atoms = nodes.compactMap(\.operatorNameAtom)
        XCTAssertEqual(atoms.map(\.sourceText), ["a", "d", "e"])
        XCTAssertTrue(atoms.allSatisfy { $0.owner == owner.id })
        guard case .exported(let output) = try engine.exportMacro(compilation) else { return XCTFail("Expected MathML") }
        XCTAssertTrue(output.markup.contains("<mfrac"))
        guard case .compiled = try engine.compileMacro(request(#"\operatorname{}x"#, registry: registry)) else {
            return XCTFail("An empty name must preserve the following atom")
        }
    }

    func testCallerShadowingTakesPrecedenceOverBuiltin() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let source = #"\def\operatorname#1{#1+1}\operatorname{x}y"#
        guard case .compiled(let compilation) = try engine.compileMacro(request(source, registry: registry)) else {
            return XCTFail("The caller's macro must shadow the builtin")
        }
        XCTAssertFalse(compilation.inspection.trace.events.contains { if case .namedOperator = $0 { true } else { false } })
        XCTAssertFalse(compilation.inspection.draft.nodes.contains { $0.operatorIntent?.definition?.kind == .operatorNameBody })
        guard case .exported(let output) = try engine.exportMacro(compilation) else { return XCTFail("Expected MathML") }
        XCTAssertTrue(output.markup.contains(source))
    }

    func testCallerDefinitionKeepsSeparateCommandStarAndLimitOrigins() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let primary = SourceDocument(key: .init(documentID: "caller-expression", revision: 1), text: #"\N{rank}_{i}"#, profile: W24Contract.sourceProfile)
        let definition = SourceDocument(key: .init(documentID: "caller-definition", revision: 4), text: #"\def\N#1{\operatorname*{#1}\limits}"#, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: primary, definitions: [definition]), registry: registry.identity,
                                         mode: .display, budgets: .init())
        let request = try MacroCompileRequest(compile: compile, selection: .sharedV15)
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        guard case .compiled(let compilation) = try engine.compileMacro(request) else { return XCTFail("Expected caller-defined operator") }
        let owner = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.operatorIntent?.definitionID == #"\operatorname*"# })
        let invocation = try XCTUnwrap(owner.origin.expansions.first?.invocation)
        XCTAssertEqual(invocation.source, definition.key)
        XCTAssertEqual(try definition.slice(invocation), #"\operatorname"#)
        let limit = try XCTUnwrap(owner.operatorIntent?.controls.first)
        XCTAssertEqual(limit.span.source, definition.key)
        XCTAssertEqual(try definition.slice(limit.span), #"\limits"#)
        XCTAssertTrue(owner.origin.spans.contains { $0.source == primary.key })
        XCTAssertTrue(owner.origin.spans.contains { $0.source == definition.key })
        let generated = Dictionary(uniqueKeysWithValues: compilation.inspection.trace.generated.map { ($0.id, $0.spelling) })
        XCTAssertTrue(compilation.inspection.trace.events.contains { event in
            if case .namedOperator(let node, let command, let star, _) = event, node == owner.id {
                return generated[command] == #"\operatorname"# && star.flatMap { generated[$0] } == "*"
            }
            return false
        })
        XCTAssertThrowsError(try ValidatedNotationDocument(compilation.inspection.draft))
    }

}
