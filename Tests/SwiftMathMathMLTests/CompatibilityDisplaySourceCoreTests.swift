import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathMathML

private enum DisplaySource {
    static func source(_ environment: TableEnvironment, body: String, pair: String = "{2}") -> String {
        #"\begin{"# + environment.rawValue + "}" + (environment == .alignatStar ? pair : "") + body
            + #"\end{"# + environment.rawValue + "}"
    }
    static func request(_ text: String, _ registry: RegistrySnapshot, mode: MathMode = .display,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B17.display", revision: 1), text: text, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ text: String, _ registry: RegistrySnapshot) throws -> ValidatedNotationDocument {
        guard case .compiled(let doc) = try TeXCompiler(registry: registry).compile(request(text, registry)) else {
            throw ContractError.invalid("Expected actual selected display source: " + text)
        }
        #expect(doc.draft.producer == .compatibilityCompiler(revision: "W18.B.TeX.features-display.v2"))
        return doc
    }
    static func core(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> CoreExportBundle {
        let outcome = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025)
        guard case .exported(let bundle) = outcome else {
            let actual = String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self)
            throw ContractError.invalid("Expected logical display Core; source=" + doc.draft.sources.primary.text + "; actualCore=" + actual)
        }
        #expect(bundle.stylesheetRevision == "W18.B.Core.features-display.v2" && bundle.notation == doc)
        #expect(bundle.resourceDependencies.isEmpty && bundle.css.isEmpty)
        let xml = try XMLDocument(xmlString: bundle.markup)
        for node in doc.draft.nodes { #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").count == 1) }
        #expect(bundle.diagnostics.contains { $0.featureID == "core-display-environments" && $0.code == .fidelityLoss })
        return bundle
    }
    static func reject(_ text: String, _ registry: RegistrySnapshot, code: Diagnostic.Code,
                       mode: MathMode = .display, budgets: EngineBudgets = .init()) throws {
        guard case .rejected(let diagnostics) = try TeXCompiler(registry: registry).compile(request(text, registry, mode: mode, budgets: budgets)) else {
            Issue.record("Expected distinct display source rejection"); return
        }
        #expect(diagnostics.first?.code == code && diagnostics.allSatisfy { $0.backend == .source })
    }
}

@Test func k2FiveAuthoredDisplayFormsRetainExactNamesModeAndCoreMarkers() throws {
    let registry = try RegistrySnapshot.featuresDisplayDotlessV2()
    #expect(TableEnvironment.legacyCases.count == 23 && TableEnvironment.displayCases.count == 5 && TableEnvironment.allCases.count == 28)
    for environment in TableEnvironment.displayCases {
        let body = environment == .gatherStar || environment == .equationStar ? "a+b" : #"a&=b\\c&=d"#
        let text = DisplaySource.source(environment, body: body)
        let doc = try DisplaySource.compile(text, registry), core = try DisplaySource.core(doc, registry)
        let owner = try #require(doc.draft.nodes.first { if case .table(_, let intent) = $0.kind { intent.environment == environment } else { false } })
        guard case .table(_, let intent) = owner.kind else { continue }
        let p = try #require(intent.displayProvenance), archive = doc.draft.sources.primary
        #expect(try archive.slice(p.beginCommand) == #"\begin"# && archive.slice(p.endCommand) == #"\end"#)
        #expect(try archive.slice(p.beginName) == "{" + environment.rawValue + "}" && archive.slice(p.endName) == "{" + environment.rawValue + "}")
        #expect(intent.cellStyle == .display && doc.draft.mode == .display)
        if environment == .alignatStar {
            #expect(intent.alignmentPairs == 2)
            #expect(try archive.slice(p.alignmentPairArgument!.spans[0]) == "{2}")
        } else { #expect(p.alignmentPairArgument == nil) }
        let xml = try XMLDocument(xmlString: core.markup)
        #expect(try xml.nodes(forXPath: "//*[@data-display-environment='\(environment.rawValue)']").count == 1)
    }
    let nestedText = DisplaySource.source(.equationStar, body: DisplaySource.source(.split, body: #"a&=b\\c&=d"#))
    let nested = try DisplaySource.compile(nestedText, registry)
    #expect(nested.draft.nodes.filter { if case .table(_, let i) = $0.kind { i.environment.isDisplayEnvironment } else { false } }.count == 2)
    _ = try DisplaySource.core(nested, registry)
}

@Test func k2ModeOldSelectionColumnsPairsAndNumberedControlsStayDistinct() throws {
    let registry = try RegistrySnapshot.featuresDisplayDotlessV2()
    for environment in TableEnvironment.displayCases {
        let text = DisplaySource.source(environment, body: "x")
        try DisplaySource.reject(text, registry, code: .invalidSyntax, mode: .inline)
        for old in [try RegistrySnapshot.featuresStretchDotless(), try .featuresPrimaryDotless(), try .authoringStretch()] {
            try DisplaySource.reject(text, old, code: .unsupportedFeature)
        }
    }
    try DisplaySource.reject(DisplaySource.source(.split, body: "a&b&c"), registry, code: .invalidSyntax)
    try DisplaySource.reject(DisplaySource.source(.equationStar, body: "a&b"), registry, code: .invalidSyntax)
    try DisplaySource.reject(DisplaySource.source(.alignatStar, body: "a&b&c", pair: "{1}"), registry, code: .invalidSyntax)
    try DisplaySource.reject(DisplaySource.source(.alignatStar, body: "x", pair: "{0}"), registry, code: .invalidSyntax)
    try DisplaySource.reject(DisplaySource.source(.alignatStar, body: "x", pair: "{129}"), registry, code: .resourceExhausted)
    for body in [#"a\\b"#, #"{a\\b}"#, #"a\cr b"#] {
        // These are valid upstream display-newline/strict-warning cases, not
        // invented syntax negatives. This finite source slice rejects them explicitly.
        try DisplaySource.reject(DisplaySource.source(.equationStar, body: body), registry, code: .unsupportedFeature)
    }
    for name in ["align", "gather", "alignat", "equation", "CD"] {
        try DisplaySource.reject(#"\begin{"# + name + #"}x\end{"# + name + "}", registry, code: .unsupportedFeature)
    }
    try DisplaySource.reject(DisplaySource.source(.equationStar, body: #"x\tag{1}"#), registry, code: .unsupportedFeature)
}

@Test func k2EmptyRaggedSpacingNestedAndInheritedK1StaySourceBacked() throws {
    let registry = try RegistrySnapshot.featuresDisplayDotlessV2()
    for environment in TableEnvironment.displayCases {
        let empty = try DisplaySource.compile(DisplaySource.source(environment, body: ""), registry)
        _ = try DisplaySource.core(empty, registry)
        let table = try #require(empty.draft.nodes.first { if case .table = $0.kind { true } else { false } })
        if case .table(let rows, _) = table.kind { #expect(rows.count == 1 && rows[0].count == 1) }
    }
    // E14's released finite Core target rejects any authored row-distance
    // metadata. Preserve source acceptance and the real2pt/original-span outcome.
    let distanceText = DisplaySource.source(.alignStar, body: #"a&=b\\[2pt]c&=d"#)
    let distanceDoc = try DisplaySource.compile(distanceText, registry)
    let distanceTable = try #require(distanceDoc.draft.nodes.first { if case .table = $0.kind { true } else { false } })
    guard case .table(_, let distanceIntent) = distanceTable.kind else { return }
    let distance = try #require(distanceIntent.authoring?.rowDistances.first)
    #expect(distanceIntent.authoring?.rowDistances.count == 1 && distance.row == 0)
    #expect(distance.length == .init(value: 2, unit: .pt))
    #expect(try distanceDoc.draft.sources.primary.slice(distance.origin.spans[0]) == #"\\[2pt]"#)
    let distanceBytes = try InspectionEncoding.encode(distanceDoc)
    let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
    let beforeDistance = try exporter.export(distanceDoc, target: .candidate2025)
    print("B17.K2.authored-row-distance source=" + distanceText + "; actualCore="
        + String(decoding: try InspectionEncoding.encode(beforeDistance), as: UTF8.self))
    guard case .unsupported(let diagnostics) = beforeDistance else {
        Issue.record("Authored row distance must retain its explicit finite Core exclusion"); return
    }
    #expect(diagnostics.map(\.code) == [.unsupportedFeature])
    #expect(diagnostics.allSatisfy { $0.backend == .core && $0.featureID == "core-features" })
    #expect(diagnostics.flatMap(\.spans) == distance.origin.spans)
    #expect(throws: OpenTypeProjectionFailure.self) { try OpenTypeSemanticProjector().project(distanceDoc, profile: .openTypeO2) }
    #expect(try exporter.export(distanceDoc, target: .candidate2025) == beforeDistance)
    #expect(try InspectionEncoding.encode(distanceDoc) == distanceBytes)

    for text in [DisplaySource.source(.gatherStar, body: #"a&b&c\\d"#),
                 DisplaySource.source(.alignatStar, body: #"α&=β"#, pair: "2"),
                 DisplaySource.source(.alignStar, body: #"\genfrac{}{}{}{9}{a}{b}&=\overrightarrow{x}"#),
                 DisplaySource.source(.alignStar, body: #"\hat{\imath}&=\vec{\jmath}"#)] {
        let doc = try DisplaySource.compile(text, registry), before = try DisplaySource.core(doc, registry)
        #expect(throws: OpenTypeProjectionFailure.self) { try OpenTypeSemanticProjector().project(doc, profile: .openTypeO2) }
        #expect(try DisplaySource.core(doc, registry) == before)
    }
}

@Test func k2DisplayProvenanceModeAndSelectionForgeriesFailStructuralAdmission() throws {
    let registry = try RegistrySnapshot.featuresDisplayDotlessV2()
    let doc = try DisplaySource.compile(DisplaySource.source(.alignatStar, body: "a&b", pair: "{1}"), registry)
    let owner = try #require(doc.draft.nodes.first { if case .table = $0.kind { true } else { false } })
    guard case .table(let rows, let intent) = owner.kind else { return }
    let p = try #require(intent.displayProvenance)
    func forged(_ provenance: DisplayEnvironmentProvenance?, mode: MathMode = .display, identity: RegistryIdentity? = nil) throws -> ValidatedNotationDocument {
        let altered = TableIntent(environment: intent.environment, columnAlignments: intent.columnAlignments,
            alignmentPairs: intent.alignmentPairs, authoring: intent.authoring, displayProvenance: provenance)
        let node = NotationNode(id: owner.id, kind: .table(rows: rows, intent: altered), origin: owner.origin)
        return try .init(.init(sources: doc.draft.sources, registry: identity ?? doc.draft.registry, mode: mode,
            producer: .manualContractFixture(id: "B17.display-forgery"), root: doc.draft.root,
            nodes: doc.draft.nodes.map { $0.id == owner.id ? node : $0 }, atomContractRevision: FeatureContract.revision), budgets: doc.budgets)
    }
    #expect(throws: ContractError.self) { try forged(nil) }
    #expect(throws: ContractError.self) { try forged(p, mode: .inline) }
    #expect(throws: ContractError.self) { try forged(p, identity: RegistrySnapshot.featuresStretchDotlessIdentity) }
    let noPair = DisplayEnvironmentProvenance(beginCommand: p.beginCommand, beginName: p.beginName,
        endCommand: p.endCommand, endName: p.endName)
    #expect(throws: ContractError.self) { try forged(noPair) }
    let wrongName = DisplayEnvironmentProvenance(beginCommand: p.beginCommand,
        beginName: .init(source: p.beginName.source, start: p.beginName.start + 1, end: p.beginName.end),
        endCommand: p.endCommand, endName: p.endName, alignmentPairArgument: p.alignmentPairArgument)
    #expect(throws: ContractError.self) { try forged(wrongName) }
}
