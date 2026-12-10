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






