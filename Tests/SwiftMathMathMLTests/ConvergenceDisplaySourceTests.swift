import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum Equation19 {
    static func source(_ body: String) -> String { #"\begin{equation*}"# + body + #"\end{equation*}"# }
    static func request(_ text: String, registry: RegistrySnapshot, mode: MathMode = .display,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B18.equation19", revision: 1), text: text, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ text: String, registry: RegistrySnapshot, mode: MathMode = .display) throws -> ValidatedNotationDocument {
        let outcome = try TeXCompiler(registry: registry).compile(request(text, registry: registry, mode: mode))
        guard case .compiled(let doc) = outcome else { throw ContractError.invalid("W19 equation source " + text + ": " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self)) }
        return doc
    }
    static func table(_ doc: ValidatedNotationDocument) throws -> (NotationNode, [[NodeID]], TableIntent) {
        let node = try #require(doc.draft.nodes.first { if case .table(_, let intent) = $0.kind { intent.environment == .equationStar } else { false } })
        guard case .table(let rows, let intent) = node.kind else { throw ContractError.invalid("Missing equation table") }
        #expect(rows.count == 1 && rows[0].count == 1 && intent.authoring == nil)
        return (node, rows, intent)
    }
    static func core(_ doc: ValidatedNotationDocument, registry: RegistrySnapshot) throws -> CoreExportOutcome {
        try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .convergenceW19)
    }
    static func inspect(_ doc: ValidatedNotationDocument, registry: RegistrySnapshot) throws -> TableIntent {
        #expect(doc.draft.producer == .compatibilityCompiler(revision: "W19.B.TeX.features-display.v1"))
        let (_, _, intent) = try table(doc), archive = doc.draft.sources.primary
        var last = try #require(intent.displayProvenance?.beginName.end)
        for record in intent.ignoredDisplayBreaks {
            #expect(try archive.slice(record.command) == #"\\"# && record.command.start >= last)
            last = record.command.end
            if let origin = record.sizeOrigin {
                let span = try #require(origin.spans.first), literal = try archive.slice(span)
                #expect(origin.spans.count == 1 && literal.first == "[" && literal.last == "]" && record.size != nil)
                #expect(span.start >= last); last = span.end
            } else { #expect(record.size == nil) }
        }
        let saved = try InspectionEncoding.encode(doc), before = try core(doc, registry: registry)
        guard case .exported(let bundle) = before else { throw ContractError.invalid("W19 equation Core: " + String(decoding: try InspectionEncoding.encode(before), as: UTF8.self)) }
        #expect(bundle.notation == doc && bundle.stylesheetRevision == "W19.B.Core.convergence.v1")
        #expect(!bundle.diagnostics.contains { $0.featureID == FeatureContract.ignoredDisplayBreakPolicy })
        #expect(try core(doc, registry: registry) == before)
        #expect(try InspectionEncoding.encode(doc) == saved)
        return intent
    }
    static func reject(_ text: String, registry: RegistrySnapshot, code: Diagnostic.Code,
                       mode: MathMode = .display, budgets: EngineBudgets = .init()) throws {
        let outcome = try TeXCompiler(registry: registry).compile(request(text, registry: registry, mode: mode, budgets: budgets))
        let actual = String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self)
        guard case .rejected(let errors) = outcome else { throw ContractError.invalid("Expected equation rejection: " + text + "; actual=" + actual) }
        #expect(errors.first?.code == code && errors.first?.backend == .source && errors.first?.spans.isEmpty == false,
                "source=\(text); expectedCode=\(code); actual=\(actual)")
    }
}

@Test func k19EightOriginalNoOpControlsKeepOneRealRowAndCompleteSourceMetadata() throws {
    struct Row: Decodable { let id: String; let source: String }
    struct Corpus: Decodable { let cases: [Row] }
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let data = try Data(contentsOf: root.appendingPathComponent("Launch/W19/common/CORE_AND_WARNING_CONTROLS.json"))
    let cases = try JSONDecoder().decode(Corpus.self, from: data).cases.filter { $0.id.hasPrefix("w19-equation-") }
    #expect(cases.count == 8)
    let registry = try RegistrySnapshot.featuresConvergenceDotless(), old = try RegistrySnapshot.featuresDisplayDotlessV2()
    for row in cases {
        let doc = try Equation19.compile(row.source, registry: registry), intent = try Equation19.inspect(doc, registry: registry)
        #expect(intent.ignoredDisplayBreaks.count == 1)
        let record = try #require(intent.ignoredDisplayBreaks.first)
        if row.id.contains("size") { #expect(record.size == .init(value: 1, unit: .em)) }
        else if row.id.contains("zero") { #expect(record.size == .init(value: 0, unit: .pt)) }
        else if row.id.contains("negative") { #expect(record.size == .init(value: -1, unit: .pt)) }
        else { #expect(record.size == nil) }
        try Equation19.reject(row.source, registry: old, code: .unsupportedFeature)
        try Equation19.reject(row.source, registry: registry, code: .invalidSyntax, mode: .inline)
        // A second source call must retain the exact original archive/tree/state.
        #expect(try Equation19.compile(row.source, registry: registry) == doc)
    }
}

@Test func k19OptionalSizeUsesPinnedUnanchoredFirstMatchAndActualNextToken() throws {
    let registry = try RegistrySnapshot.featuresConvergenceDotless()
    // A9dd7 exact grammar source: expected parsed lengths below are authored
    // B source assertions, not inferred native assertions or reference warnings.
    let sizes: [(String, Double, FeatureLengthUnit)] = [
        ("1pt", 1, .pt), ("-1pt", -1, .pt), ("0pt", 0, .pt), ("1mu", 1, .mu),
        ("1e2pt", 2, .pt), ("oops2pt", 2, .pt), ("2ptjunk", 2, .pt),
        ("{1pt}", 1, .pt), ("{x]1pt}", 1, .pt)]
    for (literal, value, unit) in sizes {
        let doc = try Equation19.compile(Equation19.source(#"a\\["# + literal + "]b"), registry: registry)
        let intent = try Equation19.inspect(doc, registry: registry), record = try #require(intent.ignoredDisplayBreaks.first)
        #expect(record.size == .init(value: value, unit: unit))
        #expect(try doc.draft.sources.primary.slice(record.sizeOrigin!.spans[0]) == "[" + literal + "]")
    }
    for unit in FeatureLengthUnit.allCases {
        let doc = try Equation19.compile(Equation19.source(#"\\[1"# + unit.rawValue + "]a"), registry: registry)
        #expect(try Equation19.inspect(doc, registry: registry).ignoredDisplayBreaks.first?.size == .init(value: 1, unit: unit))
    }
    let comment = Equation19.source("a\\\\% original comment\n[1pt]b")
    let commentDoc = try Equation19.compile(comment, registry: registry)
    #expect(try Equation19.inspect(commentDoc, registry: registry).ignoredDisplayBreaks.first?.size == .init(value: 1, unit: .pt))
    for body in [#"a\\ [1pt]b"#, #"a\\ [bad]b"#, #"a\\  [1pt]b"#] {
        let intent = try Equation19.inspect(Equation19.compile(Equation19.source(body), registry: registry), registry: registry)
        #expect(intent.ignoredDisplayBreaks.count == 1 && intent.ignoredDisplayBreaks[0].size == nil)
    }
    for style in [#"\displaystyle"#, #"\textstyle"#, #"\scriptstyle"#, #"\scriptscriptstyle"#] {
        let intent = try Equation19.inspect(Equation19.compile(Equation19.source(style + #" a\\[1pt]b"#), registry: registry), registry: registry)
        #expect(intent.ignoredDisplayBreaks.first?.size == .init(value: 1, unit: .pt))
    }
    for size in ["", "zz", "1qq", "1qq2pt"] {
        try Equation19.reject(Equation19.source(#"a\\["# + size + "]b"), registry: registry, code: .invalidSyntax)
    }
    try Equation19.reject(Equation19.source(#"a\\[1pt"#), registry: registry, code: .invalidSyntax)
    try Equation19.reject(#"\begin{equation*}a\\[1pt]"#, registry: registry, code: .invalidSyntax)
}

@Test func k19IgnoredBreakNestedOwnershipGlobalBudgetsAndFailedCallStateAreExact() throws {
    let registry = try RegistrySnapshot.featuresConvergenceDotless()
    for body in [#"\\"#, #"\\[0pt]"#, #"\\a\\[-1pt]b\\"#, #"{a\\[1pt]b}"#] {
        let doc = try Equation19.compile(Equation19.source(body), registry: registry)
        _ = try Equation19.inspect(doc, registry: registry)
        #expect(!doc.draft.nodes.contains { $0.spaceIntent != nil })
    }
    let nested = try Equation19.compile(Equation19.source(#"a\\\begin{matrix}b\\c\end{matrix}d\\[1pt]"#), registry: registry)
    let equation = try Equation19.inspect(nested, registry: registry)
    #expect(equation.ignoredDisplayBreaks.count == 2)
    let matrix = try #require(nested.draft.nodes.first { if case .table(_, let i) = $0.kind { i.environment == .matrix } else { false } })
    if case .table(let rows, let intent) = matrix.kind { #expect(rows.count == 2 && intent.ignoredDisplayBreaks.isEmpty) }
    let sub = try Equation19.compile(Equation19.source(#"a\\\sum_{\substack{b\\c}}d\\"#), registry: registry)
    #expect(try Equation19.inspect(sub, registry: registry).ignoredDisplayBreaks.count == 2)
    for body in [#"a\cr b"#, #"a\newline b"#] {
        let outcome = try TeXCompiler(registry: registry).compile(Equation19.request(Equation19.source(body), registry: registry))
        guard case .rejected = outcome else { Issue.record("No broad cr/newline policy activation"); continue }
    }
    try Equation19.reject(Equation19.source(#"\\\\\\"#), registry: registry, code: .resourceExhausted, budgets: .init(expansionSteps: 2))
    let compiler = TeXCompiler(registry: registry), good = try Equation19.request(Equation19.source(#"a\\[1pt]b"#), registry: registry)
    let before = try compiler.compile(good)
    _ = try compiler.compile(Equation19.request(Equation19.source(#"a\\[1qq]b"#), registry: registry))
    #expect(try compiler.compile(good) == before)
    guard case .compiled(let doc) = before else { Issue.record("Expected fresh good source"); return }
    let (owner, rows, intent) = try Equation19.table(doc), record = try #require(intent.ignoredDisplayBreaks.first)
    let bad = try IgnoredDisplayBreak(command: .init(source: record.command.source, start: record.command.start + 1, end: record.command.end), size: record.size, sizeOrigin: record.sizeOrigin)
    let changed = TableIntent(environment: intent.environment, columnAlignments: intent.columnAlignments,
        alignmentPairs: intent.alignmentPairs, authoring: intent.authoring, displayProvenance: intent.displayProvenance, ignoredDisplayBreaks: [bad])
    let replacement = NotationNode(id: owner.id, kind: .table(rows: rows, intent: changed), origin: owner.origin)
    #expect(throws: (any Error).self) {
        _ = try ValidatedNotationDocument(.init(sources: doc.draft.sources, registry: doc.draft.registry, mode: doc.draft.mode,
            producer: doc.draft.producer, root: doc.draft.root, nodes: doc.draft.nodes.map { $0.id == owner.id ? replacement : $0 },
            atomContractRevision: doc.draft.atomContractRevision), budgets: doc.budgets)
    }
}

@Test func k19All33OriginalAInputsUseActualRhoeFixedPolicyWithDistinctSourceFailures() throws {
    struct Row: Decodable { let id: String; let source: String }
    struct Corpus: Decodable { let cases: [Row] }
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    // Exact A9dd7 byte snapshot/provenance in owned B evidence. A's strict
    // warn/ignore observations do not change Rhoe's single released silent
    // strict-error policy; no reference outcome is decoded into an assertion.
    let rows = try JSONDecoder().decode(Corpus.self, from: Data(contentsOf: root.appendingPathComponent("Evidence/Local/W01/B/B18/KSource01/Inputs/A18_REFERENCE_CONTROLS_ORIGINAL.json"))).cases
    #expect(rows.count == 33 && Set(rows.map(\.id)).count == 33)
    let failures: [String: Diagnostic.Code] = [
        "a18-ref-subarray-bad-r": .invalidSyntax, "a18-ref-subarray-bad-cc": .invalidSyntax,
        // Same original input as frozen A12 N-subarray-excess-cell. The pin's
        // first-row excess cell is a ParseError, not a valid-source capability gap.
        "a18-ref-subarray-bad-two-columns": .invalidSyntax,
        "a18-ref-equation-bad-optional-1qq": .invalidSyntax, "a18-ref-equation-invalid-first-match": .invalidSyntax]
    let registry = try RegistrySnapshot.featuresConvergenceDotless()
    var accepted = 0, rejected = 0
    for row in rows {
        if let code = failures[row.id] {
            try Equation19.reject(row.source, registry: registry, code: code); rejected += 1; continue
        }
        let doc = try Equation19.compile(row.source, registry: registry)
        if row.id.hasPrefix("a18-ref-equation-") {
            let intent = try Equation19.inspect(doc, registry: registry)
            #expect(intent.ignoredDisplayBreaks.count == (row.id == "a18-ref-equation-baseline" ? 0 : 1))
        } else {
            let before = try Equation19.core(doc, registry: registry)
            guard case .exported(let bundle) = before else { throw ContractError.invalid("Actual selected subarray/substack Core gap: " + row.id) }
            #expect(bundle.notation == doc)
            #expect(try Equation19.core(doc, registry: registry) == before)
        }
        accepted += 1
    }
    #expect(accepted == 28 && rejected == 5)
}
