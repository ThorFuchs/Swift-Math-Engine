import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathContractFixtures
@testable import SwiftMathTeX

private func request(_ text: String, mode: MathMode = .display,
                     budgets: EngineBudgets = .init()) throws -> CompileRequest {
    try .init(sources: .init(primary: .init(key: .init(documentID: "B-test", revision: 4),
        text: text, profile: .katex019)), registry: RegistrySnapshot.firstSliceIdentity, mode: mode, budgets: budgets)
}
private func compiled(_ text: String, mode: MathMode = .display) throws -> ValidatedNotationDocument {
    guard case .compiled(let value) = try TeXCompiler(registry: .firstSlice()).compile(request(text, mode: mode)) else {
        throw ContractError.invalid("Expected real compilation: " + text)
    }
    return value
}
private func rejection(_ text: String, budgets: EngineBudgets = .init()) throws -> [Diagnostic] {
    guard case .rejected(let diagnostics) = try TeXCompiler(registry: .firstSlice()).compile(request(text, budgets: budgets)) else {
        throw ContractError.invalid("Expected rejection: " + text)
    }
    #expect(diagnostics.contains { $0.severity == .error })
    for diagnostic in diagnostics { for span in diagnostic.spans { try request(text).sources.primary.validate(span) } }
    return diagnostics
}

// Comparison ignores only document-local IDs, producer and recipe metadata. The
// exact node vocabulary, roles/styles/attachments and byte ranges must agree.
private func tree(_ document: ValidatedNotationDocument) throws -> [String] {
    let nodes = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
    var stack = [document.draft.root]
    var result: [String] = []
    while let id = stack.popLast() {
        let node = try #require(nodes[id])
        let label: String
        switch node.kind {
        case .atom(let t, let r, let c, let v): label = "atom:\(t):\(r):\(c):\(v)"
        case .row(let ids): label = "row:\(ids.count)"
        case .group: label = "group"
        case .fraction(_, _, let s, let b): label = "fraction:\(s):\(b)"
        case .radical(_, let i): label = "radical:\(i != nil)"
        case .scripts(_, let l, let u, let p): label = "scripts:\(l != nil):\(u != nil):\(p)"
        case .largeOperator(let s, let t, let l): label = "operator:\(s):\(t):\(l)"
        case .table(let rows, let intent): label = "table:\(intent.environment.rawValue):\(rows.map(\.count))"
        }
        result.append(label + ":" + node.origin.spans.map { "\($0.start)..<\($0.end)" }.joined(separator: ","))
        stack.append(contentsOf: node.kind.children.reversed())
    }
    return result
}

@Test func realSourceMatchesIndependentNotationFixtures() throws {
    let compiler = try TeXCompiler(registry: .firstSlice())
    for id in ["g00-f03", "g00-f05"] {
        let fixed = try ContractFixtures.notation(fixtureID: id)
        let input = try CompileRequest(sources: fixed.draft.sources, registry: fixed.draft.registry, mode: fixed.draft.mode)
        guard case .compiled(let actual) = try compiler.compile(input) else { Issue.record("Source rejected: \(id)"); continue }
        #expect(try tree(actual) == tree(fixed))
        #expect(actual.draft.sources == fixed.draft.sources)
        #expect(actual.draft.producer == .compatibilityCompiler(revision: TeXCompiler.revision))
        #expect(actual.draft.nodes.allSatisfy { $0.origin.expansions.isEmpty && $0.origin.recipeID != nil })
        #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(actual)) == actual)
    }
}

@Test func lexerPreservesPinnedControlWordsTriviaAndScalarRanges() throws {
    let lexer = TeXLexer(bytes: Array("\\sum \t n% 😀\n=1𝛼x\u{301}".utf8), tokenBudget: 20)
    let tokens = try lexer.scan()
    #expect(tokens.map { lexer.spelling($0) } == ["\\sum", "n", "=", "1", "𝛼", "x\u{301}"])
    #expect(tokens[0].range == 0..<7)
    #expect(tokens[0].spellingRange == 0..<4)
    let source = SourceDocument(key: .init(documentID: "unicode", revision: 1), text: #"x𝛼\foo"#, profile: .katex019)
    let diagnostic = try #require(rejection(source.text).first)
    #expect(diagnostic.code == .invalidSyntax)
    #expect(diagnostic.spans.first?.start == 5)
    #expect(diagnostic.spans.first?.end == 9)
    #expect(try source.utf16Range(source.span(5..<9)) == 3..<7)
    #expect(try rejection("\\sqrtx").first?.code == .invalidSyntax)
    #expect(try rejection("\\sum@x").first?.code == .invalidSyntax)
    #expect(try rejection("\\").first?.code == .invalidSyntax)
    #expect(try rejection("x\u{e000}").first?.code == .invalidSyntax)
    #expect(try rejection("%\u{301}x\n").first?.code == .unsupportedFeature) // Accented percent is not a comment token.
}

@Test func argumentScanningMatchesPinnedFractionAndPrimitiveRootDistinction() throws {
    for source in ["\\frac12", "\\frac 1 2", "\\frac{1} {2}", "\\sqrt x", "\\sqrt\\frac12",
                   "\\sqrt[2]x", "\\sqrt[{2}]{x}", "{}", "", "^2", "x_1^2", "x^2_1", "x^{}"] {
        _ = try compiled(source)
    }
    // frac scans one unexpanded token, so an unbraced function cannot consume
    // the following outer tokens. sqrt without an index uses primitive parsing.
    for source in ["\\frac\\sqrt{x}2", "\\sqrt[2]\\frac12", "\\frac{1}", "\\sqrt", "\\sqrt[2",
                   "{x", "x}", "x^^2", "x^1^2", "x_1_2", "x^", "x^}", "\\frac}x"] {
        #expect(try rejection(source).first?.code == .invalidSyntax)
    }
}

@Test func unsupportedMacrosAndRegistryMismatchNeverCompileOrLeakState() throws {
    // Commands that KaTeX does not define either are its "Undefined control sequence".
    for text in ["\\x", "\\Fraction{1}{2}"] {
        #expect(try rejection(text).first?.code == .invalidSyntax)
        #expect(try rejection(text).first?.message.hasPrefix("Undefined control sequence: ") == true)
    }
    for text in ["\\limits", "\\sum\\limits_1"] {
        #expect(try rejection(text).first?.code == .unsupportedFeature)
    }
    let compiler = try TeXCompiler(registry: .firstSlice())
    let input = try request("x")
    let other = RegistryIdentity(revision: "other", digest: input.registry.digest)
    let mismatched = try CompileRequest(sources: input.sources, registry: other, mode: input.mode)
    guard case .rejected(let errors) = try compiler.compile(mismatched) else { Issue.record("Mismatched registry compiled"); return }
    #expect(errors.first?.code == .resourceMismatch)
    _ = try compiled("x")
    let definitions = SourceArchive(primary: input.sources.primary, definitions: [
        .init(key: .init(documentID: "defs", revision: 1), text: "x", profile: .katex019)])
    guard case .rejected(let macroErrors) = try compiler.compile(.init(sources: definitions, registry: input.registry, mode: .display)) else {
        Issue.record("Unadmitted definitions compiled"); return
    }
    #expect(macroErrors.first?.code == .unsupportedFeature)
}

@Test func sourceTokensNodesAndDepthAreBoundedWithoutRecoverySuccess() throws {
    #expect(try rejection("x+x", budgets: .init(tokens: 2)).first?.code == .resourceExhausted)
    #expect(try rejection("x+x", budgets: .init(nodes: 2)).first?.code == .resourceExhausted)
    #expect(try rejection("{{x}}", budgets: .init(depth: 2)).first?.code == .resourceExhausted)
    let deep = String(repeating: "{", count: 500) + "x" + String(repeating: "}", count: 500)
    #expect(try rejection(deep, budgets: .init(depth: 10_000)).first?.code == .resourceExhausted)
    #expect(throws: ContractError.limitExceeded("sourceBytes")) { try request("xxx", budgets: .init(sourceBytes: 2)) }
    // No expansion is performed by these direct declarations; maxExpand=1 is enough.
    guard case .compiled = try TeXCompiler(registry: .firstSlice()).compile(request("\\sqrt{x}", budgets: .init(expansionSteps: 1))) else {
        Issue.record("Direct command incorrectly charged as a macro expansion"); return
    }
}

@Test func modeAndExactSourceRemainRequestIdentity() throws {
    let inline = try compiled(" \\sum_{n=1}^{N}a_n % comment\n", mode: .inline)
    #expect(inline.draft.mode == .inline)
    #expect(inline.draft.sources.primary.text.utf8.elementsEqual(" \\sum_{n=1}^{N}a_n % comment\n".utf8))
    #expect(inline.draft.nodes.contains { if case .largeOperator(_, _, .display) = $0.kind { return true }; return false })
}
