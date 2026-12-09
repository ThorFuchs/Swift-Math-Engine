import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

private func rawSourceRequest(_ text: String, registry: RegistrySnapshot, mode: MathMode = .inline,
                              budgets: EngineBudgets = .init()) throws -> CompileRequest {
    try .init(sources: .init(primary: .init(key: .init(documentID: "B22.raw-source", revision: 1),
        text: text, profile: registry.manifest.sourceProfile)), registry: registry.identity, mode: mode, budgets: budgets)
}
private func rawSourceCompiled(_ outcome: CompileOutcome) throws -> ValidatedNotationDocument {
    guard case .compiled(let doc) = outcome else {
        throw ContractError.invalid("Expected real raw-pilot compiled source: " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self))
    }
    return doc
}
private func rawSourceDocument(_ text: String, mode: MathMode = .inline) throws -> ValidatedNotationDocument {
    let registry = try RegistrySnapshot.w23RawDataLiteral()
    return try rawSourceCompiled(TeXCompiler(registry: registry).compile(rawSourceRequest(text, registry: registry, mode: mode)))
}

@Test func w23RawSourceConsumesLiteralPercentAndRetainsEveryOriginalSpanAndBodyOwner() throws {
    let text = "\\htmlData %before\n{test=50%}%after\n{x+y}%outside-no-newline"
    for mode in [MathMode.inline, .display] {
        let doc = try rawSourceDocument(text, mode: mode)
        #expect(doc.schemaVersion == FeatureContract.schemaVersion && doc.draft.atomContractRevision == FeatureContract.revision)
        #expect(doc.draft.registry == (try RawDataContract.sourceRegistry))
        #expect(doc.draft.producer == .compatibilityCompiler(revision: RawDataContract.compilerProducer))
        #expect(doc.draft.sources.primary.profile == RawDataContract.sourceProfile && doc.draft.mode == mode)
        #expect(doc.draft.sources.primary.text.utf8.elementsEqual(text.utf8))
        let wrapper = try #require(doc.draft.nodes.first { $0.rawDataAnnotation != nil })
        let raw = try #require(wrapper.rawDataAnnotation), source = doc.draft.sources.primary
        #expect(try source.slice(raw.invocation) == #"\htmlData"#)
        #expect(try source.slice(raw.rawArgument) == "{test=50%}")
        #expect(try source.slice(raw.rawContent) == "test=50%")
        let expectedAttribute = try RawDataAttribute(name: "data-test", value: "50%")
        #expect(raw.value == "test=50%" && raw.attributes == [expectedAttribute])
        guard case .row(let children) = wrapper.kind else { throw ContractError.invalid("Raw wrapper was a group barrier") }
        #expect(children.count == 1 && wrapper.origin.recipeID == RawDataContract.wrapperRecipeID)
        #expect(wrapper.fontScope == nil && wrapper.mathStyle == nil && wrapper.atomClassOverride == nil)
        let byID = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
        var pending = [doc.draft.root], seen = Set<NodeID>()
        while let id = pending.popLast() {
            #expect(seen.insert(id).inserted)
            let node = try #require(byID[id]); pending += node.kind.children
            for span in node.origin.spans { try source.validate(span) }
        }
        #expect(seen.count == doc.draft.nodes.count)
        #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(doc)) == doc)
    }
}

@Test func w23RawSourceBodyIsTransparentWhileInternalAuthoredGroupsRemainReal() throws {
    let doc = try rawSourceDocument(#"\htmlData{p=50%}{x+}y"#)
    let wrapper = try #require(doc.draft.nodes.first { $0.rawDataAnnotation != nil })
    guard case .row(let one) = wrapper.kind, let bodyID = one.first else { throw ContractError.invalid("Missing transparent body") }
    let body = try #require(doc.draft.nodes.first { $0.id == bodyID })
    guard case .row(let children) = body.kind else { throw ContractError.invalid("Expected original expression row") }
    #expect(children.count == 2)
    let plus = try #require(doc.draft.nodes.first { $0.id == children[1] })
    guard case .atom(_, _, let cls, _) = plus.kind else { throw ContractError.invalid("Missing original plus") }
    #expect(cls == .binary)
    #expect(!doc.draft.nodes.contains { if case .group = $0.kind { return true }; return false })
    let grouped = try rawSourceDocument(#"\htmlData{p=50%}{{x+}}y"#)
    #expect(grouped.draft.nodes.contains { if case .group = $0.kind { return true }; return false })
    // These are source/IR controls. C must execute real x+ sibling spacing;
    // no geometry, native artifact or comparison is asserted here.
}

@Test func w23RawSourceUsesExactOrderedPairsAndRetainsInertLiteralPayloads() throws {
    let text = "\\htmlData{é=one,e\u{301}=two,é=last,comma=x{,}y,eq=a=b,html=<script>50%</script>}{x}"
    let doc = try rawSourceDocument(text), wrapper = try #require(doc.draft.nodes.first { $0.rawDataAnnotation != nil })
    let raw = try #require(wrapper.rawDataAnnotation)
    let expected = try [RawDataAttribute(name: "data-é", value: "last"), .init(name: "data-e\u{301}", value: "two"),
        .init(name: "data-comma", value: "x,y"), .init(name: "data-eq", value: "a=b"),
        .init(name: "data-html", value: "<script>50%</script>")]
    #expect(raw.attributes == expected && Set(raw.attributes).count == 5)
    #expect(raw.attributes[0].name.utf8.elementsEqual("data-é".utf8))
    #expect(raw.attributes[1].name.utf8.elementsEqual("data-e\u{301}".utf8))
    #expect(raw.attributes[0].name.utf8.elementsEqual(raw.attributes[1].name.utf8) == false)
    #expect(raw.value.contains("{,}") && raw.value.contains("50%"))
    // No HTML/CSS/URL/JS application or callback is part of this path.
}

@Test func w23RawSourceConsumesOnlyItsTwoArgumentsAndRetainsNestedStyleAndLimits() throws {
    for text in [#"\htmlData=x+y"#, #"\htmlData{p=1}x+y"#, #"\htmlData{p=1}{}y"#,
                 #"\htmlData{p=50%}{\htmlData{q=20%}{x}}+y"#,
                 #"{\scriptstyle\htmlData{p=1}{\sum\limits_i^n i}}+x"#,
                 #"\mathbf{\htmlData{p=1}{A}}+x"#] {
        let doc = try rawSourceDocument(text)
        #expect(doc.draft.nodes.contains { $0.rawDataAnnotation != nil })
        for wrapper in doc.draft.nodes where wrapper.rawDataAnnotation != nil {
            guard case .row(let children) = wrapper.kind else { throw ContractError.invalid("Missing original body") }
            #expect(children.count == 1)
        }
    }
    let doc = try rawSourceDocument(#"{\scriptstyle\htmlData{p=1}{\sum\limits_i^n i}}+x"#)
    #expect(doc.draft.nodes.contains { $0.mathStyle == .script })
    #expect(doc.draft.nodes.contains { $0.operatorIntent?.controls.last?.kind == .limits })
    #expect(doc.draft.nodes.contains { if case .scripts(_, _, _, .operatorDefault) = $0.kind { return true }; return false })
}

@Test func w23RawSourceKeepsMainUntrustedAndRejectsCrossProfileOrRegistry() throws {
    let raw = try RegistrySnapshot.w23RawDataLiteral(), main = try RegistrySnapshot.w23CommonSource()
    let compiler = TeXCompiler(registry: raw), mainCompiler = TeXCompiler(registry: main)
    #expect(compiler.producerRevision == RawDataContract.compilerProducer && mainCompiler.producerRevision == W23Contract.compilerProducer)
    let text = #"\htmlData{p=50%}{x}"#
    for request in [try rawSourceRequest(text, registry: main), try rawSourceRequest(text, registry: raw)] {
        let outcome = try (request.registry == main.identity ? compiler : mainCompiler).compile(request)
        guard case .rejected(let errors) = outcome else { Issue.record("Cross selection accepted"); continue }
        #expect(errors.map(\.code) == [.resourceMismatch])
    }
    let mainInput = try rawSourceRequest(#"\htmlData{p=1}{x}"#, registry: main)
    guard case .rejected(let errors) = try mainCompiler.compile(mainInput) else { throw ContractError.invalid("Main trust policy opened") }
    #expect(errors.map(\.code) == [.unsupportedFeature])
    let proper = try rawSourceRequest("x", registry: raw)
    let wrong = try CompileRequest(sources: .init(primary: .init(key: proper.sources.primary.key, text: "x", profile: .katex0191)),
        registry: raw.identity, mode: proper.mode)
    guard case .rejected(let mismatch) = try compiler.compile(wrong) else { throw ContractError.invalid("Wrong raw profile accepted") }
    #expect(mismatch.map(\.code) == [.resourceMismatch])
}

@Test func w23RawSourceHasExplicitSyntaxExpansionNameAndEOFBoundariesWithFreshState() throws {
    let registry = try RegistrySnapshot.w23RawDataLiteral(), compiler = TeXCompiler(registry: registry)
    let good = try rawSourceRequest(#"\htmlData{p=50%}{x}"#, registry: registry)
    let before = try InspectionEncoding.encode(compiler.compile(good))
    let cases: [(String, Diagnostic.Code)] = [
        (#"\htmlData{p=50%"#, .invalidSyntax), (#"\htmlData{p=1}"#, .invalidSyntax),
        (#"\htmlData{missing}{x}"#, .invalidSyntax), (#"\htmlData{}{x}"#, .invalidSyntax),
        (#"x_\htmlData{p=1}{x}"#, .invalidSyntax), (#"x_\sqrt x"#, .invalidSyntax), //canonical g15-f09
        (#"\htmlData{p=\macro}{x}"#, .unsupportedFeature), (#"\htmlData{p=~}{x}"#, .unsupportedFeature),
        (#"\htmlData%missing-leading-raw-argument"#, .unsupportedFeature),
        (#"\htmlData{a b=x}{x}"#, .unsupportedFeature), (#"\htmlStyle{width:50%;}{x}"#, .unsupportedFeature),
        (#"\htmlData{bad}{\unimplemented}"#, .unsupportedFeature) //original-body error precedes pair grammar
    ]
    for (text, code) in cases {
        guard case .rejected(let errors) = try compiler.compile(rawSourceRequest(text, registry: registry)) else {
            Issue.record("Expected exact raw policy/syntax failure"); continue
        }
        #expect(errors.first?.code == code)
        #expect(try InspectionEncoding.encode(compiler.compile(good)) == before)
    }
}

@Test func w23RawSourcePreservesExactLexicalWorkAndMetadataAndCombinedExpansionCaps() throws {
    let registry = try RegistrySnapshot.w23RawDataLiteral(), compiler = TeXCompiler(registry: registry)
    let exact = try rawSourceRequest(#"\htmlData{p=1}{x}"#, registry: registry, budgets: .init(tokens: 9))
    #expect(try rawSourceCompiled(compiler.compile(exact)).draft.nodes.contains { $0.rawDataAnnotation != nil })
    let repeated = String(repeating: "a", count: 40)
    for (text, budgets) in [
        (#"\htmlData{p=1}{x}"#, EngineBudgets(tokens: 8)),
        (#"\htmlData{p=1}{\htmlData{q=2}{x}}"#, EngineBudgets(expansionSteps: 1)),
        ("\\htmlData{p=" + repeated + "}{x}", EngineBudgets(sourceBytes: 60)), //source fits; retained metadata does not
        (#"\htmlData{p=1}{x}"#, EngineBudgets(nodes: 1)),
        (#"\htmlData{p=1}{x}"#, EngineBudgets(depth: 2))
    ] {
        guard case .rejected(let errors) = try compiler.compile(rawSourceRequest(text, registry: registry, budgets: budgets)) else {
            Issue.record("Raw work was hidden from its finite accounts"); continue
        }
        #expect(errors.first?.code == .resourceExhausted)
    }
}

@Test func w23RawSourceOrdinaryMathRetainsCommonNodeBytesAndPerCallIsolation() async throws {
    let raw = try RegistrySnapshot.w23RawDataLiteral(), main = try RegistrySnapshot.w23CommonSource()
    for text in [#"\sqrt[3]{\frac{\alpha}{x_i}}"#, #"\sum\limits_i^n i"#, #"\mathbf{A}+α"#] {
        let a = try rawSourceCompiled(TeXCompiler(registry: raw).compile(rawSourceRequest(text, registry: raw)))
        let b = try rawSourceCompiled(TeXCompiler(registry: main).compile(rawSourceRequest(text, registry: main)))
        #expect(try InspectionEncoding.encode(a.draft.nodes) == InspectionEncoding.encode(b.draft.nodes))
        #expect(a.draft.root == b.draft.root && a.draft.registry != b.draft.registry && a.draft.producer != b.draft.producer)
        #expect(a.draft.nodes.allSatisfy { $0.rawDataAnnotation == nil })
    }
    let requestA = try rawSourceRequest(#"\htmlData{p=50%}{x}"#, registry: raw)
    let requestB = try rawSourceRequest(#"\htmlData{q=25%}{\sqrt[3]{y}}"#, registry: raw)
    let expectedA = try InspectionEncoding.encode(TeXCompiler(registry: raw).compile(requestA))
    let expectedB = try InspectionEncoding.encode(TeXCompiler(registry: raw).compile(requestB))
    async let a = InspectionEncoding.encode(TeXCompiler(registry: raw).compile(requestA))
    async let b = InspectionEncoding.encode(TeXCompiler(registry: raw).compile(requestB))
    let results = try await (a, b)
    #expect(results.0 == expectedA && results.1 == expectedB)
}
