import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

private func commonRequest(_ text: String, registry: RegistrySnapshot, mode: MathMode = .display,
                           budgets: EngineBudgets = .init()) throws -> CompileRequest {
    try .init(sources: .init(primary: .init(key: .init(documentID: "B22.common", revision: 1),
        text: text, profile: registry.manifest.sourceProfile)), registry: registry.identity, mode: mode, budgets: budgets)
}
private func commonCompiled(_ outcome: CompileOutcome) throws -> ValidatedNotationDocument {
    guard case .compiled(let document) = outcome else {
        throw ContractError.invalid("B22 expected compiled common-source witness: " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self))
    }
    return document
}

@Test func w23CommonCompilerUsesExactNewBindingAndRetainsNotationEight() throws {
    let registry = try RegistrySnapshot.w23CommonSource(), compiler = TeXCompiler(registry: registry)
    #expect(compiler.producerRevision == W23Contract.compilerProducer)
    let examples = [#"\sqrt[3]{\frac{\alpha}{x_i}}"#, #"\sum_{i=0}^{n}i+\prod_j x_j+\int_0^1 x"#,
                    #"\left(\mathbf{A}+α+\varGamma\right)"#, #"\overlinesegment{x_i}+\underlinesegment{y}"#,
                    #"\begin{matrix}x&\sqrt[3]{y}\\\frac{a}{b}&\sum_i^n i\end{matrix}"#]
    for text in examples {
        for mode in [MathMode.inline, .display] {
            let request = try commonRequest(text, registry: registry, mode: mode)
            let document = try commonCompiled(compiler.compile(request))
            #expect(document.schemaVersion == FeatureContract.schemaVersion)
            #expect(document.draft.atomContractRevision == FeatureContract.revision)
            #expect(document.draft.producer == .compatibilityCompiler(revision: W23Contract.compilerProducer))
            #expect(document.draft.registry == registry.identity && document.draft.sources == request.sources)
            #expect(document.draft.sources.primary.profile == .katex0191)
            #expect(document.budgets == request.budgets && document.draft.mode == mode)
            var pending = [document.draft.root], seen = Set<NodeID>()
            let nodes = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
            while let id = pending.popLast() {
                #expect(seen.insert(id).inserted)
                let node = try #require(nodes[id])
                for span in node.origin.spans { try request.sources.primary.validate(span) }
                pending += node.kind.children
            }
            #expect(seen.count == document.draft.nodes.count)
        }
    }
}

@Test func w23CommonCompilerPreservesOriginalTreeBytesWithoutRelabellingOldOutcomes() throws {
    let oldRegistry = try RegistrySnapshot.featuresConvergenceDotless(), newRegistry = try RegistrySnapshot.w23CommonSource()
    let oldCompiler = TeXCompiler(registry: oldRegistry), newCompiler = TeXCompiler(registry: newRegistry)
    for text in [#"\sqrt[3]{\frac{\alpha}{x_i}}"#, #"\sum\limits_{i=0}^{n}i+\int\nolimits_0^1 x"#,
                 #"\mathbf{A}+α+\varGamma+\imath"#, #"\genfrac{(}{)}{1pt}{0}{a}{b}"#,
                 #"\begin{matrix}a&b\\c&d\end{matrix}"#] {
        let oldRequest = try commonRequest(text, registry: oldRegistry), newRequest = try commonRequest(text, registry: newRegistry)
        let old = try commonCompiled(oldCompiler.compile(oldRequest)), new = try commonCompiled(newCompiler.compile(newRequest))
        // Compare the entire original node/origin/intent array, never mutate an
        // old outcome or stamp it with a new producer/profile/card.
        #expect(try InspectionEncoding.encode(old.draft.nodes) == InspectionEncoding.encode(new.draft.nodes))
        #expect(old.draft.root == new.draft.root && old.schemaVersion == new.schemaVersion)
        #expect(old.budgets == new.budgets && old.draft.mode == new.draft.mode)
        #expect(old.draft.sources.primary.text.utf8.elementsEqual(new.draft.sources.primary.text.utf8))
        #expect(old.draft.registry != new.draft.registry && old.draft.producer != new.draft.producer)
        #expect(old.draft.sources.primary.profile == .katex019 && new.draft.sources.primary.profile == .katex0191)
    }
}

@Test func w23CommonCompilerRejectsCrossBindingAndPreservesOldProducer() throws {
    let selected = try RegistrySnapshot.w23CommonSource(), old = try RegistrySnapshot.featuresConvergenceDotless()
    let compiler = TeXCompiler(registry: selected), oldCompiler = TeXCompiler(registry: old)
    let valid = try commonRequest(#"\frac{x}{y}"#, registry: selected)
    let before = try InspectionEncoding.encode(compiler.compile(valid))
    let wrongProfile = try CompileRequest(sources: .init(primary: .init(key: valid.sources.primary.key,
        text: valid.sources.primary.text, profile: .katex019)), registry: selected.identity, mode: valid.mode)
    let wrongRegistry = try CompileRequest(sources: valid.sources, registry: old.identity, mode: valid.mode)
    for request in [wrongProfile, wrongRegistry] {
        guard case .rejected(let diagnostics) = try compiler.compile(request) else { Issue.record("Cross binding accepted"); continue }
        #expect(diagnostics.map(\.code) == [.resourceMismatch])
    }
    #expect(try InspectionEncoding.encode(compiler.compile(valid)) == before)
    #expect(oldCompiler.producerRevision == TeXCompiler.featuresConvergenceRevision)
    #expect(try commonCompiled(oldCompiler.compile(commonRequest("x", registry: old))).draft.sources.primary.profile == .katex019)
}

@Test func w23CommonCompilerKeepsSyntaxAndBudgetFailuresDistinctWithFreshState() throws {
    let registry = try RegistrySnapshot.w23CommonSource(), compiler = TeXCompiler(registry: registry)
    let valid = try commonRequest(#"\sqrt[3]{x_i}"#, registry: registry)
    let before = try InspectionEncoding.encode(compiler.compile(valid))
    for (text, budgets, code) in [
        (#"x_\sqrt x"#, EngineBudgets(), Diagnostic.Code.invalidSyntax), //canonical g15-f09
        (#"\left(\frac{x}{y}"#, EngineBudgets(), .invalidSyntax),
        (#"\htmlData{p=50}{x}"#, EngineBudgets(), .unsupportedFeature), //main is NOT raw trust pilot
        (#"\frac{x}{y}"#, EngineBudgets(tokens: 2), .resourceExhausted),
        (#"\frac{x}{y}"#, EngineBudgets(nodes: 1), .resourceExhausted),
        (String(repeating: "{", count: 256) + "x" + String(repeating: "}", count: 256), EngineBudgets(depth: 4096), .resourceExhausted)
    ] {
        guard case .rejected(let diagnostics) = try compiler.compile(commonRequest(text, registry: registry, budgets: budgets)) else {
            Issue.record("Expected explicit syntax/policy/resource failure"); continue
        }
        #expect(diagnostics.first?.code == code)
        #expect(try InspectionEncoding.encode(compiler.compile(valid)) == before)
    }
}

@Test func w23CommonCompilerIndependentAsyncChildrenKeepExactReturns() async throws {
    let registry = try RegistrySnapshot.w23CommonSource()
    let a = try commonRequest(#"\left(\sqrt[3]{x_i}\right)"#, registry: registry)
    let b = try commonRequest(#"\sum\limits_i^n i"#, registry: registry)
    let expectedA = try InspectionEncoding.encode(TeXCompiler(registry: registry).compile(a))
    let expectedB = try InspectionEncoding.encode(TeXCompiler(registry: registry).compile(b))
    // Construct non-Sendable compiler witnesses inside their respective child;
    // retain B21's actual Swift6 region-isolation repair pattern.
    async let actualA = InspectionEncoding.encode(TeXCompiler(registry: registry).compile(a))
    async let actualB = InspectionEncoding.encode(TeXCompiler(registry: registry).compile(b))
    let actual = try await (actualA, actualB)
    #expect(actual.0 == expectedA && actual.1 == expectedB)
}

@Test func w23CommonDisplayProvenanceKeepsTheUnreviewedEquationBreakBoundaryExplicit() throws {
    let registry = try RegistrySnapshot.w23CommonSource(), compiler = TeXCompiler(registry: registry)
    for text in [#"\begin{equation*}x+1\end{equation*}"#,
                 #"\begin{align*}a&=b\\[1pt]c&=d\end{align*}"#] {
        let document = try commonCompiled(compiler.compile(commonRequest(text, registry: registry)))
        let table = try #require(document.draft.nodes.first { node in
            if case .table = node.kind { return true }; return false
        })
        guard case .table(_, let intent) = table.kind else { throw ContractError.invalid("Missing display table") }
        let origin = try #require(intent.displayProvenance)
        #expect(try document.draft.sources.primary.slice(origin.beginCommand) == #"\begin"#)
        #expect(intent.ignoredDisplayBreaks.isEmpty)
        #expect(document.draft.producer == .compatibilityCompiler(revision: W23Contract.compilerProducer))
    }
    let breakText = #"\begin{equation*}x\\[1pt]y\end{equation*}"#
    let request = try commonRequest(breakText, registry: registry)
    guard case .rejected(let diagnostics) = try compiler.compile(request) else {
        Issue.record("Common strict-warn newline policy was privately activated"); return
    }
    #expect(diagnostics.map(\.code) == [.unsupportedFeature])
    let span = try #require(diagnostics.first?.spans.first)
    #expect(try request.sources.primary.slice(span) == #"\\"#)
    // This asserts an explicit pending boundary, not RC1/newline coverage or an
    // upstream conformance pass. The old strict-error/report-false lane is frozen.
    let old = try RegistrySnapshot.featuresConvergenceDotless()
    let oldDoc = try commonCompiled(TeXCompiler(registry: old).compile(commonRequest(breakText, registry: old)))
    #expect(oldDoc.draft.nodes.contains { node in
        if case .table(_, let intent) = node.kind { return intent.ignoredDisplayBreaks.count == 1 }; return false
    })
}

@Test func w23UnselectedMathematicalGreekLiteralStaysAnExplicitSourceGapInEverySelector() throws {
    // U+1D6FC is an OpenType logical OUTPUT for selected alpha input. It is not
    // an admitted INPUT spelling in the frozen old/common/raw registries.
    for registry in [try RegistrySnapshot.featuresConvergenceDotless(), try .w23CommonSource(), try .w23RawDataLiteral()] {
        let compiler = TeXCompiler(registry: registry)
        let selected = try commonRequest("α", registry: registry)
        let before = try InspectionEncoding.encode(compiler.compile(selected))
        _ = try commonCompiled(compiler.compile(selected))
        let rejected = try commonRequest("𝛼", registry: registry)
        guard case .rejected(let errors) = try compiler.compile(rejected) else {
            throw ContractError.invalid("Unselected mathematical Greek literal silently entered source grammar")
        }
        #expect(errors.map(\.code) == [.unsupportedFeature])
        let error = try #require(errors.first), span = try #require(error.spans.first)
        #expect(error.backend == .source && error.sourceProfile == registry.manifest.sourceProfile)
        #expect(span.start == 0 && span.end == 4)
        #expect(try rejected.sources.primary.slice(span) == "𝛼")
        #expect(try InspectionEncoding.encode(compiler.compile(selected)) == before)
    }
}
