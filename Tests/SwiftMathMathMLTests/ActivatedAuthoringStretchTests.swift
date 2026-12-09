// B-owned actual G4 source/Core controls; no native or reference assertions.
// Execution belongs to the scheduled supported-host lane.
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum StretchAuthoring {
    static func request(_ text: String, registry: RegistrySnapshot, mode: MathMode = .inline,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B13.G4.control", revision: 1),
            text: text, profile: .katex019)), registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ text: String, registry: RegistrySnapshot, mode: MathMode = .inline,
                        budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let result = try MathEngine(compiler: TeXCompiler(registry: registry))
            .compile(request(text, registry: registry, mode: mode, budgets: budgets))
        guard case .completed(.compiled(let doc)) = result else {
            throw ContractError.invalid("Actual G4 source rejected: " + text + "; " + String(describing: result))
        }
        #expect(doc.draft.producer == .compatibilityCompiler(revision: "W14.B.TeX.authoring.v2"))
        #expect(doc.schemaVersion == 7 && doc.draft.atomContractRevision == AuthoringContract.revision)
        #expect(doc.draft.registry == registry.identity && doc.draft.sources.definitions.isEmpty)
        #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(doc)) == doc)
        for node in doc.draft.nodes { try doc.draft.sources.validate(node.origin) }
        return doc
    }
    static func core(_ doc: ValidatedNotationDocument, registry: RegistrySnapshot) throws -> CoreExportOutcome {
        try MathEngine(exporter: CoreExporter(registry: registry, middleSpacing: .classlessMiddle)).export(doc)
    }
    static func text(_ origin: NotationOrigin, doc: ValidatedNotationDocument) throws -> String {
        let span = try #require(origin.spans.first)
        #expect(origin.spans.count == 1 && span.source == doc.draft.sources.primary.key)
        return String(decoding: Array(doc.draft.sources.primary.text.utf8)[span.start..<span.end], as: UTF8.self)
    }
}

@Test func activatedStretchExactFifteenAliasesUseReleasedIdentityAndDistinctProducers() throws {
    let registry = try RegistrySnapshot.authoringStretch()
    #expect(registry.identity.revision == "E14.authoring-stretch.v1")
    #expect(registry.identity.digest.hex == "327393461765387aba5b49499b5b38b8c6a6a3caf91cf2cf4a1953bbd2e39231")
    #expect(try registry.authoringSelection().tier == .stretch)
    #expect(TeXCompiler(registry: registry).producerRevision == "W14.B.TeX.authoring.v2")
    #expect(CoreExporter(registry: registry, middleSpacing: .classlessMiddle).producerRevision == "W14.B.Core.authoring.v2")
    let inputs: [(String, ExplicitSpaceIntent)] = [
        (#"\,"#, .thinMu), (#"\thinspace"#, .thinMu), (#"\:"#, .mediumMu), (#"\>"#, .mediumMu),
        (#"\medspace"#, .mediumMu), (#"\;"#, .thickMu), (#"\thickspace"#, .thickMu),
        (#"\enspace"#, .halfEm), (#"\enskip"#, .halfEm), (#"\quad"#, .em), (#"\qquad"#, .doubleEm),
        (#"\!"#, .negativeThinMu), (#"\negthinspace"#, .negativeThinMu),
        (#"\negmedspace"#, .negativeMediumMu), (#"\negthickspace"#, .negativeThickMu)]
    #expect(Set(registry.manifest.authoring?.spaceInputs ?? []) == Set(inputs.map { $0.0 }))
    for (spelling, expected) in inputs {
        for mode in [MathMode.inline, .display] {
            let doc = try StretchAuthoring.compile("a" + spelling + " b", registry: registry, mode: mode)
            let space = try #require(doc.draft.nodes.first { $0.spaceIntent != nil })
            #expect(space.spaceIntent == expected && space.kind == .row([]) && space.glueIntent == nil)
            #expect(space.origin.recipeID == AuthoringContract.spaceRecipeID && space.origin.expansions.isEmpty)
            #expect(try StretchAuthoring.text(space.origin, doc: doc) == spelling)
            let outcome = try StretchAuthoring.core(doc, registry: registry)
            if expected.isNegative {
                guard case .unsupported(let errors) = outcome else { Issue.record("Negative Core space unexpectedly exported"); continue }
                #expect(errors.map(\.code) == [.unsupportedFeature] && errors.flatMap(\.spans) == space.origin.spans)
            } else {
                guard case .exported(let bundle) = outcome else { Issue.record("Positive G4 Core space failed"); continue }
                #expect(bundle.stylesheetRevision == "W14.B.Core.authoring.v2" && bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
                let xml = try XMLDocument(xmlString: bundle.markup)
                #expect(try xml.nodes(forXPath: "//*[local-name()='mspace']").count == 1)
            }
        }
    }
    let primary = try RegistrySnapshot.authoringPrimary()
    #expect(TeXCompiler(registry: primary).producerRevision == "W14.B.TeX.authoring.v1")
    #expect(CoreExporter(registry: primary, middleSpacing: .classlessMiddle).producerRevision == "W14.B.Core.authoring.v1")
    if case .rejected(let errors) = try TeXCompiler(registry: primary).compile(StretchAuthoring.request(#"a\!b"#, registry: primary)) {
        #expect(errors.map(\.code) == [.unsupportedFeature])
    } else { Issue.record("Primary privately activated negative spacing") }
}

private extension StretchAuthoring {
    static var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
    static func environment(_ env: TableEnvironment, _ body: String, preamble: String? = nil) -> String {
        let argument = env.isArray ? "{" + (preamble ?? "c") + "}" : env == .subarray ? "{c}"
            : env == .alignedat ? "{1}" : env.isStarred ? "[r]" : ""
        return #"\begin{"# + env.rawValue + "}" + argument + body + #"\end{"# + env.rawValue + "}"
    }
    static func table(_ doc: ValidatedNotationDocument) throws -> (NotationNode, [[NodeID]], TableIntent) {
        for node in doc.draft.nodes {
            if case .table(let rows, let intent) = node.kind { return (node, rows, intent) }
        }
        throw ContractError.invalid("No actual shared G4 table")
    }
    static func unsupported(_ doc: ValidatedNotationDocument, registry: RegistrySnapshot) throws {
        guard case .unsupported(let errors) = try core(doc, registry: registry) else {
            Issue.record("Authored signed/decorated intent acquired an unreviewed Core bundle"); return
        }
        #expect(errors.map(\.code) == [.unsupportedFeature])
        #expect(errors.allSatisfy { $0.backend == .core && !$0.spans.isEmpty })
    }
    static func exported(_ doc: ValidatedNotationDocument, registry: RegistrySnapshot) throws -> CoreExportBundle {
        guard case .exported(let bundle) = try core(doc, registry: registry) else {
            throw ContractError.invalid("Reviewed logical G4 Core recipe did not export")
        }
        #expect(bundle.notation == doc && bundle.stylesheetRevision == "W14.B.Core.authoring.v2")
        #expect(bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
        return bundle
    }
    static func rejected(_ text: String, code: Diagnostic.Code, registry: RegistrySnapshot,
                         budgets: EngineBudgets = .init()) throws {
        guard case .rejected(let errors) = try TeXCompiler(registry: registry)
            .compile(request(text, registry: registry, budgets: budgets)) else {
            Issue.record("Expected bounded G4 source rejection: \(text)"); return
        }
        #expect(errors.map(\.code) == [code])
        #expect(errors.allSatisfy { $0.backend == .source && !$0.spans.isEmpty })
    }
}

@Test func activatedStretchAllAuthorizedSeedSourcesUseRealTypedSelectionWithoutNativeAssertions() throws {
    struct Seeds: Decodable {
        struct Item: Decodable { let id: String, tier: String, source: String }
        let referenceCommit: String
        let cases: [Item]
    }
    let seeds = try JSONDecoder().decode(Seeds.self, from: Data(contentsOf: StretchAuthoring.root.appendingPathComponent("Launch/W14/common/AUTHORING_SEEDS.json")))
    #expect(seeds.referenceCommit == EngineContract.katexCommit && seeds.cases.count == 333)
    let positive = seeds.cases.filter { $0.tier != "diagnostic" }
    #expect(positive.count == 301 && Set(positive.map(\.id)).count == 301)
    let registry = try RegistrySnapshot.authoringStretch()
    for item in positive {
        for mode in [MathMode.inline, .display] {
            // E's selected finite source contract authorizes these forms.
            // Reference expectations, native availability and quality are not asserted.
            let doc = try StretchAuthoring.compile(item.source, registry: registry, mode: mode)
            #expect(doc.draft.sources.primary.text == item.source)
        }
    }
}

@Test func activatedStretchNegativeSpacesRemainSourceAcceptedAndCoreUnsupportedAtEveryStyle() throws {
    let registry = try RegistrySnapshot.authoringStretch()
    let inputs = [#"\!"#, #"\!\!"#, #"a\negthickspace b"#, #"{\!}"#, #"x^{a\!b}"#,
                  #"\scriptstyle a\negmedspace b"#, #"\scriptscriptstyle a\negthinspace b"#, #"\mathit{a\!b}"#]
    for text in inputs {
        let doc = try StretchAuthoring.compile(text, registry: registry)
        #expect(doc.draft.nodes.contains { $0.spaceIntent?.isNegative == true })
        try StretchAuthoring.unsupported(doc, registry: registry)
    }
    let isolated = try StretchAuthoring.compile(#"\!"#, registry: registry, budgets: .init(nodes: 1))
    #expect(isolated.draft.nodes.count == 1 && isolated.draft.nodes[0].spaceIntent == .negativeThinMu)
    // Final negative public metrics are C/native policy, never a source rejection
    // or evidence that negative CSS mspace provides a faithful Core advance.
}

@Test func activatedStretchSignedDistancesKeepUnitsTerminalRowsAndActualSourceOrigins() throws {
    let registry = try RegistrySnapshot.authoringStretch()
    for unit in [TableLengthUnit.pt, .em, .ex] {
        for (number, expected) in [("-2", -2.0), ("-.25", -0.25), ("-0", -0.0), ("-1024", -1024.0)] {
            let option = number + unit.rawValue
            let text = StretchAuthoring.environment(.matrix, #"a\\["# + option + "]")
            let doc = try StretchAuthoring.compile(text, registry: registry)
            let (_, rows, intent) = try StretchAuthoring.table(doc)
            let distance = try #require(intent.authoring?.rowDistances.first)
            #expect(rows.count == 1 && distance.row == 0 && distance.length.value == expected && distance.length.unit == unit)
            #expect(try StretchAuthoring.text(distance.origin, doc: doc) == #"\\["# + option + "]")
            try StretchAuthoring.unsupported(doc, registry: registry)
        }
    }
    let doc = try StretchAuthoring.compile(StretchAuthoring.environment(.array, #"a\\[-.25em]b\\[-2pt]"#), registry: registry)
    let (_, rows, intent) = try StretchAuthoring.table(doc)
    #expect(rows.count == 2 && intent.authoring?.rowDistances.map(\.row) == [0, 1])
    #expect(intent.authoring?.rowDistances.map(\.length) == [.init(value: -0.25, unit: .em), .init(value: -2, unit: .pt)])
}

@Test func activatedStretchMixedRulesKeepOrderedMultiplicityAcrossAllEnvironments() throws {
    let registry = try RegistrySnapshot.authoringStretch()
    for env in TableEnvironment.legacyCases {
        for mode in [MathMode.inline, .display] {
            let text = StretchAuthoring.environment(env, #"\hline\hdashline a\\\hdashline\hline b\\\hline\hdashline"#, preamble: "|:c:|")
            let doc = try StretchAuthoring.compile(text, registry: registry, mode: mode)
            let (_, rows, intent) = try StretchAuthoring.table(doc)
            let a = try #require(intent.authoring)
            #expect(rows.count == 2 && rows.allSatisfy { $0.count == 1 })
            #expect(a.horizontalRules.map(\.boundary) == [0, 0, 1, 1, 2, 2])
            #expect(a.horizontalRules.map(\.style) == [.solid, .dashed, .dashed, .solid, .solid, .dashed])
            if env.isArray {
                #expect(a.verticalRules.map(\.boundary) == [0, 0, 1, 1])
                #expect(a.verticalRules.map(\.style) == [.solid, .dashed, .dashed, .solid])
                #expect(try a.verticalRules.map { try StretchAuthoring.text($0.origin, doc: doc) } == ["|", ":", ":", "|"])
            } else { #expect(a.verticalRules.isEmpty) }
            #expect(try a.horizontalRules.map { try StretchAuthoring.text($0.origin, doc: doc) } == [#"\hline"#, #"\hdashline"#, #"\hdashline"#, #"\hline"#, #"\hline"#, #"\hdashline"#])
            try StretchAuthoring.unsupported(doc, registry: registry)
        }
    }
    let empty = try StretchAuthoring.compile(StretchAuthoring.environment(.matrix, #"\hdashline"#), registry: registry)
    let (_, rows, intent) = try StretchAuthoring.table(empty)
    #expect(rows.isEmpty && intent.columnAlignments.isEmpty && intent.authoring?.horizontalRules.map(\.boundary) == [0])
    try StretchAuthoring.unsupported(empty, registry: registry)
}

@Test func activatedStretchRuleBudgetsAreCheckedBeforeUnboundedPlanningOrCollapse() throws {
    let registry = try RegistrySnapshot.authoringStretch()
    for count in [7, 8] {
        let doc = try StretchAuthoring.compile(StretchAuthoring.environment(.matrix, String(repeating: #"\hdashline"#, count: count) + " a"), registry: registry)
        #expect(try StretchAuthoring.table(doc).2.authoring?.horizontalRules.count == count)
        let vertical = try StretchAuthoring.compile(StretchAuthoring.environment(.array, "a", preamble: String(repeating: ":", count: count) + "c"), registry: registry)
        #expect(try StretchAuthoring.table(vertical).2.authoring?.verticalRules.count == count)
    }
    try StretchAuthoring.rejected(StretchAuthoring.environment(.matrix, String(repeating: #"\hline"#, count: 9) + " a"), code: .resourceExhausted, registry: registry)
    try StretchAuthoring.rejected(StretchAuthoring.environment(.array, "a", preamble: String(repeating: ":", count: 9) + "c"), code: .resourceExhausted, registry: registry)
    let line = String(repeating: #"\hline"#, count: 8) + " a"
    let near = try StretchAuthoring.compile(StretchAuthoring.environment(.matrix, Array(repeating: line, count: 512).joined(separator: #"\\"#)), registry: registry)
    #expect(try StretchAuthoring.table(near).2.authoring?.horizontalRules.count == 4096)
    try StretchAuthoring.rejected(StretchAuthoring.environment(.matrix, Array(repeating: line, count: 513).joined(separator: #"\\"#)), code: .resourceExhausted, registry: registry)
    let two = StretchAuthoring.environment(.matrix, #"\hline a"#) + StretchAuthoring.environment(.matrix, #"\hdashline b"#)
    try StretchAuthoring.rejected(two, code: .resourceExhausted, registry: registry, budgets: .init(drawOperations: 1))
}

@Test func activatedStretchBareCrUsesLocalRowsWithoutOptionalDistanceOrFakeExpansionTokens() throws {
    let registry = try RegistrySnapshot.authoringStretch()
    for env in TableEnvironment.legacyCases {
        let text = StretchAuthoring.environment(env, #"a\cr b"#)
        let doc = try StretchAuthoring.compile(text, registry: registry)
        let (root, rows, intent) = try StretchAuthoring.table(doc)
        #expect(rows.count == 2 && rows.allSatisfy { $0.count == 1 } && intent.authoring == nil)
        #expect(try StretchAuthoring.text(root.origin, doc: doc) == text)
        #expect(doc.draft.nodes.allSatisfy { $0.origin.expansions.isEmpty })
        let bundle = try StretchAuthoring.exported(doc, registry: registry)
        let xml = try XMLDocument(xmlString: bundle.markup)
        #expect(try xml.nodes(forXPath: "//*[local-name()='mtr']").count == 2)
    }
    let trailing = try StretchAuthoring.compile(StretchAuthoring.environment(.matrix, #"a\cr"#), registry: registry)
    #expect(try StretchAuthoring.table(trailing).1.count == 1)
    for option in ["[2pt]", "[-.25em]", "[]", "[", #"[\quad]"#] {
        try StretchAuthoring.rejected(StretchAuthoring.environment(.matrix, #"a\cr"# + option + "b"), code: .unsupportedFeature, registry: registry)
    }
    try StretchAuthoring.rejected(#"\cr[2pt]"#, code: .unsupportedFeature, registry: registry)
    try StretchAuthoring.rejected(#"\cr"#, code: .invalidSyntax, registry: registry)
    try StretchAuthoring.rejected(StretchAuthoring.environment(.matrix, #"a\crb"#), code: .unsupportedFeature, registry: registry)
    try StretchAuthoring.rejected(StretchAuthoring.environment(.matrix, #"a\cr [2pt]b"#), code: .unsupportedFeature, registry: registry)
}

@Test func activatedStretchSourceFuelMalformedControlsAndImmutableCompilerStateRemainBounded() throws {
    let registry = try RegistrySnapshot.authoringStretch(), compiler = TeXCompiler(registry: registry)
    let baseline = try StretchAuthoring.request(StretchAuthoring.environment(.matrix, #"a\cr b"#), registry: registry, budgets: .init(expansionSteps: 1))
    let before = try compiler.compile(baseline)
    guard case .compiled = before else { throw ContractError.invalid("Missing real cr baseline") }
    let exhausted = try StretchAuthoring.request(StretchAuthoring.environment(.matrix, #"a\cr b\cr c"#), registry: registry, budgets: .init(expansionSteps: 1))
    if case .rejected(let errors) = try compiler.compile(exhausted) {
        #expect(errors.map(\.code) == [.resourceExhausted])
    } else { Issue.record("Reused compiler did not enforce cr fuel") }
    #expect(try InspectionEncoding.encode(compiler.compile(baseline)) == InspectionEncoding.encode(before))
    try StretchAuthoring.rejected(#"\substack{a\cr b}"#, code: .resourceExhausted, registry: registry, budgets: .init(expansionSteps: 1))
    _ = try StretchAuthoring.compile(#"\substack{a\cr b}"#, registry: registry, budgets: .init(expansionSteps: 2))
    for (literal, code) in [("-1e2pt", Diagnostic.Code.invalidSyntax), ("-1 2pt", .invalidSyntax),
                            ("-2mu", .unsupportedFeature), ("-2zz", .invalidSyntax),
                            ("-.0000000pt", .resourceExhausted), ("-1024.000001em", .resourceExhausted)] {
        try StretchAuthoring.rejected(StretchAuthoring.environment(.matrix, #"a\\["# + literal + "]b"), code: code, registry: registry)
    }
    for text in [#"\kern-2pt"#, #"\hskip-2pt"#, #"\text{a}"#, #"\tag{1}"#] {
        try StretchAuthoring.rejected(text, code: .unsupportedFeature, registry: registry)
    }
    try StretchAuthoring.rejected(StretchAuthoring.environment(.array, "a", preamble: "cc:"), code: .unsupportedFeature, registry: registry)
    try StretchAuthoring.rejected(StretchAuthoring.environment(.matrix, #"a\hdashline b"#), code: .invalidSyntax, registry: registry)
    #expect(try InspectionEncoding.encode(compiler.compile(baseline)) == InspectionEncoding.encode(before))
    let negative = try StretchAuthoring.compile(#"\!"#, registry: registry)
    if case .unsupported(let diagnostics) = try CoreExporter(registry: registry).export(negative, target: .candidate2025) {
        #expect(diagnostics.map(\.code) == [.resourceMismatch])
    } else { Issue.record("Legacy Core option privately activated stretch export") }
}

@Test func activatedStretchPreservesAllFrozenPrimarySourceAndCoreOutcomesExactly() throws {
    struct FrozenRow: Decodable {
        let id: String
        let request: CompileRequest
        let compilation: CompilationAvailability
        let core: CoreExportOutcome?
        enum CodingKeys: String, CodingKey {
            case id, request
            case compilation = "facadeCompileOutcome"
            case core = "CoreOutcome"
        }
    }
    let file = StretchAuthoring.root.appendingPathComponent("Evidence/Admission/E14/Primary/SourceCore01/rows.json")
    let frozen = try JSONDecoder().decode([FrozenRow].self, from: Data(contentsOf: file))
    #expect(frozen.count == 938)
    let registry = try RegistrySnapshot.authoringPrimary()
    let engine = MathEngine(compiler: TeXCompiler(registry: registry), exporter: CoreExporter(registry: registry, middleSpacing: .classlessMiddle))
    var compiled = 0, exported = 0, unsupported = 0
    for row in frozen {
        #expect(row.request.registry == registry.identity)
        let actual = try engine.compile(row.request)
        #expect(try InspectionEncoding.encode(actual) == InspectionEncoding.encode(row.compilation))
        if case .completed(.compiled(let document)) = actual {
            compiled += 1
            let core = try engine.export(document)
            let expected = try #require(row.core)
            #expect(try InspectionEncoding.encode(core) == InspectionEncoding.encode(expected))
            if case .exported = core { exported += 1 }
            if case .unsupported = core { unsupported += 1 }
        } else { #expect(row.core == nil) }
        if row.id == "g15-f09" {
            let selected = try RegistrySnapshot.authoringStretch()
            let request = try CompileRequest(sources: row.request.sources, registry: selected.identity,
                mode: row.request.mode, budgets: row.request.budgets)
            if case .rejected(let diagnostics) = try TeXCompiler(registry: selected).compile(request) {
                #expect(diagnostics.map(\.code) == [.invalidSyntax])
            } else { Issue.record("G4 changed original g15-f09 syntax rejection") }
        }
    }
    // These are the original E4bb primary observer totals, not desired stretch
    // or native totals. One framework function replays a separately frozen lane.
    #expect(compiled == 642 && exported == 328 && unsupported == 314)
}
