import Foundation
import CoreText
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Actual E selected schema4 data and real B source; no manual-notation substitute.
final class FontStyleLayoutTests: XCTestCase {
    struct Corpus: Decodable {let rows:[Input]}
    struct Input: Decodable {let id,source,kind:String}
    private func compile(_ source: String, id: String, registry: RegistrySnapshot, mode: MathMode, compiler existing: TeXCompiler? = nil) throws -> ValidatedNotationDocument {
        let request = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:id,revision:1),text:source,profile:.katex019)),
            registry:registry.identity,mode:mode)
        let compiler=existing ?? TeXCompiler(registry:registry)
        guard case .compiled(let result) = try compiler.compile(request) else {
            throw ContractError.invalid("C08 actual B source rejected: " + id)
        }
        XCTAssertEqual(result.schemaVersion,FontStyleContract.schemaVersion)
        XCTAssertEqual(result.draft.sources,request.sources);XCTAssertEqual(result.draft.registry,registry.identity)
        XCTAssertEqual(result.draft.mode,mode);XCTAssertEqual(result.budgets,request.budgets)
        XCTAssertEqual(result.draft.producer,.compatibilityCompiler(revision:compiler.producerRevision))
        let nodes = Dictionary(uniqueKeysWithValues:result.draft.nodes.map { ($0.id,$0) })
        XCTAssertNotNil(nodes[result.draft.root])
        for node in nodes.values {
            try result.draft.sources.validate(node.origin)
            XCTAssertTrue(node.kind.children.allSatisfy { nodes[$0] != nil })
        }
        return result
    }
    private func layout(_ document: ValidatedNotationDocument, owner: KaTeXFontProvider, size:Double) throws -> LayoutResult {
        let request = try LayoutRequest(notation:document,profile:owner.context.layoutProfile,
            nominalSize:DrawingPoints(size),resources:owner.closure)
        guard case .laidOut(let result) = try KaTeXLayout(metrics:owner.metrics).layout(request) else {
            throw ContractError.invalid("C08 actual C layout unavailable")
        }
        XCTAssertEqual(result.request,request)
        XCTAssertEqual(result.displayList.producer,.layoutEngine(revision:KaTeXLayout.fontStylesRevision))
        XCTAssertEqual(result.displayList.resources,owner.closure)
        XCTAssertEqual(Set(result.displayList.knownNodes),Set(document.draft.nodes.map(\.id)))
        return result
    }
}
