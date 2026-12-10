import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
#if os(Linux)
import Crypto
#else
import CryptoKit
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum MiddlePolicyChecks {
    static func sha(_ bytes: Data) -> String { SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined() }
    static func compile(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        id: String = "B11.Core.policy", budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: id, revision: 1), text: source, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
        guard case .compiled(let doc) = try TeXCompiler(registry: registry).compile(request) else {
            throw ContractError.invalid("Classless control source rejected: " + source)
        }
        return doc
    }
    static func export(_ doc: ValidatedNotationDocument, _ exporter: CoreExporter) throws -> CoreExportBundle {
        guard case .exported(let bundle) = try exporter.export(doc, target: .candidate2025) else {
            throw ContractError.invalid("Classless control Core rejected")
        }
        return bundle
    }
    static func mu(_ xml: XMLDocument) throws -> [Int] {
        try xml.nodes(forXPath: "//*[local-name()='mspace'][@data-tex-mu]").map {
            Int(($0 as! XMLElement).sm02Attribute(forName: "data-tex-mu")!.stringValue!)!
        }
    }
    static func nextMu(_ element: XMLElement, offset: Int) -> Int? {
        guard let parent = element.parent, let children = parent.children,
              let position = children.firstIndex(where: { $0 === element }),
              children.indices.contains(position + offset), let next = children[position + offset] as? XMLElement else { return nil }
        return next.sm02Attribute(forName: "data-tex-mu")?.stringValue.flatMap(Int.init)
    }
}






