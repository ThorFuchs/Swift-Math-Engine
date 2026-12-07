import XCTest
import RhoeMathModel
import RhoeMathCatalog
import SwiftMathStructural

final class MacroExtendedFractionTests: XCTestCase {
    private func request(_ text: String, _ registry: RegistrySnapshot, selection: MacroSelection = .sharedV15,
                         budgets: EngineBudgets = .init()) throws -> MacroCompileRequest {
        let source = SourceDocument(key: .init(documentID: "extended-fraction", revision: 1),
                                    text: text, profile: W24Contract.sourceProfile)
        return try .init(compile: .init(sources: .init(primary: source), registry: registry.identity,
                                       mode: .inline, budgets: budgets), selection: selection)
    }

    /// Delimiter arguments retain their raw input IDs separately from the
    /// authenticated temporary math tree produced by live macro expansion.
    private func assertExpandedLeftDelimiter(_ fraction: NotationNode, draft: NotationDraft, trace: MacroTraceInspection,
                                             source: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let provenance = try XCTUnwrap(fraction.generalizedFractionIntent?.macroProvenance, file:file, line:line)
        let invocation = try XCTUnwrap(trace.originals.first { $0.spelling == #"\D"# && provenance.metadataTokenIDs[0].contains($0.id) }, file:file, line:line)
        let arguments = try XCTUnwrap(trace.transientArguments, file:file, line:line)
        let argument = try XCTUnwrap(arguments.first { $0.owner == fraction.id && $0.role == .leftDelimiter }, file:file, line:line)
        let nodes = try XCTUnwrap(trace.transientNodes, file:file, line:line)
        let byID = Dictionary(uniqueKeysWithValues:nodes.map { ($0.id, $0) })
        let root = try XCTUnwrap(byID[argument.root], file:file, line:line)
        XCTAssertEqual(provenance.parsedDelimiterOrigins?.first, root.origin, source, file:file, line:line)
        var pending = [argument.root], visited = Set<NodeID>()
        while let id = pending.popLast() {
            guard visited.insert(id).inserted, let node = byID[id] else { XCTFail("Invalid temporary delimiter tree", file:file, line:line); return }
            pending.append(contentsOf:node.kind.children)
        }
        let visible = Set(trace.events.compactMap { event -> UInt32? in
            if case .symbol(let node, let tokenID, _) = event, visited.contains(node) { return tokenID }
            return nil
        })
        let expansion = try XCTUnwrap(trace.expansions.first { $0.invocationID == invocation.id }, file:file, line:line)
        XCTAssertFalse(visible.isDisjoint(with:Set(expansion.outputIDs)), "Expanded symbols must belong to this delimiter tree", file:file, line:line)
        XCTAssertTrue(visible.isSubset(of:Set(trace.generated.map(\.id))), source, file:file, line:line)
        XCTAssertTrue(visited.isDisjoint(with:Set(draft.nodes.map(\.id))), "Temporary delimiter nodes must not be visible", file:file, line:line)
    }

    func testExtendedFractionsComposeWithMacrosAndPreserveOrigins() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let cases: [(String, FeatureFractionCommand)] = [
            (#"x^\cfrac{1}{\frac{x}{y}}z"#, .cfrac),
            (#"\def\f#1#2{\cfrac{#1}{#2}}\f{x}{y}z"#, .cfrac),
            (#"\genfrac{(}{)}{0pt}{1}{x}{\sqrt{y}}z"#, .genfrac),
            (#"\genfrac{}{}{1pt}{}{x}{y}z"#, .genfrac),
            (#"x^\genfrac{(}{)}1pt1{x}{y}z"#, .genfrac),
            (#"\def\s{1pt}\genfrac{}{}{\s}{}{x}{y}z"#, .genfrac),
            (#"\def\D{(}\genfrac{\D}{)}{0pt}{1}{x}{y}z"#, .genfrac),
            (#"\def\g#1#2{\genfrac{(}{)}{0pt}{1}{#1}{#2}}\g{x}{y}z"#, .genfrac),
            (#"{x+1\over y}z"#, .over), (#"{\over y}z"#, .over), (#"{x\over}z"#, .over),
            (#"\frac{{x\over y}}{\cfrac{1}{y}}z"#, .over),
            (#"{x\choose{y+1}}z"#, .choose),
            (#"\def\f#1#2{{#1\over#2}}\f{x}{y}z"#, .over),
            (#"{x\atop y}z"#, .atop), (#"{x\brace y}z"#, .brace),
            (#"{x\brack y}z"#, .brack), (#"{x\above 1pt y}z"#, .above),
            (#"\def\f#1#2{{#1\above 1pt #2}}\f{x}{y}z"#, .above)
        ]
        for (text, command) in cases {
            let input = try request(text, registry)
            let result = try engine.compileMacro(input)
            guard case .compiled(let compilation) = result else {
                XCTFail("Expected \(text), got \(result)"); continue
            }
            let node = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.generalizedFractionIntent?.command == command }, text)
            let provenance = try XCTUnwrap(node.generalizedFractionIntent?.macroProvenance, text)
            let roles = provenance.arguments.map(\.role)
            XCTAssertEqual(roles, command == .genfrac ? [.leftDelimiter, .rightDelimiter, .thickness, .style, .numerator, .denominator]
                           : command == .above ? [.thickness, .numerator, .denominator] : [.numerator, .denominator], text)
            let trace = compilation.inspection.trace
            XCTAssertTrue(trace.originals.contains { $0.id == provenance.commandTokenID && $0.spelling == command.command }
                          || trace.generated.contains { $0.id == provenance.commandTokenID && $0.spelling == command.command }, text)
            let tokenIDs = Set(trace.originals.map(\.id) + trace.generated.map(\.id))
            XCTAssertTrue(provenance.metadataTokenIDs.flatMap { $0 }.allSatisfy { tokenIDs.contains($0) }, text)
            if text.hasPrefix(#"\def\s"#) {
                let generatedIDs = Set(trace.generated.map(\.id))
                XCTAssertTrue(provenance.metadataTokenIDs.flatMap { $0 }.contains { generatedIDs.contains($0) }, text)
            }
            if text.hasPrefix(#"\def\D"#) {
                try assertExpandedLeftDelimiter(node, draft:compilation.inspection.draft, trace:trace, source:text)
            }
            if text.hasPrefix(#"\def\f"#) || text.hasPrefix(#"\def\g"#) {
                XCTAssertTrue(trace.generated.contains { $0.id == provenance.commandTokenID }, text)
                XCTAssertThrowsError(try ValidatedNotationDocument(compilation.inspection.draft),
                                     "Inspection data alone must not authenticate a macro result")
            }
            if command == .cfrac { XCTAssertEqual(node.generalizedFractionIntent?.style, .display, text) }
            if command == .above {
                XCTAssertEqual(node.generalizedFractionIntent?.thickness, .explicit(.init(value: 1, unit: .pt)), text)
                XCTAssertEqual(node.generalizedFractionIntent?.thicknessOrigin?.spans, provenance.arguments.first?.origin.spans, text)
            }
            if text == #"\genfrac{(}{)}{0pt}{1}{x}{\sqrt{y}}z"# {
                XCTAssertEqual(node.generalizedFractionIntent?.style, .text)
                XCTAssertEqual(node.generalizedFractionIntent?.leftDelimiterID, "(")
                XCTAssertEqual(node.generalizedFractionIntent?.rightDelimiterID, ")")
                XCTAssertEqual(node.generalizedFractionIntent?.thickness, .explicit(.init(value: 0, unit: .pt)))
            }
            for argument in provenance.arguments { for span in argument.origin.spans { try input.compile.sources.primary.validate(span) } }
            XCTAssertFalse(node.origin.spans.isEmpty, text)
            for span in node.origin.spans { try input.compile.sources.primary.validate(span) }
            XCTAssertTrue(node.origin.spans.allSatisfy { $0.end <= text.utf8.count - 1 }, text)
            XCTAssertTrue(compilation.inspection.draft.nodes.contains {
                if case .atom(let value, _, _, _) = $0.kind { return value == "z" && $0.origin.spans.contains { $0.start == text.utf8.count - 1 } }
                return false
            }, text)
            XCTAssertTrue(compilation.inspection.trace.events.contains {
                if case .structure(let id, _, _) = $0 { return id == node.id }; return false
            }, text)
            let exported = try engine.exportMacro(compilation)
            guard case .exported(let output) = exported else {
                XCTFail("Expected MathML for \(text): \(exported)"); continue
            }
            XCTAssertTrue(output.markup.contains("<mfrac"), text)
        }
    }

    func testMalformedFractionsRejectAndFollowingCompilationRecovers() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for text in [#"\cfrac{x}"#, #"\genfrac{(}{)}{1qq}{0}{x}{y}"#, #"\frac\genfrac{(}{)}{0pt}{0}{x}{y}z"#,
                     #"{x\over y\over z}"#, #"\genfrac{(}{)}{0pt}{0}{x}"#] {
            guard case .rejected = try engine.compileMacro(request(text, registry)) else {
                XCTFail("Expected rejection for \(text)"); continue
            }
        }
        for text in [#"\cfrac{x}{y}"#, #"\genfrac{}{}{}{0}{x}{y}"#, #"{x\over y}"#] {
            guard case .rejected = try engine.compileMacro(request(text, registry, selection: .sharedV14)) else {
                XCTFail("Older selection unexpectedly admitted \(text)"); continue
            }
        }
        guard case .compiled = try engine.compileMacro(request(#"{x\over y}z"#, registry)) else {
            return XCTFail("A valid request must recover after failure")
        }
    }

    func testCompositeDelimiterArgumentsRespectGroupingAndExpansion() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let cases: [(String, String?, String?)] = [
            (#"\genfrac{(x}{y)}{0pt}{1}{a}{b}z"#, nil, nil),
            (#"\genfrac{{(}}{{)}}{0pt}{1}{a}{b}z"#, nil, nil),
            (#"\genfrac{{(}x}{)}{0pt}{1}{a}{b}z"#, nil, ")"),
            (#"\genfrac{( + x}{)}{0pt}{1}{a}{b}z"#, nil, ")"),
            (#"\def\D{(x}\genfrac{\D}{)}{0pt}{1}{a}{b}z"#, nil, ")"),
            (#"\def\D{{(}}\genfrac{\D}{)}{0pt}{1}{a}{b}z"#, nil, ")"),
            (#"\def\D{(x}\genfrac{{\D}}{)}{0pt}{1}{a}{b}z"#, nil, ")"),
            (#"\mathbf{\genfrac{(x}{)}{0pt}{1}{a}{b}}z"#, nil, ")"),
            (#"\genfrac(){0pt}{1}{a}{b}z"#, "(", ")")
        ]
        for (text, left, right) in cases {
            let input = try request(text, registry)
            let result = try engine.compileMacro(input)
            guard case .compiled(let compilation) = result else { XCTFail("Expected \(text), got \(result)"); continue }
            let fraction = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.generalizedFractionIntent?.command == .genfrac })
            let intent = try XCTUnwrap(fraction.generalizedFractionIntent)
            XCTAssertEqual(intent.leftDelimiterID, left, text)
            XCTAssertEqual(intent.rightDelimiterID, right, text)
            let provenance = try XCTUnwrap(intent.macroProvenance)
            XCTAssertEqual(provenance.arguments.prefix(2).map(\.role), [.leftDelimiter, .rightDelimiter])
            for argument in provenance.arguments.prefix(2) {
                for span in argument.origin.spans { try input.compile.sources.primary.validate(span) }
            }
            if text.hasPrefix(#"\def"#) {
                let generated = Set(compilation.inspection.trace.generated.map(\.id))
                try assertExpandedLeftDelimiter(fraction, draft:compilation.inspection.draft, trace:compilation.inspection.trace, source:text)
                if text.hasPrefix(#"\def\D{{(}}"#) {
                    XCTAssertTrue(compilation.inspection.trace.events.contains {
                        if case .enterScope(_, _, let opening?) = $0 { return generated.contains(opening) }
                        return false
                    }, "A macro-generated group must enter its actual scope")
                }
            }
            XCTAssertTrue(fraction.origin.spans.allSatisfy { $0.end <= text.utf8.count - 1 }, text)
            XCTAssertTrue(compilation.inspection.draft.nodes.contains {
                if case .atom(let value, _, _, _) = $0.kind { return value == "z" && $0.origin.spans.contains { $0.start == text.utf8.count - 1 } }
                return false
            }, text)
            guard case .exported(let result) = try engine.exportMacro(compilation) else { XCTFail("Expected MathML for \(text)"); continue }
            XCTAssertTrue(result.markup.contains("<mfrac"), text)
        }
    }

    func testInvalidCompositeDelimiterArgumentsRejectAndRecover() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for text in [#"\genfrac{(\unknown}{)}{}{0}{a}{b}"#, #"\genfrac{(^}{)}{}{0}{a}{b}"#,
                     #"\genfrac{{(}{)}{}{0}{a}{b}"#] {
            guard case .rejected = try engine.compileMacro(request(text, registry)) else {
                XCTFail("Expected rejection for \(text)"); continue
            }
        }
        guard case .compiled = try engine.compileMacro(request(#"\genfrac{(x}{)}{}{0}{a}{b}z"#, registry)) else {
            return XCTFail("A valid request must recover after malformed delimiter metadata")
        }
        let nested = String(repeating: "{", count: 16) + "x" + String(repeating: "}", count: 16)
        let tooDeep = #"\genfrac{"# + nested + #"}{)}{}{0}{a}{b}"#
        guard case .rejected(let diagnostics) = try engine.compileMacro(request(tooDeep, registry, budgets: .init(depth: 8))) else {
            return XCTFail("Excessively nested delimiter metadata must respect the depth budget")
        }
        XCTAssertTrue(diagnostics.contains { $0.code == .resourceExhausted })
    }

    func testRadicalDelimiterIsParsedAuthenticatedAndNotRendered() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry:registry, middleSpacing:.classlessMiddle, presentationPolicy:.structuralW26)
        let input = try request(#"\genfrac{\sqrt{x}}{)}{}{0}{a}{b}z"#, registry)
        guard case .compiled(let compilation) = try engine.compileMacro(input) else { return XCTFail("Expected parsed radical metadata") }
        let fraction = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.generalizedFractionIntent?.command == .genfrac })
        let intent = try XCTUnwrap(fraction.generalizedFractionIntent)
        XCTAssertNil(intent.leftDelimiterID); XCTAssertEqual(intent.rightDelimiterID, ")")
        let trace = compilation.inspection.trace
        let argument = try XCTUnwrap(trace.transientArguments?.first { $0.owner == fraction.id && $0.role == .leftDelimiter })
        let nodes = try XCTUnwrap(trace.transientNodes)
        let root = try XCTUnwrap(nodes.first { $0.id == argument.root })
        XCTAssertEqual(intent.macroProvenance?.parsedDelimiterOrigins?.first, root.origin)
        let radical = try XCTUnwrap(nodes.first { if case .radical = $0.kind { true } else { false } })
        XCTAssertTrue(trace.events.contains { if case .structure(let node, _, _) = $0 { return node == radical.id }; return false })
        XCTAssertFalse(compilation.inspection.draft.nodes.contains { $0.id == radical.id })
        guard case .exported(let output) = try engine.exportMacro(compilation) else { return XCTFail("Expected MathML") }
        XCTAssertTrue(output.markup.contains("<mfrac")); XCTAssertFalse(output.markup.contains("<msqrt"))
    }

    func testCompositeDelimiterInterpretationMatchesExistingSourceCompiler() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for text in [#"\genfrac{(x}{y)}{}{0}{a}{b}z"#, #"\genfrac{{(}}{{)}}{}{0}{a}{b}z"#,
                     #"\genfrac{{(}x}{)}{}{0}{a}{b}z"#] {
            let input = try request(text, registry)
            guard case .compiled(let plain) = try engine.compile(input.compile),
                  case .compiled(let macro) = try engine.compileMacro(input) else {
                XCTFail("Both existing compiler routes must accept \(text)"); continue
            }
            let reference = try XCTUnwrap(plain.draft.nodes.first { $0.generalizedFractionIntent?.command == .genfrac }?.generalizedFractionIntent)
            let observed = try XCTUnwrap(macro.inspection.draft.nodes.first { $0.generalizedFractionIntent?.command == .genfrac }?.generalizedFractionIntent)
            XCTAssertEqual(observed.leftDelimiterID, reference.leftDelimiterID, text)
            XCTAssertEqual(observed.rightDelimiterID, reference.rightDelimiterID, text)
        }
    }
}
