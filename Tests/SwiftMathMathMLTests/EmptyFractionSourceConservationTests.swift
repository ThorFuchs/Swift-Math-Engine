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

private enum F0Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent() }
    static func request(_ text: String, registry: RegistrySnapshot, mode: MathMode = .display, id: String = "B19.F0") throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: id, revision: 1), text: text, profile: .katex019)),
            registry: registry.identity, mode: mode)
    }
    static func compiled(_ request: CompileRequest, registry: RegistrySnapshot) throws -> ValidatedNotationDocument {
        let outcome = try TeXCompiler(registry: registry).compile(request)
        guard case .compiled(let doc) = outcome else { throw ContractError.invalid("F0 source=" + request.sources.primary.text + "; actual=" + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self)) }
        return doc
    }
    /// Independent test control over the existing public compiler. This is not
    /// the E admission wrapper or a production blank/authentication API.
    static func canonicalReplay(_ document: ValidatedNotationDocument, request: CompileRequest) throws -> ValidatedNotationDocument? {
        let registry = try RegistrySnapshot.featuresConvergenceDotless()
        guard case .compiled(let canonical) = try TeXCompiler(registry: registry).compile(request),
              try InspectionEncoding.encode(canonical) == InspectionEncoding.encode(document) else { return nil }
        return canonical
    }
    static func core(_ doc: ValidatedNotationDocument, registry: RegistrySnapshot, target: CoreTarget = .convergenceW19) throws -> CoreExportBundle {
        let outcome = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: target)
        guard case .exported(let bundle) = outcome else { throw ContractError.invalid("F0 Core=" + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self)) }
        #expect(bundle.notation == doc && bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
        let xml = try XMLDocument(xmlString: bundle.markup)
        #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue?.utf8.elementsEqual(doc.draft.sources.primary.text.utf8) == true)
        for node in doc.draft.nodes { #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").count == 1) }
        return bundle
    }
    /// Source grammar fact only. This is NOT an actual-layout blank validator.
    /// A fraction is never an empty wrapper: compatibility padding stays positive.
    static func emptyWrappers(_ id: NodeID, doc: ValidatedNotationDocument) -> Bool {
        let nodes = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
        var stack = [id], count = 0
        while let id = stack.popLast() {
            guard let n = nodes[id], count < nodes.count else { return false }; count += 1
            guard n.fontScope == nil, n.fontRecipe == nil, n.atomClassOverride == nil, n.operatorIntent == nil,
                  n.delimiterIntent == nil, n.fenceIntent == nil, n.operatorNameAtom == nil,
                  n.glueIntent == nil, n.spaceIntent == nil, n.decorationIntent == nil,
                  n.generalizedFractionIntent == nil else { return false }
            switch n.kind {
            case .row(let children): stack += children.reversed()
            case .group(let child): stack.append(child)
            default: return false
            }
        }
        return true
    }
    static func outerFraction(_ doc: ValidatedNotationDocument) throws -> NotationNode {
        let nodes = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
        var stack = [doc.draft.root]
        while let id = stack.popLast(), let node = nodes[id] {
            if case .fraction = node.kind { return node }
            stack += node.kind.children.reversed()
        }
        throw ContractError.invalid("Missing original fraction")
    }
}

@Test func w20OriginalProfile5SourceTreesKeepRealOwnersAndIndependentCore() throws {
    struct Execution: Decodable { let request: CompileRequest; let compilation: CompilationAvailability }
    struct Row: Decodable { let execution: Execution }
    struct Report: Decodable { let observations: [Row] }
    let path = "Launch/W20/common/Inputs/Findings/ORIGINAL_EMPTY_FRACTION_LAB_REPORT.json"
    let report = try JSONDecoder().decode(Report.self, from: Data(contentsOf: F0Source.root.appendingPathComponent(path)))
    #expect(report.observations.count == 2)
    let registry = try RegistrySnapshot.featuresDisplayDotlessV2()
    for row in report.observations {
        guard case .completed(.compiled(let saved)) = row.execution.compilation else { throw ContractError.invalid("Saved report lacks actual B source") }
        let actual = try F0Source.compiled(row.execution.request, registry: registry)
        #expect(try InspectionEncoding.encode(actual) == InspectionEncoding.encode(saved))
        let before = try F0Source.core(actual, registry: registry, target: .candidate2025)
        #expect(before.stylesheetRevision == "W18.B.Core.features-display.v2")
        let owner = try F0Source.outerFraction(actual)
        if actual.draft.nodes.count == 5 {
            #expect(owner.id.rawValue == 4)
            guard case .fraction(let n, let d, .inherited, true) = owner.kind else { throw ContractError.invalid("Original ordinary rule semantics lost") }
            #expect(n.rawValue == 1 && d.rawValue == 3 && owner.generalizedFractionIntent == nil)
            #expect(F0Source.emptyWrappers(n, doc: actual) && F0Source.emptyWrappers(d, doc: actual))
        } else {
            #expect(actual.draft.nodes.count == 13)
            #expect(actual.draft.nodes.filter { if case .fraction = $0.kind { true } else { false } }.count == 3)
        }
        #expect(try F0Source.core(actual, registry: registry, target: .candidate2025) == before)
    }
}

@Test func w20AllProposedSourcesKeepCanonicalCompilationAndCoreWithoutUsingPaintLabels() throws {
    struct Input: Decodable { let id: String; let source: String; let modes: [MathMode] }
    struct Corpus: Decodable { let cases: [Input] }
    let corpus = try JSONDecoder().decode(Corpus.self, from: Data(contentsOf: F0Source.root.appendingPathComponent("Launch/W20/common/FRACTION_BOUNDARY_PROPOSAL.json")))
    #expect(corpus.cases.count == 58 && Set(corpus.cases.map(\.id)).count == 58)
    let malformed = Set(["w20-f-negative-missing-close", "w20-f-negative-missing-input-close", "w20-f-negative-unclosed-null"])
    let registry = try RegistrySnapshot.featuresConvergenceDotless(), compiler = TeXCompiler(registry: registry)
    // referenceExpected/paintRequirement are deliberately not decoded. Packet
    // genuineBlank, especially nested-empty, is not an admitted expectation.
    for row in corpus.cases {
        for mode in row.modes {
            let request = try F0Source.request(row.source, registry: registry, mode: mode, id: row.id + "." + mode.rawValue)
            let outcome = try compiler.compile(request)
            if malformed.contains(row.id) {
                guard case .rejected(let diagnostics) = outcome else { throw ContractError.invalid("Malformed current source accepted: " + row.id) }
                #expect(diagnostics.first?.code == .invalidSyntax && diagnostics.first?.backend == .source)
                continue
            }
            guard case .compiled(let doc) = outcome else { throw ContractError.invalid("Valid existing source rejected: " + row.id) }
            #expect(doc.draft.sources == request.sources && doc.draft.producer == .compatibilityCompiler(revision: "W19.B.TeX.features-display.v1"))
            let encoded = try InspectionEncoding.encode(doc), before = try F0Source.core(doc, registry: registry)
            #expect(before.stylesheetRevision == "W19.B.Core.convergence.v1")
            let replayCandidate = try F0Source.canonicalReplay(doc, request: request) // actual additional replay work
            let replay = try #require(replayCandidate)
            #expect(try InspectionEncoding.encode(replay) == encoded)
            #expect(try F0Source.core(replay, registry: registry) == before)
        }
    }
}

@Test func w20NestedPaddingNullAdvanceAndScriptsAreNotEmptyWidthSourceChildren() throws {
    let registry = try RegistrySnapshot.featuresConvergenceDotless()
    for style in [#"\displaystyle "#, #"\textstyle "#, #"\scriptstyle "#, #"\scriptscriptstyle "#] {
        for mode in [MathMode.inline, .display] {
            let text = style + #"\frac{\frac{}{}}{\frac{}{}}"#
            let doc = try F0Source.compiled(F0Source.request(text, registry: registry, mode: mode), registry: registry)
            let owner = try F0Source.outerFraction(doc)
            guard case .fraction(let n, let d, _, true) = owner.kind else { throw ContractError.invalid("Nested requested bar missing") }
            #expect(!F0Source.emptyWrappers(n, doc: doc) && !F0Source.emptyWrappers(d, doc: doc))
            #expect(doc.draft.nodes.filter { if case .fraction = $0.kind { true } else { false } }.count == 3)
            #expect(!doc.draft.nodes.contains { if case .atom = $0.kind { true } else { false } })
            _ = try F0Source.core(doc, registry: registry)
        }
    }
    for text in [#"\frac{\left.\right.}{}"#, #"\frac{}{\left.\right.}"#,
                 #"\left.\frac{\left.\right.}{}\right."#] {
        let doc = try F0Source.compiled(F0Source.request(text, registry: registry), registry: registry)
        let owner = try F0Source.outerFraction(doc)
        guard case .fraction(let n, let d, _, true) = owner.kind else { throw ContractError.invalid("Null-space bar owner missing") }
        #expect(!F0Source.emptyWrappers(n, doc: doc) || !F0Source.emptyWrappers(d, doc: doc))
        let endpoints = doc.draft.nodes.filter { $0.delimiterIntent != nil }
        #expect(endpoints.count >= 2)
        for endpoint in endpoints { #expect(endpoint.delimiterIntent?.definition?.logicalText == "" && endpoint.delimiterIntent?.nullPolicy == .texNullSpace) }
        _ = try F0Source.core(doc, registry: registry)
    }
    let script = try F0Source.compiled(F0Source.request(#"\frac{}{}^x"#, registry: registry), registry: registry)
    let root = try #require(script.draft.nodes.first { $0.id == script.draft.root })
    guard case .scripts(_, _, .some(let upper), .side) = root.kind else { throw ContractError.invalid("Original script attachment lost") }
    #expect(!F0Source.emptyWrappers(upper, doc: script))
    #expect(script.draft.nodes.contains { if case .atom("x", .identifier, .ordinary, .italic) = $0.kind { true } else { false } })
}

@Test func w20StructurallyValidProducerLabelCannotAuthenticateAChangedSourceTree() throws {
    let registry = try RegistrySnapshot.featuresConvergenceDotless()
    let empty = try F0Source.compiled(F0Source.request(#"\frac{}{}"#, registry: registry), registry: registry)
    let positiveRequest = try F0Source.request(#"\frac{a}{b}"#, registry: registry)
    let positive = try F0Source.compiled(positiveRequest, registry: registry)
    // Synthetic negative: all nodes remain structurally valid with contained
    // spans, real compiler label and the actual positive request's source archive.
    // Source derivation must be rechecked through the real public compiler.
    let forged = try ValidatedNotationDocument(.init(sources: positiveRequest.sources, registry: positiveRequest.registry,
        mode: positiveRequest.mode, producer: positive.draft.producer, root: empty.draft.root,
        nodes: empty.draft.nodes, atomContractRevision: empty.draft.atomContractRevision), budgets: positiveRequest.budgets)
    #expect(forged.draft.producer == positive.draft.producer && forged.draft.sources == positiveRequest.sources)
    #expect(try InspectionEncoding.encode(forged) != InspectionEncoding.encode(positive))
    let actual = try F0Source.compiled(positiveRequest, registry: registry)
    #expect(try InspectionEncoding.encode(actual) == InspectionEncoding.encode(positive))
    #expect(try InspectionEncoding.encode(actual) != InspectionEncoding.encode(forged))
    #expect(try F0Source.canonicalReplay(forged, request: positiveRequest) == nil)
    #expect(try F0Source.canonicalReplay(positive, request: positiveRequest) == positive)
    let malformed = try F0Source.request(#"\frac{a}{b"#, registry: registry)
    let invalidSourceClaim = try ValidatedNotationDocument(.init(sources: malformed.sources, registry: malformed.registry,
        mode: malformed.mode, producer: empty.draft.producer, root: empty.draft.root,
        nodes: empty.draft.nodes, atomContractRevision: empty.draft.atomContractRevision), budgets: malformed.budgets)
    #expect(try F0Source.canonicalReplay(invalidSourceClaim, request: malformed) == nil)
    guard case .rejected(let diagnostics) = try TeXCompiler(registry: registry).compile(malformed) else { throw ContractError.invalid("Malformed forged source was authenticated") }
    #expect(diagnostics.first?.code == .invalidSyntax)
}

@Test func w20ConvergenceAuthenticationRejectsForeignContextRequestBudgetAndProducer() throws {
    let registry = try RegistrySnapshot.featuresConvergenceDotless()
    let request = try F0Source.request(#"\frac{}{}"#, registry: registry)
    let doc = try F0Source.compiled(request, registry: registry)
    for old in [try RegistrySnapshot.featuresDisplayDotlessV2(), try .featuresPrimaryDotless()] {
        let otherRequest = try F0Source.request(#"\frac{}{}"#, registry: old)
        let other = try F0Source.compiled(otherRequest, registry: old)
        #expect(try F0Source.canonicalReplay(other, request: otherRequest) == nil)
    }
    let differentSource = try F0Source.request(#"\frac{a}{b}"#, registry: registry)
    #expect(try F0Source.canonicalReplay(doc, request: differentSource) == nil)
    let differentMode = try F0Source.request(#"\frac{}{}"#, registry: registry, mode: .inline)
    #expect(try F0Source.canonicalReplay(doc, request: differentMode) == nil)
    let differentBudget = try CompileRequest(sources: request.sources, registry: request.registry, mode: request.mode,
        budgets: .init(tokens: request.budgets.tokens - 1))
    #expect(try F0Source.canonicalReplay(doc, request: differentBudget) == nil)
    let manual = try ValidatedNotationDocument(.init(sources: doc.draft.sources, registry: doc.draft.registry,
        mode: doc.draft.mode, producer: .manualContractFixture(id: "B19.forged-producer"), root: doc.draft.root,
        nodes: doc.draft.nodes, atomContractRevision: doc.draft.atomContractRevision), budgets: doc.budgets)
    #expect(try F0Source.canonicalReplay(manual, request: request) == nil)
    let authenticCandidate = try F0Source.canonicalReplay(doc, request: request)
    let authentic = try #require(authenticCandidate)
    #expect(try InspectionEncoding.encode(authentic) == InspectionEncoding.encode(doc))
}

@Test func w20CanonicalUnicodeEqualityDoesNotReplaceExactOriginalSourceBytes() throws {
    let registry = try RegistrySnapshot.featuresConvergenceDotless()
    // Both comments end with a newline and are within the existing lexer policy.
    // The same source key and canonically equivalent String are intentionally used.
    let composed = "\\frac{}{}% caf\u{00E9}\n"
    let decomposed = "\\frac{}{}% cafe\u{0301}\n"
    #expect(composed == decomposed)
    #expect(!composed.utf8.elementsEqual(decomposed.utf8))
    let original = try F0Source.request(composed, registry: registry)
    let changed = try F0Source.request(decomposed, registry: registry)
    #expect(original != changed) // SourceDocument already implements exact UTF-8 equality.
    let first = try F0Source.compiled(original, registry: registry)
    let second = try F0Source.compiled(changed, registry: registry)
    #expect(try InspectionEncoding.encode(original) != InspectionEncoding.encode(changed))
    #expect(try InspectionEncoding.encode(first) != InspectionEncoding.encode(second))
    #expect(try F0Source.canonicalReplay(first, request: changed) == nil)
    #expect(try F0Source.canonicalReplay(second, request: original) == nil)
    let firstCandidate = try F0Source.canonicalReplay(first, request: original)
    let firstReplay = try #require(firstCandidate)
    let secondCandidate = try F0Source.canonicalReplay(second, request: changed)
    let secondReplay = try #require(secondCandidate)
    #expect(try InspectionEncoding.encode(firstReplay) == InspectionEncoding.encode(first))
    #expect(try InspectionEncoding.encode(secondReplay) == InspectionEncoding.encode(second))
    let firstCore = try F0Source.core(first, registry: registry)
    let secondCore = try F0Source.core(second, registry: registry)
    #expect(try F0Source.core(firstReplay, registry: registry) == firstCore)
    #expect(try F0Source.core(secondReplay, registry: registry) == secondCore)
}
