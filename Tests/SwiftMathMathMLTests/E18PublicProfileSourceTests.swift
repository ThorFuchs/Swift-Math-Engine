import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathMathML

/// Consume the one E/A canonical resource. This is a source/Core/projection
/// control, not a private fixture catalogue, loader test or native execution.
@Test func e18PublicNineCanonicalInputsKeepSourceCoreAndProjectionStagesSeparate() throws {
    struct Input: Decodable { let id: String; let source: String; let displayMode: Bool }
    struct Catalog: Decodable { let fixtures: [Input] }
    struct ProjectionStage: Codable { let profile: LayoutProfile; let outcome: String; let nodeID: NodeID? }
    struct Stage: Codable {
        let id: String; let sourceSHA256: String; let context: String; let mode: MathMode
        let source: String; let core: String; let projection: [ProjectionStage]; let native: String
    }
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let data = try Data(contentsOf: root.appendingPathComponent("Sources/SwiftMathFixtureKit/Resources/fixtures-w19-e18-profiles.json"))
    let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    #expect(digest == "e4a744a6fea72cb306cc5d2db59949ad1cb45e634b7ead6206b9904db8e1301c")
    let catalogue = try JSONDecoder().decode(Catalog.self, from: data)
    #expect(catalogue.fixtures.count == 227)
    let inputs = Array(catalogue.fixtures.dropFirst(218))
    let segment = "a18-e18-7ae0e597b0d7edb7", script = "a18-e18-fbd834398ab4f21b"
    let emptyFraction = "a18-e18-c40254ec96fbe9b3", nestedFraction = "a18-e18-24f34f454b45877c"
    let radical = "a18-e18-56f5b526b4124e5a", syntax = "a18-e18-165a53a19344f829"
    let unselected = Set(["a18-e18-55038328ce810a71", segment, "a18-e18-e4d8cd289c4addeb", "a18-e18-9cae2092de902872"])
    #expect(Set(inputs.map(\.id)) == unselected.union([script, emptyFraction, nestedFraction, radical, syntax]))
    // Do not decode the catalogue's reference 'expected' field into a native
    // assertion. These finite source and logical boundary rules are B-owned.
    let contexts: [(String, RegistrySnapshot)] = [("e727", try .featuresDisplayDotlessV2()), ("cebd", try .featuresPrimaryDotless())]
    var ledger: [Stage] = [], compiled = 0, rejected = 0, coreExports = 0, coreUnsupported = 0
    var projections = 0, projectionUnsupported = 0
    let projector = OpenTypeSemanticProjector()
    for (context, registry) in contexts {
        let engine = MathEngine(compiler: TeXCompiler(registry: registry),
            exporter: CoreExporter(registry: registry, middleSpacing: .classlessMiddle))
        for row in inputs {
            let mode: MathMode = row.displayMode ? .display : .inline
            let hash = SHA256.hash(data: Data(row.source.utf8)).map { String(format: "%02x", $0) }.joined()
            let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: row.id, revision: 1),
                text: row.source, profile: .katex019)), registry: registry.identity, mode: mode)
            guard case .completed(let source) = try engine.compile(request) else { throw ContractError.invalid("Real public source dependency missing") }
            if row.id == syntax || (context == "cebd" && unselected.contains(row.id)) {
                guard case .rejected(let diagnostics) = source else { throw ContractError.invalid("Expected original source boundary: " + row.id) }
                #expect(diagnostics.first?.code == (row.id == syntax ? .invalidSyntax : .unsupportedFeature))
                #expect(diagnostics.first?.backend == .source && diagnostics.first?.spans.isEmpty == false)
                rejected += 1
                ledger.append(.init(id: row.id, sourceSHA256: hash, context: context, mode: mode,
                    source: "rejected", core: "notRun", projection: [], native: "notRunByThisSourceTest"))
                continue
            }
            guard case .compiled(let doc) = source else { throw ContractError.invalid("Expected real public-input compilation: " + row.id) }
            compiled += 1
            #expect(doc.draft.sources == request.sources && doc.draft.registry == request.registry && doc.draft.mode == mode)
            let saved = try InspectionEncoding.encode(doc), before = try engine.export(doc)
            let coreStage: String
            if context == "e727" && row.id == segment {
                guard case .unsupported(let diagnostics) = before else { throw ContractError.invalid("Capped segment Core gap was erased") }
                #expect(diagnostics.first?.code == .unsupportedFeature && diagnostics.first?.spans.isEmpty == false)
                coreUnsupported += 1; coreStage = "unsupported"
            } else {
                guard case .exported(let bundle) = before else { throw ContractError.invalid("Expected independent logical Core: " + row.id) }
                #expect(bundle.notation == doc && bundle.coreSnapshot == .candidate2025)
                #expect(bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
                let xml = try XMLDocument(xmlString: bundle.markup)
                let annotation = try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue
                #expect(annotation?.utf8.elementsEqual(row.source.utf8) == true)
                for node in doc.draft.nodes { #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").count == 1) }
                if row.id == "a18-e18-e4d8cd289c4addeb" {
                    #expect(bundle.diagnostics.contains { $0.featureID == "core-continued-fraction-strut" && $0.code == .fidelityLoss })
                }
                coreExports += 1; coreStage = "exported"
            }
            var stages: [ProjectionStage] = []
            if context == "cebd" {
                for profile in [LayoutProfile.openTypeO1V2, .openTypeO2] {
                    let admits = row.id == script || (profile == .openTypeO2 && [emptyFraction, nestedFraction].contains(row.id))
                    do {
                        let projection = try projector.project(doc, profile: profile)
                        #expect(admits)
                        #expect(projection.document == doc && projection.profile == profile)
                        #expect(try projector.validate(projection) == projection)
                        if row.id == emptyFraction { #expect(projection.atoms.isEmpty) }
                        projections += 1; stages.append(.init(profile: profile, outcome: "projected", nodeID: nil))
                    } catch let failure as OpenTypeProjectionFailure {
                        #expect(!admits && failure.code == .unsupportedFeature)
                        let id = try #require(failure.nodeID), owner = try #require(doc.draft.nodes.first { $0.id == id })
                        #expect(!owner.origin.spans.isEmpty)
                        if row.id == radical {
                            guard case .radical = owner.kind else { throw ContractError.invalid("Radical projection failure lost original owner") }
                        }
                        projectionUnsupported += 1; stages.append(.init(profile: profile, outcome: "unsupported", nodeID: id))
                    }
                    // A real second public Core call, including on unsupported
                    // projection. No source/native status is copied into Core.
                    #expect(try engine.export(doc) == before)
                }
            }
            #expect(try engine.export(doc) == before)
            #expect(try InspectionEncoding.encode(doc) == saved)
            ledger.append(.init(id: row.id, sourceSHA256: hash, context: context, mode: mode,
                source: "compiled", core: coreStage, projection: stages, native: "notRunByThisSourceTest"))
        }
    }
    #expect(ledger.count == 18 && compiled == 12 && rejected == 6 && coreExports == 11 && coreUnsupported == 1)
    #expect(projections == 4 && projectionUnsupported == 4)
    print("B18_E18_PUBLIC_NINE_SOURCE_CORE_LEDGER=" + String(decoding: try InspectionEncoding.encode(ledger), as: UTF8.self))
}
