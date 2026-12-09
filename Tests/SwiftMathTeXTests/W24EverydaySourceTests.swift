import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

private func everydayRequest(_ text: String, registry: RegistrySnapshot? = nil, mode: MathMode = .display,
                             budgets: EngineBudgets = .init()) throws -> CompileRequest {
    let selected = try registry ?? .w24EverydaySource()
    return try .init(sources: .init(primary: .init(key: .init(documentID: "B.W24.everyday", revision: 1),
        text: text, profile: selected.manifest.sourceProfile)), registry: selected.identity, mode: mode, budgets: budgets)
}
private func everydayCompiled(_ text: String, mode: MathMode = .display,
                              budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
    let compiler = TeXCompiler(registry: try .w24EverydaySource())
    let outcome = try compiler.compile(everydayRequest(text, mode: mode, budgets: budgets))
    guard case .compiled(let document) = outcome else {
        throw ContractError.invalid("Expected selected everyday source: "
            + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self))
    }
    return document
}
private func relationNode(_ document: ValidatedNotationDocument) throws -> NotationNode {
    try #require(document.draft.nodes.first { $0.negatedRelationIntent != nil })
}

@Test func w24RelationsRetainEveryInvocationDefinitionAndExactOriginalSpan() throws {
    for name in RelationBuiltinDefinition.names {
        for mode in [MathMode.inline, .display] {
            let text = name + " x"
            let document = try everydayCompiled(text, mode: mode)
            let node = try relationNode(document), definition = try RelationBuiltinDefinition(macroName: name)
            #expect(document.schemaVersion == W24Contract.notationSchemaVersion)
            #expect(document.draft.registry == (try W24Contract.sourceRegistry))
            #expect(document.draft.producer == .compatibilityCompiler(revision: W24Contract.compilerProducer))
            #expect(document.draft.sources.primary.text.utf8.elementsEqual(text.utf8))
            #expect(node.kind == .atom(text: definition.logicalText, role: .symbol, atomClass: .relation, variant: .normal))
            #expect(node.negatedRelationIntent == (try NegatedRelationIntent(builtinName: name)))
            #expect(node.origin.spans.count == 1 && node.origin.expansions.count == 1)
            let span = try #require(node.origin.spans.first), expansion = try #require(node.origin.expansions.first)
            #expect(span.start == 0 && span.end == name.utf8.count)
            #expect(try document.draft.sources.primary.slice(span) == name)
            #expect(expansion.invocation == span && expansion.definition == nil)
            #expect(expansion.relationDefinition == definition && expansion.macroName == name)
            #expect(node.origin.recipeID == definition.recipeID)
            #expect(node.fontRecipe == nil && node.compatibilityFace == nil && node.coreText == nil)
        }
    }
}

@Test func w24RelationExpansionBoundaryAndRecoveryUseActualSharedCharges() throws {
    let compiler = TeXCompiler(registry: try .w24EverydaySource())
    let valid = try everydayRequest("x+1")
    let before = try InspectionEncoding.encode(compiler.compile(valid))
    for name in RelationBuiltinDefinition.names {
        let definition = try RelationBuiltinDefinition(macroName: name)
        _ = try everydayCompiled(name, budgets: .init(expansionSteps: definition.expansionSteps))
        let request = try everydayRequest(name, budgets: .init(expansionSteps: definition.expansionSteps - 1))
        guard case .rejected(let diagnostics) = try compiler.compile(request) else {
            Issue.record("Finite relation undercharged its real closure"); continue
        }
        #expect(diagnostics.map(\.code) == [.resourceExhausted])
        let span = try #require(diagnostics.first?.spans.first)
        #expect(span.start == 0 && span.end == name.utf8.count)
        #expect(try InspectionEncoding.encode(compiler.compile(valid)) == before)
    }
    _ = try everydayCompiled(#"\neq\notin\ne"#, budgets: .init(expansionSteps: 11))
    guard case .rejected(let diagnostics) = try compiler.compile(everydayRequest(#"\neq\notin\ne"#,
        budgets: .init(expansionSteps: 10))) else { throw ContractError.invalid("Aggregate expansion budget reset between aliases") }
    #expect(diagnostics.map(\.code) == [.resourceExhausted])
    #expect(try InspectionEncoding.encode(compiler.compile(valid)) == before)
}

@Test func w24RelationDefinitionsChargeUniqueCanonicalKeysOncePerCall() throws {
    let text = #"\neq\notin\neq\ne≠∉"#
    var unique: [SourceKey: SourceDocument] = [:]
    for name in RelationBuiltinDefinition.names {
        for source in try RelationBuiltinDefinition(macroName: name).definitionSources { unique[source.key] = source }
    }
    let cap = text.utf8.count + unique.values.reduce(0) { $0 + $1.text.utf8.count }
    _ = try everydayCompiled(text, budgets: .init(sourceBytes: cap))
    let compiler = TeXCompiler(registry: try .w24EverydaySource())
    let request = try everydayRequest(text, budgets: .init(sourceBytes: cap - 1))
    guard case .rejected(let diagnostics) = try compiler.compile(request) else {
        throw ContractError.invalid("Relation helper definitions were not included in source byte work")
    }
    #expect(diagnostics.map(\.code) == [.resourceExhausted])
    _ = try everydayCompiled(text, budgets: .init(sourceBytes: cap))
}

@Test func w24IntrinsicAlphaRetainsFourBytesExactRecipeAndGenuineNormalReset() throws {
    for text in ["𝛼", #"\mathnormal{𝛼}"#, #"\mathbf{\mathnormal{𝛼}}"#, #"{\scriptstyle 𝛼}_i"#] {
        let document = try everydayCompiled(text)
        let atom = try #require(document.draft.nodes.first { $0.fontRecipe?.id == W24Contract.intrinsicAlphaRecipeID })
        let recipe = try #require(atom.fontRecipe)
        #expect(recipe.logicalText.unicodeScalars.map(\.value) == [0x1D6FC])
        #expect(recipe.physicalScalar == 0x3B1 && recipe.metricScalar == 0x3B1)
        #expect(recipe.requestedAlphabet == .normal && recipe.correction == .raw)
        #expect(document.draft.sources.primary.text.utf8.elementsEqual(text.utf8))
        let span = try #require(atom.origin.spans.first)
        #expect(span.end - span.start == 4)
        #expect(try document.draft.sources.primary.slice(span) == "𝛼")
        #expect(atom.origin.recipeID == "symbol:" + W24Contract.intrinsicAlphaSymbolID)
    }
}

@Test func w24IntrinsicAlphaRefusesOtherAlphabetsAndUnselectedWideGreekWithFreshState() throws {
    let compiler = TeXCompiler(registry: try .w24EverydaySource())
    let valid = try everydayRequest("𝛼+x")
    let before = try InspectionEncoding.encode(compiler.compile(valid))
    for text in [#"\mathbf{𝛼}"#, #"\boldsymbol{𝛼}"#, #"\mathit{𝛼}"#, #"\mathrm{𝛼}"#, "𝛽"] {
        let request = try everydayRequest(text)
        guard case .rejected(let diagnostics) = try compiler.compile(request) else {
            Issue.record("Intrinsic alpha escaped its explicit normal-only contract"); continue
        }
        #expect(diagnostics.map(\.code) == [.unsupportedFeature])
        let span = try #require(diagnostics.first?.spans.first)
        #expect(span.end - span.start == 4)
        #expect(try request.sources.primary.slice(span) == (text == "𝛽" ? "𝛽" : "𝛼"))
        #expect(try InspectionEncoding.encode(compiler.compile(valid)) == before)
    }
}

@Test func w24MixedOperatorsGlueScriptsAndRelationsUseOneValidatedTree() throws {
    let text = #"\int\limits_0^1 f(x)\,dx+\oint f(z)\,dz+\sin x+\lim\nolimits_{x\to0}x+\operatorname*{rank}_i^n A\neq B"#
    for mode in [MathMode.inline, .display] {
        let document = try everydayCompiled(text, mode: mode)
        // W24 selects Authoring's explicit 3mu space, before legacy operator glue.
        let spaces = document.draft.nodes.filter { $0.spaceIntent != nil }
        #expect(spaces.count == 2)
        for space in spaces {
            #expect(space.spaceIntent == .thinMu)
            #expect(space.spaceIntent?.unit == .mu && space.spaceIntent?.value == 3)
            #expect(space.kind == .row([]) && space.glueIntent == nil)
            #expect(space.origin.recipeID == AuthoringContract.spaceRecipeID)
            #expect(space.origin.spans.count == 1)
            let span = try #require(space.origin.spans.first)
            #expect(try document.draft.sources.primary.slice(span) == #"\,"#)
        }
        let lim = try #require(document.draft.nodes.first { $0.operatorIntent?.definitionID == #"\lim"# })
        #expect(lim.operatorIntent?.controls.map(\.kind) == [.nolimits])
        #expect(lim.operatorIntent?.usesLimits(in: mode == .display ? .display : .text) == false)
        #expect(document.draft.nodes.contains { $0.operatorIntent?.definitionID == #"\operatorname*"# })
        #expect(document.draft.nodes.contains { $0.negatedRelationIntent?.kind == .notEqual })
        var pending = [document.draft.root], seen = Set<NodeID>()
        let nodes = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
        while let id = pending.popLast() {
            #expect(seen.insert(id).inserted)
            let node = try #require(nodes[id])
            for span in node.origin.spans { try document.draft.sources.primary.validate(span) }
            pending += node.kind.children
        }
        #expect(seen.count == document.draft.nodes.count)
    }
}

@Test func w24LimitControlsRequireTheOperatorInsideItsFontScopeAndRecover() throws {
    // Pinned Parser.ts accepts controls on op/operatorname, not a font wrapper.
    // Keep the original failed projection witness as an explicit negative input.
    let malformed = [
        #"\boldsymbol{\sin}+\mathit{\lim}\limits_i^n+\operatorname*{r-*}\nolimits_i A+\int_0^1 f(x)\,dx"#,
        #"\mathit{\lim}\limits_i^n"#,
        #"\mathit{\lim}\nolimits_i^n"#,
    ]
    let compiler = TeXCompiler(registry: try .w24EverydaySource())
    for mode in [MathMode.inline, .display] {
        let valid = try everydayRequest(#"\mathit{\lim\limits_i^n}+\sin x"#, mode: mode)
        let outcome = try compiler.compile(valid)
        guard case .compiled = outcome else {
            throw ContractError.invalid("Limit controls inside the font scope must compile")
        }
        let before = try InspectionEncoding.encode(outcome)
        for text in malformed {
            let request = try everydayRequest(text, mode: mode)
            guard case .rejected(let diagnostics) = try compiler.compile(request) else {
                Issue.record("A limit control attached through a font wrapper"); continue
            }
            #expect(diagnostics.map(\.code) == [.invalidSyntax])
            let control = text.contains(#"\limits"#) ? #"\limits"# : #"\nolimits"#
            let range = try #require(text.range(of: control))
            let start = text[..<range.lowerBound].utf8.count
            let span = try #require(diagnostics.first?.spans.first)
            #expect(span.start == start && span.end == start + control.utf8.count)
            #expect(try request.sources.primary.slice(span) == control)
            #expect(try InspectionEncoding.encode(compiler.compile(valid)) == before)
        }
    }
}

@Test func w24SyntaxTextAndOperatorNameSubsetKeepFailuresDistinct() throws {
    let compiler = TeXCompiler(registry: try .w24EverydaySource())
    let valid = try everydayRequest(#"\operatorname{rank} A"#)
    let before = try InspectionEncoding.encode(compiler.compile(valid))
    for (text, code) in [(#"x_\sqrt x"#, Diagnostic.Code.invalidSyntax),
                         (#"\neq\limits_i"#, .invalidSyntax),
                         (#"\operatorname{\neq}"#, .unsupportedFeature),
                         (#"\operatorname{{\notin}}"#, .unsupportedFeature),
                         (#"\text{hello}"#, .unsupportedFeature),
                         (#"\def\foo{x}\foo"#, .unsupportedFeature)] {
        guard case .rejected(let diagnostics) = try compiler.compile(everydayRequest(text)) else {
            Issue.record("Expected an explicit unsupported/syntax outcome"); continue
        }
        #expect(diagnostics.first?.code == code)
        #expect(try InspectionEncoding.encode(compiler.compile(valid)) == before)
    }
}

@Test func w24BindingDoesNotBroadenOldSelectorsOrAcceptForeignRequests() throws {
    for old in [try RegistrySnapshot.w23CommonSource(), try .w23RawDataLiteral(), try .featuresConvergenceDotless()] {
        let compiler = TeXCompiler(registry: old)
        for text in [#"\neq"#, #"\notin"#, "𝛼"] {
            guard case .rejected(let diagnostics) = try compiler.compile(everydayRequest(text, registry: old)) else {
                Issue.record("Frozen selector gained W24 source"); continue
            }
            #expect(diagnostics.map(\.code) == [.unsupportedFeature])
        }
    }
    let compiler = TeXCompiler(registry: try .w24EverydaySource())
    let foreign = try everydayRequest("x", registry: .w23CommonSource())
    guard case .rejected(let diagnostics) = try compiler.compile(foreign) else {
        throw ContractError.invalid("Everyday compiler accepted a foreign source request")
    }
    #expect(diagnostics.map(\.code) == [.resourceMismatch])
}
