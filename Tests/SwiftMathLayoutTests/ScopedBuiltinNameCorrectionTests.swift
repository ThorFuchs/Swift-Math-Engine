import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
@testable import SwiftMathLayout

final class ScopedBuiltinNameCorrectionTests: XCTestCase {
    private func document(_ source: String, registry: RegistrySnapshot, mode: MathMode) throws -> ValidatedNotationDocument {
        let request = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"C09.scoped-name-followup",revision:1),text:source,profile:.katex019)),
            registry:registry.identity,mode:mode)
        guard case .compiled(let document) = try TeXCompiler(registry:registry).compile(request) else {
            throw ContractError.invalid("Scoped builtin source rejected: "+source)
        }
        XCTAssertEqual(document.draft.sources,request.sources)
        for node in document.draft.nodes { try document.draft.sources.validate(node.origin) }
        return document
    }
    /// Read actual rooted typed scopes; no command scanning or assumed node IDs.
    private func scopes(_ document: ValidatedNotationDocument) -> [NodeID:BuiltinNameScope] {
        let nodes=Dictionary(uniqueKeysWithValues:document.draft.nodes.map { ($0.id,$0) })
        var result:[NodeID:BuiltinNameScope]=[:],stack:[(NodeID,MathAlphabet?)]=[(document.draft.root,nil)]
        while let (id,inherited)=stack.popLast(),let node=nodes[id] {
            let active=node.fontScope ?? inherited
            result[id] = .init(alphabet:active)
            for child in node.kind.children { stack.append((child,active)) }
        }
        return result
    }





}
