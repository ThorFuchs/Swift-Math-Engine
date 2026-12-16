import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

// Executed B02 research: Parser.ts 286-307/474-477/539-547/777-802,
// MacroExpander.ts 122-218, genfrac.ts 234-243, sqrt.ts 11-25, op.ts 194-203,
// all at 6ea2dc97188f0cc282e05a9690418ae7fe5457ba. Oracle options and actual
// public/internal observations are recorded separately from these native tests.
private func boundaryRequest(_ source: String, mode: MathMode = .display) throws -> CompileRequest {
    try .init(sources: .init(primary: .init(key: .init(documentID: "B02-boundary", revision: 12),
        text: source, profile: .katex019)), registry: RegistrySnapshot.firstSliceIdentity, mode: mode)
}
private func boundaryDocument(_ source: String, mode: MathMode = .display) throws -> ValidatedNotationDocument {
    guard case .compiled(let notation) = try TeXCompiler(registry: .firstSlice()).compile(boundaryRequest(source, mode: mode)) else {
        throw ContractError.invalid("Expected audited success: " + source)
    }
    return notation
}
private func boundaryErrors(_ source: String) throws -> [Diagnostic] {
    let request = try boundaryRequest(source)
    guard case .rejected(let diagnostics) = try TeXCompiler(registry: .firstSlice()).compile(request) else {
        throw ContractError.invalid("Expected audited rejection: " + source)
    }
    for diagnostic in diagnostics { for span in diagnostic.spans { try request.sources.primary.validate(span) } }
    return diagnostics
}
private func lookup(_ notation: ValidatedNotationDocument, _ id: NodeID) throws -> NotationNode {
    try #require(notation.draft.nodes.first { $0.id == id })
}

@Test func primitiveFunctionsRequireTheirPinnedEligibilityAndAuthoredBraces() throws {
    for mode in [MathMode.inline, .display] {
        for source in ["x^\\sqrt{x}", "x_\\sum", "\\sqrt\\sqrt{x}", "\\sqrt\\sum", "x_\\sqrt x"] {
            let request = try boundaryRequest(source, mode: mode)
            guard case .rejected(let diagnostics) = try TeXCompiler(registry: .firstSlice()).compile(request) else {
                Issue.record("Pinned disallowed primitive function compiled: \(source)"); continue
            }
            #expect(diagnostics.first?.code == .invalidSyntax)
            let diagnostic = try #require(diagnostics.first)
            let span = try #require(diagnostic.spans.first)
            let spelling = try request.sources.primary.slice(span)
            // Control-word locations include consumed trailing whitespace at the pin.
            #expect(["\\sqrt", "\\sqrt ", "\\sum"].contains(spelling))
        }
        for source in ["x^\\frac12", "\\sqrt\\frac12", "x^{\\sqrt{x}}", "x_{\\sum}", "\\sqrt{\\sqrt{x}}", "\\sqrt{\\sum}"] {
            _ = try boundaryDocument(source, mode: mode)
        }
    }
    let unicode = "x% 😀\n^\\sqrt{x}"
    let error = try #require(boundaryErrors(unicode).first)
    let span = try #require(error.spans.first)
    let source = try boundaryRequest(unicode).sources.primary
    #expect(try source.slice(span) == "\\sqrt")
    #expect(try source.utf16Range(span).lowerBound == span.start - 2) // Supplementary scalar in discarded comment.
}

@Test func requiredScannedArgumentsDoNotConsumeAdjacentOuterExpressions() throws {
    let notation = try boundaryDocument("\\frac{x}{2}1")
    guard case .row(let children) = try lookup(notation, notation.draft.root).kind else {
        Issue.record("Trailing atom was consumed as a fraction argument"); return
    }
    #expect(children.count == 2)
    guard case .fraction = try lookup(notation, children[0]).kind else { Issue.record("Missing fraction"); return }
    #expect(try lookup(notation, children[1]).kind == .atom(text: "1", role: .number, atomClass: .ordinary, variant: .normal))
    let script = try boundaryDocument("\\frac1x^2")
    guard case .scripts(let base, nil, _, .side) = try lookup(script, script.draft.root).kind else {
        Issue.record("External script did not attach to the completed fraction"); return
    }
    guard case .fraction = try lookup(script, base).kind else { Issue.record("Wrong script base"); return }
    for source in ["\\frac12", "\\frac{1}{2}", "\\frac1{\\sqrt{1+x^2}}", "\\frac{}{}"] { _ = try boundaryDocument(source) }
    for source in ["\\frac{x}", "\\frac", "\\frac\\sqrt{x}2", "\\frac\\frac12x"] {
        #expect(try boundaryErrors(source).first?.code == .invalidSyntax)
    }
}

@Test func emptyRootIndexPreservesPresenceAndScannedBodyDispatch() throws {
    for (source, present) in [("\\sqrt12", false), ("\\sqrt[]12", true)] {
        let notation = try boundaryDocument(source)
        guard case .row(let children) = try lookup(notation, notation.draft.root).kind,
              case .radical(let body, let index) = try lookup(notation, children[0]).kind else {
            Issue.record("Root consumed the wrong outer token boundary"); continue
        }
        #expect(children.count == 2)
        #expect((index != nil) == present)
        if let index {
            let indexNode = try lookup(notation, index)
            #expect(try notation.draft.sources.primary.slice(indexNode.origin.spans[0]) == "[]")
            guard case .group(let empty) = indexNode.kind else { Issue.record("Index presence lost"); continue }
            #expect(try lookup(notation, empty).kind == .row([]))
            guard case .group = try lookup(notation, body).kind else { Issue.record("Present-empty option did not select scanned body"); continue }
        } else {
            #expect(try lookup(notation, body).kind == .atom(text: "1", role: .number, atomClass: .ordinary, variant: .normal))
        }
    }
    let indexed = try boundaryDocument("\\sqrt[2]x")
    guard case .radical(let body, let index) = try lookup(indexed, indexed.draft.root).kind,
          let index else { Issue.record("Root index missing"); return }
    #expect(try indexed.draft.sources.primary.slice(lookup(indexed, index).origin.spans[0]) == "[2]")
    #expect(try indexed.draft.sources.primary.slice(lookup(indexed, body).origin.spans[0]) == "x")
    _ = try boundaryDocument("\\sqrt[]{\\sqrt{x}}")
    _ = try boundaryDocument("\\sqrt[]\\sum") // Empty-present selects ordinary scanning; no-index primitive rejects sum.
    _ = try boundaryDocument("\\sqrt[{2}]{x}")
    #expect(try boundaryErrors("\\sqrt[]\\sqrt{x}").first?.code == .invalidSyntax)
    #expect(try boundaryErrors("\\sqrt[2{x}").first?.code == .invalidSyntax)
    // Pin accepts this protected closing bracket, but ']' is not in our registry.
    #expect(try boundaryErrors("\\sqrt[{x]}]{x}").first?.code == .unsupportedFeature)
}

@Test func sumAndScriptIntentStaySeparateFromUnadmittedPostfixControls() throws {
    for mode in [MathMode.inline, .display] {
        let notation = try boundaryDocument("\\sum_{n=1}^{N}a_n", mode: mode)
        guard case .row(let children) = try lookup(notation, notation.draft.root).kind,
              case .scripts(let base, let lower, let upper, .operatorDefault) = try lookup(notation, children[0]).kind else {
            Issue.record("Sum bounds/body relationship changed"); continue
        }
        #expect(children.count == 2 && lower != nil && upper != nil)
        #expect(try lookup(notation, base).kind == .largeOperator(symbolID: "sum", text: "∑", limits: .display))
        #expect(notation.draft.mode == mode)
        _ = try boundaryDocument("x_1^2", mode: mode)
        _ = try boundaryDocument("x^2_1", mode: mode)
    }
    for source in ["x^2^1", "x^", "\\sum_1^2^1"] { #expect(try boundaryErrors(source).first?.code == .invalidSyntax) }
    // Both reference-valid and reference-invalid controls remain the same explicit
    // native admission boundary. No reference expectation is a native assertion.
    for source in ["\\sum\\limits_{n=1}^{N}a_n", "\\sum\\nolimits^2_1", "x\\limits"] {
        #expect(try boundaryErrors(source).first?.code == .unsupportedFeature)
    }
    // KaTeX does not define \displaylimits.
    #expect(try boundaryErrors("\\displaylimits").first?.code == .invalidSyntax)
}

@Test func repeatCompilationIsDeterministicWithoutPersistentParserState() throws {
    let compiler = try TeXCompiler(registry: .firstSlice())
    let request = try boundaryRequest("\\sqrt[]{x^2}")
    let first = try InspectionEncoding.encode(compiler.compile(request))
    _ = try compiler.compile(boundaryRequest("\\sqrt\\sqrt{x}"))
    let second = try InspectionEncoding.encode(compiler.compile(request))
    #expect(first == second) // Output determinism/state isolation; never a cache-hit assertion.
}
