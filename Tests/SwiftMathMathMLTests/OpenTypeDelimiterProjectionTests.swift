import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathMathML

private enum O3Source {
    static func request(_ source: String, id: String = "B18.O3", mode: MathMode = .inline,
                        registry: RegistrySnapshot, budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: id, revision: 1), text: source, profile: .katex019)),
                  registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ source: String, id: String = "B18.O3", mode: MathMode = .inline,
                        registry: RegistrySnapshot, budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let outcome = try TeXCompiler(registry: registry).compile(request(source, id: id, mode: mode, registry: registry, budgets: budgets))
        guard case .compiled(let doc) = outcome else {
            throw ContractError.invalid("Expected source " + source + ": " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self))
        }
        return doc
    }
    static func core(_ doc: ValidatedNotationDocument, registry: RegistrySnapshot) throws -> CoreExportOutcome {
        try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025)
    }
    static func requireCore(_ outcome: CoreExportOutcome) throws {
        guard case .exported = outcome else {
            throw ContractError.invalid("Expected independent logical Core: " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self))
        }
    }
    static func failure(_ body: () throws -> Void) throws -> OpenTypeProjectionFailure {
        do { try body() } catch let e as OpenTypeProjectionFailure { return e }
        throw ContractError.invalid("Expected real semantic boundary failure")
    }
    static func assertOriginal(_ p: OpenTypeSemanticProjection, doc: ValidatedNotationDocument) throws {
        #expect(p.document == doc && p.profile == .openTypeO3)
        #expect(p.producer == "W19.B.OpenType.delimiters.v1")
        #expect(p.semanticMap.digest.hex == "a08193e55eb5b1f89477278f459b0374d5ab1825e9ef139c3135444aa399921a")
        let normal = doc.draft.nodes.compactMap { n -> NodeID? in
            if case .atom = n.kind, n.delimiterIntent == nil { return n.id }; return nil
        }
        let endpoints = doc.draft.nodes.filter { $0.delimiterIntent != nil }
        #expect(p.atoms.map(\.nodeID) == normal)
        #expect(p.delimiters.map(\.nodeID) == endpoints.map(\.id))
        #expect(Set(normal).isDisjoint(with: Set(endpoints.map(\.id))))
        for (entry, node) in zip(p.delimiters, endpoints) {
            #expect(entry.intent == node.delimiterIntent)
            #expect(entry.logicalScalar == entry.intent.definition?.logicalText.unicodeScalars.first?.value)
            #expect(entry.intent.nullPolicy == .texNullSpace)
            #expect(entry.intent.atomClass == (entry.intent.side == .left ? .open : .close))
            try doc.draft.sources.validate(node.origin)
        }
    }
}

@Test func o3OriginalPublicDelimiterCorpusKeepsLogical14NullTreesAndIndependentCore() throws {
    struct Row: Decodable { let id: String; let source: String }
    struct Corpus: Decodable { let cases: [Row] }
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let corpus = try JSONDecoder().decode(Corpus.self, from: Data(contentsOf: root.appendingPathComponent("Launch/W19/common/OPENTYPE_DELIMITER_CORPUS_PROPOSAL.json")))
    let negatives = Set(["w19-o3-negative-unmatched", "w19-o3-negative-bad-right"])
    let positives = corpus.cases.filter { !negatives.contains($0.id) }
    #expect(positives.count == 52 && corpus.cases.count == 54)
    let registry = try RegistrySnapshot.featuresPrimaryDotless(), projector = OpenTypeSemanticProjector()
    var logical = Set<UInt32>(), nulls = 0
    for row in positives {
        for mode in [MathMode.inline, .display] {
            let doc = try O3Source.compile(row.source, id: row.id + "." + mode.rawValue, mode: mode, registry: registry)
            let saved = try InspectionEncoding.encode(doc), before = try O3Source.core(doc, registry: registry)
            try O3Source.requireCore(before)
            let projection = try projector.project(doc, profile: .openTypeO3)
            try O3Source.assertOriginal(projection, doc: doc)
            #expect(try projector.validate(projection) == projection)
            #expect(try O3Source.core(doc, registry: registry) == before)
            #expect(try InspectionEncoding.encode(doc) == saved)
            for d in projection.delimiters {
                if let scalar = d.logicalScalar { logical.insert(scalar) } else { nulls += 1 }
                // Source meanings remain divides/parallel, never physical lookup |/‖.
                if row.id.hasPrefix("w19-o3-bar-") { #expect(d.logicalScalar == 0x2223) }
                if row.id.hasPrefix("w19-o3-norm-") { #expect(d.logicalScalar == 0x2225) }
            }
        }
    }
    #expect(logical == [40, 41, 91, 93, 123, 125, 8739, 8741, 8968, 8969, 8970, 8971, 10216, 10217])
    #expect(nulls == 4)
}

@Test func o3UnsupportedSourceAndSemanticStagesKeepRealNodeAttributionAndCore() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless(), projector = OpenTypeSemanticProjector()
    let boundaries = [#"\bigl("#, #"\left(x\middle|y\right)"#, "(", #"\left/ x\right\backslash"#,
                      #"\mathit{x}"#, #"\sum"#, #"\hat{x}"#, #"\sqrt{x}"#, #"\binom{a}{b}"#, #"\quad"#]
    for source in boundaries {
        let doc = try O3Source.compile(source, registry: registry)
        let before = try O3Source.core(doc, registry: registry)
        try O3Source.requireCore(before)
        let failure = try O3Source.failure { _ = try projector.project(doc, profile: .openTypeO3) }
        #expect(failure.code == .unsupportedFeature)
        let nodeID = try #require(failure.nodeID)
        let node = try #require(doc.draft.nodes.first { $0.id == nodeID })
        #expect(!node.origin.spans.isEmpty)
        for span in node.origin.spans { _ = try doc.draft.sources.primary.slice(span) }
        #expect(try O3Source.core(doc, registry: registry) == before)
    }
    for source in [#"\genfrac{}{}{}{}{a}{b}"#, #"\cfrac{a}{b}"#, #"\left(x"#, #"\left(x\right\bogus"#] {
        guard case .rejected(let diagnostics) = try TeXCompiler(registry: registry).compile(O3Source.request(source, registry: registry)) else {
            Issue.record("Unadmitted/malformed source must not become a projection success"); continue
        }
        #expect(!diagnostics.isEmpty && diagnostics.allSatisfy { $0.backend == .source && !$0.spans.isEmpty })
    }
    let foreign = try RegistrySnapshot.featuresDisplayDotlessV2()
    let doc = try O3Source.compile(#"\left(x\right)"#, registry: foreign)
    let before = try O3Source.core(doc, registry: foreign)
    try O3Source.requireCore(before)
    let wrongContext = try O3Source.failure { _ = try projector.project(doc, profile: .openTypeO3) }
    #expect(wrongContext.code == .resourceMismatch && wrongContext.nodeID == nil)
    #expect(try O3Source.core(doc, registry: foreign) == before)
}

@Test func o3RecomputingValidationRejectsForgedMeaningAndRetainedUnsupportedIntent() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless(), projector = OpenTypeSemanticProjector()
    let doc = try O3Source.compile(#"\left(x+1\right)"#, registry: registry)
    let correct = try projector.project(doc, profile: .openTypeO3)
    let first = try #require(correct.atoms.first)
    let changed = try correct.atoms.map {
        try OpenTypeSemanticAtom(nodeID: $0.nodeID, scalars: $0.nodeID == first.nodeID ? [0x1D434] : $0.scalars,
                                 atomClass: $0.atomClass, variant: $0.variant)
    }
    let forged = try OpenTypeSemanticProjection(document: doc, semanticMap: correct.semanticMap,
        producer: correct.producer, atoms: changed, profile: .openTypeO3, delimiters: correct.delimiters)
    let failure = try O3Source.failure { _ = try projector.validate(forged) }
    #expect(failure.code == .resourceMismatch && failure.nodeID == first.nodeID)
    #expect(throws: ContractError.self) {
        try OpenTypeSemanticProjection(document: doc, semanticMap: correct.semanticMap, producer: correct.producer,
            atoms: correct.atoms, profile: .openTypeO3, delimiters: Array(correct.delimiters.reversed()))
    }
    #expect(throws: ContractError.self) {
        try OpenTypeSemanticProjection(document: doc, semanticMap: correct.semanticMap, producer: correct.producer,
            atoms: correct.atoms, profile: .openTypeO3, delimiters: Array(correct.delimiters.dropLast()))
    }
    let left = try #require(correct.delimiters.first), right = try #require(correct.delimiters.last)
    let substituted = try OpenTypeSemanticDelimiter(nodeID: left.nodeID, logicalScalar: right.logicalScalar, intent: right.intent)
    #expect(throws: ContractError.self) {
        try OpenTypeSemanticProjection(document: doc, semanticMap: correct.semanticMap, producer: correct.producer,
            atoms: correct.atoms, profile: .openTypeO3, delimiters: [substituted, right])
    }
    #expect(throws: ContractError.self) {
        try OpenTypeSemanticDelimiter(nodeID: left.nodeID, logicalScalar: nil, intent: left.intent)
    }
    let hidden = try O3Source.compile(#"\left.\right.\quad"#, registry: registry)
    let hiddenEntries = try hidden.draft.nodes.compactMap { n -> OpenTypeSemanticDelimiter? in
        guard let intent = n.delimiterIntent else { return nil }
        return try .init(nodeID: n.id, logicalScalar: nil, intent: intent)
    }
    let shallow = try OpenTypeSemanticProjection(document: hidden,
        semanticMap: OpenTypeMathContract.semanticMapIdentity(for: .openTypeO3),
        producer: OpenTypeSemanticProjector.delimiterProducer, atoms: [], profile: .openTypeO3, delimiters: hiddenEntries)
    let before = try O3Source.core(hidden, registry: registry)
    try O3Source.requireCore(before)
    let retainedIntent = try O3Source.failure { _ = try projector.validate(shallow) }
    #expect(retainedIntent.code == .unsupportedFeature)
    #expect(hidden.draft.nodes.first { $0.id == retainedIntent.nodeID }?.spaceIntent != nil)
    #expect(try O3Source.core(hidden, registry: registry) == before)
}

@Test func o3NullEndpointsDebitOneGlobalPayloadBudgetAndCallsRemainFresh() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless(), projector = OpenTypeSemanticProjector()
    let source = #"\left.\right.\left.\right."#
    let limited = try O3Source.compile(source, registry: registry, budgets: .init(drawOperations: 3))
    let endpoints = limited.draft.nodes.filter { $0.delimiterIntent != nil }
    #expect(endpoints.count == 4)
    let failure = try O3Source.failure { _ = try projector.project(limited, profile: .openTypeO3) }
    #expect(failure.code == .resourceExhausted && failure.nodeID == endpoints.last?.id)
    let exact = try O3Source.compile(source, registry: registry, budgets: .init(drawOperations: 4))
    let projection = try projector.project(exact, profile: .openTypeO3)
    #expect(projection.atoms.isEmpty && projection.delimiters.count == 4 && projection.delimiters.allSatisfy { $0.logicalScalar == nil })
    #expect(try projector.validate(projection) == projection)
    let next = try O3Source.compile(#"\left(x\right)"#, registry: registry)
    #expect(try projector.project(next, profile: .openTypeO3) == projector.project(next, profile: .openTypeO3))
}

@Test func o3WireProfileMapPartitionsDoNotBroadenOld69OrDefaultDecode() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless(), projector = OpenTypeSemanticProjector()
    let oldDoc = try O3Source.compile("x", registry: registry), old = try projector.project(oldDoc)
    let oldJSON = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(old)) as? [String: Any])
    #expect(oldJSON["profile"] == nil && oldJSON["delimiters"] == nil)
    #expect(try JSONDecoder().decode(OpenTypeSemanticProjection.self, from: InspectionEncoding.encode(old)) == old)
    let doc = try O3Source.compile(#"\left.\frac{x}{y}\right)"#, registry: registry)
    let projection = try projector.project(doc, profile: .openTypeO3)
    #expect(try JSONDecoder().decode(OpenTypeSemanticProjection.self, from: InspectionEncoding.encode(projection)) == projection)
    var wire = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(projection)) as? [String: Any])
    wire.removeValue(forKey: "profile")
    let missingProfile = try JSONSerialization.data(withJSONObject: wire)
    #expect(throws: ContractError.self) { try JSONDecoder().decode(OpenTypeSemanticProjection.self, from: missingProfile) }
    for profile in [LayoutProfile.openTypeO1, .openTypeO1V2, .openTypeO2] {
        let before = try O3Source.core(doc, registry: registry)
        let failure = try O3Source.failure { _ = try projector.project(doc, profile: profile) }
        #expect(failure.code == .unsupportedFeature && failure.nodeID != nil)
        #expect(try O3Source.core(doc, registry: registry) == before)
    }
    #expect(throws: ContractError.self) {
        try OpenTypeSemanticAtom(nodeID: projection.delimiters[0].nodeID, scalars: [0x2223], atomClass: .open, variant: .normal)
    }
    #expect(throws: ContractError.self) {
        try OpenTypeSemanticProjection(document: doc, semanticMap: OpenTypeMathContract.semanticMapIdentity,
            producer: OpenTypeSemanticProjector.fractionProducer, atoms: projection.atoms, profile: .openTypeO2,
            delimiters: projection.delimiters)
    }
}
