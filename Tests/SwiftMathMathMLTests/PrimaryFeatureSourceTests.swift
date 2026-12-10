// B-owned schema8 source/typed controls. No native/reference acceptance assertions.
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

private enum FeatureSourceControl {
    static func request(_ text: String, _ registry: RegistrySnapshot, mode: MathMode = .inline,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B15.feature.source", revision: 1),
            text: text, profile: .katex019)), registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ text: String, _ registry: RegistrySnapshot, mode: MathMode = .inline,
                        budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let outcome = try MathEngine(compiler: TeXCompiler(registry: registry)).compile(request(text, registry, mode: mode, budgets: budgets))
        guard case .completed(.compiled(let doc)) = outcome else { throw ContractError.invalid("Actual feature source rejected: \(text): \(outcome)") }
        #expect(doc.schemaVersion == 8 && doc.draft.atomContractRevision == FeatureContract.revision)
        let expectedProducer = registry.identity == (try RegistrySnapshot.featuresPrimaryDotlessIdentity)
            ? "W16.B.TeX.features-dotless.v1" : "W16.B.TeX.features.v1"
        #expect(doc.draft.producer == .compatibilityCompiler(revision: expectedProducer))
        #expect(doc.draft.registry == registry.identity && doc.draft.sources.primary.text == text)
        #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(doc)) == doc)
        for node in doc.draft.nodes { try doc.draft.sources.validate(node.origin) }
        return doc
    }
    static func root(_ doc: ValidatedNotationDocument) throws -> NotationNode {
        try #require(doc.draft.nodes.first { $0.id == doc.draft.root })
    }
    static func text(_ spans: [SourceSpan], _ doc: ValidatedNotationDocument) -> [String] {
        let bytes = Array(doc.draft.sources.primary.text.utf8)
        return spans.map { String(decoding: bytes[$0.start..<$0.end], as: UTF8.self) }
    }
    static func reject(_ text: String, _ registry: RegistrySnapshot, code: Diagnostic.Code,
                       budgets: EngineBudgets = .init()) throws {
        guard case .rejected(let errors) = try TeXCompiler(registry: registry).compile(request(text, registry, budgets: budgets)) else {
            Issue.record("Expected explicit feature rejection: \(text)"); return
        }
        #expect(errors.map(\.code) == [code])
        #expect(errors.allSatisfy { $0.backend == .source && !$0.spans.isEmpty })
    }
    static func export(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> CoreExportBundle {
        let result = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025)
        guard case .exported(let bundle) = result else { throw ContractError.invalid("Actual feature Core did not export: \(result)") }
        #expect(bundle.notation == doc && bundle.stylesheetRevision == "W16.B.Core.features.v1")
        #expect(bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
        #expect(bundle.diagnostics.contains { $0.code == .fidelityLoss && $0.severity == .warning && $0.backend == .core && $0.featureID == "core-features" && !$0.spans.isEmpty })
        let xml = try XMLDocument(xmlString: bundle.markup)
        #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue == doc.draft.sources.primary.text)
        let linked = try xml.nodes(forXPath: "//*[@data-node]")
        #expect(linked.count == doc.draft.nodes.count)
        for node in doc.draft.nodes {
            let owners = try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']")
            #expect(owners.count == 1)
            let owner = try #require(owners.first as? XMLElement)
            let origin = try #require(owner.sm02Attribute(forName: "data-origin")?.stringValue)
            #expect(try JSONDecoder().decode(NotationOrigin.self, from: Data(origin.utf8)) == node.origin)
        }
        return bundle
    }
    static func manual(_ doc: ValidatedNotationDocument, nodes: [NotationNode]) throws -> ValidatedNotationDocument {
        try .init(.init(sources: doc.draft.sources, registry: doc.draft.registry, mode: doc.draft.mode,
            producer: .manualContractFixture(id: "B15.feature.adversarial"), root: doc.draft.root,
            nodes: nodes, atomContractRevision: doc.draft.atomContractRevision), budgets: doc.budgets)
    }
}















