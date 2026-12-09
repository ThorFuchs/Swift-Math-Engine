import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
@testable import SwiftMathNotation
import SwiftMathTeX

private func practicalCandidateRequest(_ text: String, mode: MathMode = .display,
                                       budgets: EngineBudgets = .init()) throws -> CompileRequest {
    try .init(sources: .init(primary: .init(key: .init(documentID: "W24.candidate.source", revision: 1),
        text: text, profile: W23Contract.sourceProfile)), registry: W23Contract.sourceRegistry,
        mode: mode, budgets: budgets)
}

private func practicalCandidateDocument(_ text: String, mode: MathMode = .display,
                                        budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
    let compiler = TeXCompiler(registry: try .w23CommonSource())
    let outcome = try compiler.compile(practicalCandidateRequest(text, mode: mode, budgets: budgets))
    guard case .compiled(let document) = outcome else {
        throw ContractError.invalid("Expected existing selected operator source witness: "
            + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self))
    }
    return document
}

@Test func w24CandidateNamedSourceKeepsLabelsSpansAndFrozenProjectionBoundary() throws {
    // Existing source grammar + candidate logical helper, NOT a new selected
    // projection or native assertion. The old W23 public refusal stays frozen.
    for mode in [MathMode.inline, .display] {
        let document = try practicalCandidateDocument(#"\sin x+\lim\limits_{x\to0}f(x)"#, mode: mode)
        let nodes = document.draft.nodes.filter { $0.operatorIntent != nil }
        #expect(nodes.count == 2)
        var remaining = 6
        for node in nodes {
            let values = try OpenTypeLogicalScalars.namedOperator(node, remaining: &remaining)
            #expect(values == (node.operatorIntent?.definition?.logicalText.unicodeScalars.map(\.value)))
            #expect(node.origin.spans.count == 1)
            for span in node.origin.spans { try document.draft.sources.primary.validate(span) }
        }
        #expect(remaining == 0)
        #expect(document.draft.producer == .compatibilityCompiler(revision: W23Contract.compilerProducer))
        #expect(throws: OpenTypeProjectionFailure.self) {
            try OpenTypeSemanticProjector().project(document, profile: .openTypeW23)
        }
    }
}

@Test func w24CandidateCustomNameRetainsStructuredBodyAndNormalization() throws {
    let source = #"\operatorname*{r-*}\limits_i^n x"#
    let document = try practicalCandidateDocument(source)
    let owner = try #require(document.draft.nodes.first { $0.operatorIntent?.definitionID == #"\operatorname*"# })
    let leaves = document.draft.nodes.filter { $0.operatorNameAtom != nil }
    #expect(leaves.count == 3)
    #expect(leaves.allSatisfy { $0.operatorNameAtom?.owner == owner.id })
    #expect(owner.operatorIntent?.controls.map(\.kind) == [.limits])
    var actual: [UInt32] = [], remaining = 3
    for leaf in leaves {
        actual += try OpenTypeLogicalScalars.operatorNameAtom(leaf, remaining: &remaining)
        #expect(leaf.origin.spans.count == 1)
        for span in leaf.origin.spans { try document.draft.sources.primary.validate(span) }
    }
    #expect(actual == [0x72, 0x2D, 0x2A] && remaining == 0)
    guard case .row(let body) = owner.kind else { throw ContractError.invalid("Name owner lost its body") }
    #expect(body.count == 1)
    #expect(document.draft.nodes.contains { node in
        if case .scripts(let base, _, _, .operatorDefault) = node.kind { return base == owner.id }; return false
    })
    #expect(try document.draft.sources.primary.slice(owner.origin.spans[0]) == #"\operatorname*{r-*}\limits"#)
}

@Test func w24CandidateOperatorRejectionsKeepOriginalStateAndBudget() throws {
    let compiler = TeXCompiler(registry: try .w23CommonSource())
    let valid = try practicalCandidateRequest(#"\lim\nolimits_i^n x+\sin y"#)
    let before = try InspectionEncoding.encode(compiler.compile(valid))
    for (text, budgets, code) in [
        (#"\operatorname{"#, EngineBudgets(), Diagnostic.Code.invalidSyntax),
        (#"x_\operatorname{rank}"#, EngineBudgets(), .invalidSyntax),
        (#"\operatorname{rank}"#, EngineBudgets(expansionSteps: 1), .resourceExhausted),
        (#"\neq"#, EngineBudgets(), .unsupportedFeature),
        (#"\notin"#, EngineBudgets(), .unsupportedFeature),
        ("𝛼", EngineBudgets(), .unsupportedFeature)
    ] {
        let request = try practicalCandidateRequest(text, budgets: budgets)
        guard case .rejected(let diagnostics) = try compiler.compile(request) else {
            Issue.record("Frozen context accepted an unadmitted/invalid/exhausted witness"); continue
        }
        #expect(diagnostics.first?.code == code)
        for span in diagnostics.flatMap(\.spans) { try request.sources.primary.validate(span) }
        #expect(try InspectionEncoding.encode(compiler.compile(valid)) == before)
    }
}

@Test func w24CandidateNamedScopesFollowActualNestedTreeWithoutTextFlattening() throws {
    let source = #"\boldsymbol{\sin+\mathrm{\lim}}+\mathit{\sin}"#
    let document = try practicalCandidateDocument(source)
    let scopes = try OpenTypeOperatorScopes.alphabets(document)
    let named = document.draft.nodes.filter { $0.operatorIntent?.definition?.kind == .builtInName }
    #expect(named.count == 3 && scopes.count == 3)
    let actual = named.compactMap { scopes[$0.id] }
    #expect(actual == [.boldSymbol, .roman, .textItalic])
    var remaining = 9
    let labels = try named.map { node in
        try OpenTypeLogicalScalars.namedOperator(node, alphabet: scopes[node.id], remaining: &remaining)
    }
    #expect(labels == [[0x1D42C, 0x1D422, 0x1D427], [0x6C, 0x69, 0x6D], [0x73, 0x69, 0x6E]])
    #expect(remaining == 0)
    #expect(document.draft.sources.primary.text.utf8.elementsEqual(source.utf8))
}

@Test func w24CandidateNamedScopesRespectOriginalTableCellBoundary() throws {
    let document = try practicalCandidateDocument(#"\boldsymbol{\begin{matrix}\sin&\mathbf{\lim}\end{matrix}}"#)
    let scopes = try OpenTypeOperatorScopes.alphabets(document)
    let labels = document.draft.nodes.filter { $0.operatorIntent?.definition?.kind == .builtInName }
    #expect(labels.count == 2)
    let sin = try #require(labels.first { $0.operatorIntent?.definitionID == #"\sin"# })
    let lim = try #require(labels.first { $0.operatorIntent?.definitionID == #"\lim"# })
    #expect(scopes[sin.id] == nil)
    #expect(scopes[lim.id] == .bold)
    var remaining = 6
    #expect(try OpenTypeLogicalScalars.namedOperator(sin, alphabet: scopes[sin.id], remaining: &remaining)
        == [0x73, 0x69, 0x6E])
    #expect(try OpenTypeLogicalScalars.namedOperator(lim, alphabet: scopes[lim.id], remaining: &remaining)
        == [0x6C, 0x69, 0x6D])
    #expect(remaining == 0)
}
