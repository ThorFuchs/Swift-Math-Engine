import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathContractFixtures
@testable import SwiftMathMathML

private enum K19 {
    static var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
    static func request(_ text: String, _ registry: RegistrySnapshot, mode: MathMode = .display,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B18.K19", revision: 1), text: text, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ text: String, _ registry: RegistrySnapshot, mode: MathMode = .display,
                        budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let outcome = try TeXCompiler(registry: registry).compile(request(text, registry, mode: mode, budgets: budgets))
        guard case .compiled(let doc) = outcome else { throw ContractError.invalid("K19 source " + text + ": " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self)) }
        return doc
    }
    static func core(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot,
                     target: CoreTarget = .convergenceW19) throws -> CoreExportOutcome {
        try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: target)
    }
    static func exported(_ outcome: CoreExportOutcome) throws -> CoreExportBundle {
        guard case .exported(let bundle) = outcome else { throw ContractError.invalid("K19 expected Core: " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self)) }
        return bundle
    }
    static func ruleTokens(_ bundle: CoreExportBundle) throws -> [String] {
        try XMLDocument(xmlString: bundle.markup).nodes(forXPath: "//*[local-name()='mfrac']/@linethickness").compactMap(\.stringValue)
    }
    static func original(_ bundle: CoreExportBundle, _ doc: ValidatedNotationDocument) throws {
        #expect(bundle.notation == doc && bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
        #expect(bundle.coreSnapshot == .convergenceW19 && bundle.stylesheetRevision == "W19.B.Core.convergence.v1")
        let xml = try XMLDocument(xmlString: bundle.markup)
        for node in doc.draft.nodes {
            #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").count == 1)
        }
        #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue?.utf8.elementsEqual(doc.draft.sources.primary.text.utf8) == true)
    }
}

@Test func k19Independent240RationalVectorsAndFiniteHalfEvenBoundaries() throws {
    struct Rational: Decodable { let numerator: UInt64; let denominator: UInt64 }
    struct Vector: Decodable { let value: Rational; let unit: FeatureLengthUnit; let style: MathStyle; let token: String }
    struct Vectors: Decodable { let cases: [Vector] }
    let vectors = try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: K19.root.appendingPathComponent("Evidence/Admission/E19/Owners/M/Policy/UNIT_POLICY_VECTORS.json")))
    #expect(vectors.cases.count == 240)
    for row in vectors.cases {
        let value = Double(row.value.numerator) / Double(row.value.denominator)
        let actual = try CoreConvergenceLength.serialize(.init(value: value, unit: row.unit), style: row.style)
        #expect(actual.token == row.token)
        #expect(actual.token.utf8.count <= 30 && !actual.token.contains("e+") && !actual.token.contains("e-"))
    }
    // These terminating nineteen-place rationals also need a fidelity note.
    let down = try CoreConvergenceLength.serialize(.init(value: 0.000016, unit: .sp), style: .text)
    let up = try CoreConvergenceLength.serialize(.init(value: 0.000048, unit: .sp), style: .text)
    #expect(down.token == "0.000000000024414062em" && down.rounded)
    #expect(up.token == "0.000000000073242188em" && up.rounded)
    #expect(try CoreConvergenceLength.serialize(.init(value: 1, unit: .pt), style: .text) == .init(token: "0.1em", rounded: false))
    for value in [Double.nan, .infinity, -.infinity, 0, -1, 1_000_001, 0.0000001, 0.1234567] {
        #expect(throws: CoreConvergenceLength.Failure.self) { _ = try CoreConvergenceLength.serialize(.init(value: value, unit: .pt), style: .text) }
    }
    #expect(throws: CoreConvergenceLength.Failure.self) { _ = try CoreConvergenceLength.decimal(numerator: 1, denominator: UInt64.max) }
    #expect(throws: CoreConvergenceLength.Failure.self) { _ = try CoreConvergenceLength.decimal(numerator: 1_000_000_000, denominator: 1) }
}

@Test func k19TargetSourceAndProducerDispatchCannotRelabelHistoricalOutput() throws {
    let old = try RegistrySnapshot.featuresDisplayDotlessV2(), new = try RegistrySnapshot.featuresConvergenceDotless()
    let text = #"\genfrac{(}{)}{1bp}{}{a}{b}"#
    let a = try K19.compile(text, old), b = try K19.compile(text, new)
    #expect(a.draft.producer == .compatibilityCompiler(revision: "W18.B.TeX.features-display.v2"))
    #expect(b.draft.producer == .compatibilityCompiler(revision: "W19.B.TeX.features-display.v1"))
    let legacy = try K19.core(a, old, target: .candidate2025)
    guard case .unsupported(let legacyErrors) = legacy else { Issue.record("Old bp gap must remain unsupported"); return }
    #expect(legacyErrors.first?.code == .unsupportedFeature)
    _ = try K19.exported(K19.core(a, old)); _ = try K19.exported(K19.core(b, new))
    guard case .unsupported(let wrongTarget) = try K19.core(b, new, target: .candidate2025) else { Issue.record("New source requires explicit new target"); return }
    #expect(wrongTarget.first?.code == .resourceMismatch)
    for foreign in [try RegistrySnapshot.featuresPrimaryDotless(), try .featuresStretchDotlessV2()] {
        let doc = try K19.compile("x", foreign)
        guard case .unsupported(let errors) = try K19.core(doc, foreign) else { Issue.record("Foreign source cannot borrow W19 target"); continue }
        #expect(errors.first?.code == .resourceMismatch)
        _ = try K19.exported(K19.core(doc, foreign, target: .candidate2025))
    }
    let forged = try ValidatedNotationDocument(.init(sources: a.draft.sources, registry: a.draft.registry,
        mode: a.draft.mode, producer: .manualContractFixture(id: "B18.wrong-source-producer"), root: a.draft.root,
        nodes: a.draft.nodes, atomContractRevision: a.draft.atomContractRevision), budgets: a.budgets)
    guard case .unsupported(let errors) = try K19.core(forged, old) else { Issue.record("Wrong source producer admitted"); return }
    #expect(errors.first?.code == .resourceMismatch)
    #expect(try K19.core(a, old, target: .candidate2025) == legacy)
}

@Test func k19All15UnitsUseForcedInheritedScriptFractionAndTableLocalStyles() throws {
    let registry = try RegistrySnapshot.featuresConvergenceDotless()
    let styles: [(String, String, MathStyle)] = [("0", #"\displaystyle"#, .display), ("1", #"\textstyle"#, .text),
        ("2", #"\scriptstyle"#, .script), ("3", #"\scriptscriptstyle"#, .scriptScript)]
    for unit in FeatureLengthUnit.allCases {
        for (forced, scope, style) in styles {
            let fraction = #"\genfrac{}{}{1"# + unit.rawValue + "}"
            let expected = try CoreConvergenceLength.serialize(.init(value: 1, unit: unit), style: style)
            for text in [fraction + "{" + forced + "}{a}{b}", scope + fraction + "{}{a}{b}"] {
                let doc = try K19.compile(text, registry), before = try K19.core(doc, registry)
                let bundle = try K19.exported(before)
                try K19.original(bundle, doc)
                #expect(try K19.ruleTokens(bundle) == [expected.token])
                let owner = try #require(doc.draft.nodes.first { $0.generalizedFractionIntent?.command == .genfrac })
                let origin = try #require(owner.generalizedFractionIntent?.thicknessOrigin)
                #expect(try doc.draft.sources.primary.slice(origin.spans[0]) == "{1" + unit.rawValue + "}")
                let warning = bundle.diagnostics.first { $0.featureID == "core-convergence-rational" }
                #expect((warning != nil) == expected.rounded)
                if let warning { #expect(warning.spans == origin.spans && warning.code == .fidelityLoss && warning.severity == .warning) }
                #expect(try K19.core(doc, registry) == before)
            }
        }
    }
    let nested: [(String, String)] = [
        (#"x^{\genfrac{}{}{1pt}{}{a}{b}}"#, "0.142857142857142857em"),
        (#"x^{y^{\genfrac{}{}{1pt}{}{a}{b}}}"#, "0.2em"),
        (#"\frac{\genfrac{}{}{1pt}{}{a}{b}}{c}"#, "0.1em"),
        (#"\tfrac{\genfrac{}{}{1pt}{}{a}{b}}{c}"#, "0.142857142857142857em"),
        (#"\begin{smallmatrix}\genfrac{}{}{1pt}{}{a}{b}\end{smallmatrix}"#, "0.142857142857142857em"),
        (#"\genfrac{}{}{1pt}{9}{a}{b}"#, "0.1em")]
    for (text, token) in nested { #expect(try K19.ruleTokens(K19.exported(K19.core(K19.compile(text, registry), registry))) == [token]) }
    let ties = try K19.compile(#"\genfrac{}{}{0.000016sp}{}{a}{b}+\genfrac{}{}{0.000048sp}{}{a}{b}+\cfrac{a}{b}"#, registry)
    let before = try K19.core(ties, registry), bundle = try K19.exported(before)
    #expect(try K19.ruleTokens(bundle) == ["0.000000000024414062em", "0.000000000073242188em"])
    #expect(bundle.diagnostics.contains { $0.featureID == "core-continued-fraction-strut" })
    let spans = try #require(bundle.diagnostics.first { $0.featureID == "core-convergence-rational" }?.spans)
    #expect(try spans.map { try ties.draft.sources.primary.slice($0) } == ["{0.000016sp}", "{0.000048sp}"])
    #expect(try K19.core(ties, registry) == before)
    for value in ["0", "-0", "-1"] {
        let doc = try K19.compile(#"\genfrac{}{}{"# + value + "sp}{}{a}{b}", registry)
        let core = try K19.exported(K19.core(doc, registry))
        #expect(try K19.ruleTokens(core) == ["0"])
        #expect(!core.diagnostics.contains { $0.featureID == "core-convergence-rational" })
    }
}

@Test func k19FullHistorical1221SourceAnd1101CoreReplayKeeps967BundlesAndEnumeratesNumericChanges() throws {
    struct Row: Decodable {
        let id: String; let request: CompileRequest; let compilation: CompilationAvailability; let core: CoreExportOutcome?
    }
    struct Delta: Codable { let before: [String]; let after: [String] }
    struct Stage: Codable {
        let id: String; let mode: MathMode; let source: String; let legacyCore: String; let convergenceCore: String
        let numericChange: Delta?; let native: String
    }
    let registry = try RegistrySnapshot.featuresDisplayDotlessV2(), compiler = TeXCompiler(registry: registry)
    var buffer = Data()
    var ledger: [Stage] = []
    var compiled = 0, exports = 0, converted = 0, retained = 0
    let decoder = JSONDecoder()
    func consume(_ line: Data) throws {
        let row = try decoder.decode(Row.self, from: line)
        guard case .completed(let historical) = row.compilation else { throw ContractError.invalid("Historical compilation unavailable") }
        let actual = try compiler.compile(row.request)
        #expect(actual == historical)
        #expect(try InspectionEncoding.encode(actual) == InspectionEncoding.encode(historical))
        guard case .compiled(let doc) = actual else {
            ledger.append(.init(id: row.id, mode: row.request.mode, source: "rejected", legacyCore: "notRun", convergenceCore: "notRun", numericChange: nil, native: "notRunByThisFramework")); return
        }
        compiled += 1
        let legacy = try K19.core(doc, registry, target: .candidate2025)
        #expect(legacy == row.core)
        let originalCore = try #require(row.core)
        #expect(try InspectionEncoding.encode(legacy) == InspectionEncoding.encode(originalCore))
        let before = try K19.core(doc, registry)
        let delta: Delta?, oldStatus: String, newStatus: String
        switch (legacy, before) {
        case (.exported(let old), .exported(let new)):
            exports += 1; oldStatus = "exported"; newStatus = "exported"
            try K19.original(new, doc)
            let a = try K19.ruleTokens(old), b = try K19.ruleTokens(new)
            delta = a == b ? nil : Delta(before: a, after: b)
            if delta == nil { #expect(old.markup == new.markup) }
        case (.unsupported, .exported(let new)):
            converted += 1; oldStatus = "unsupported"; newStatus = "exported"; delta = nil
            try K19.original(new, doc)
            #expect(doc.draft.nodes.contains { node in
                guard let fraction = node.generalizedFractionIntent, case .explicit(let length) = fraction.thickness else { return false }
                return length.value > 0
            })
        case (.unsupported(let a), .unsupported(let b)):
            retained += 1; oldStatus = "unsupported"; newStatus = "unsupported"; delta = nil
            #expect(a == b)
        default: throw ContractError.invalid("Unexpected K19 replay disposition for " + row.id)
        }
        #expect(try K19.core(doc, registry) == before) // real second operation
        #expect(try K19.core(doc, registry, target: .candidate2025) == legacy)
        ledger.append(.init(id: row.id, mode: row.request.mode, source: "compiled", legacyCore: oldStatus, convergenceCore: newStatus, numericChange: delta, native: "notRunByThisFramework"))
    }
    try PinnedEvidenceStore.forEachVerifiedChunk("Evidence/Admission/E18/K201/sources.jsonl", root: K19.root) { chunk in
        buffer.append(chunk)
        while let end = buffer.firstIndex(of: 10) {
            let line = Data(buffer[..<end]); buffer.removeSubrange(buffer.startIndex...end)
            if !line.isEmpty { try consume(line) }
        }
    }
    if !buffer.isEmpty { try consume(buffer) }
    #expect(ledger.count == 1221 && compiled == 1101 && exports == 967 && converted == 86 && retained == 48)
    print("B18_K19_ACTUAL_FRAMEWORK_REPLAY_LEDGER=" + String(decoding: try InspectionEncoding.encode(ledger), as: UTF8.self))
}
