import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Source-driven regression controls; equality here establishes policy isolation,
/// not independent visual quality or admitted native execution.
final class ScopedBuiltinNameConvergenceTests: XCTestCase {
    private func document(_ source:String,mode:MathMode,registry:RegistrySnapshot) throws -> ValidatedNotationDocument {
        let request=try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"C10.regression",revision:1),text:source,profile:.katex019)),registry:registry.identity,mode:mode)
        guard case .compiled(let document)=try TeXCompiler(registry:registry).compile(request) else { throw ContractError.invalid("C10 source rejected") }
        for node in document.draft.nodes { try document.draft.sources.validate(node.origin) }
        return document
    }
    private func result(_ document:ValidatedNotationDocument,size:Double,owner:KaTeXFontProvider) throws -> LayoutResult {
        let request=try LayoutRequest(notation:document,profile:owner.context.layoutProfile,nominalSize:DrawingPoints(size),resources:owner.closure)
        guard case .laidOut(let result)=try KaTeXLayout(metrics:owner.metrics).layout(request) else { throw ContractError.invalid("C10 layout unavailable") }
        XCTAssertEqual(result.request,request)
        XCTAssertEqual(Set(result.displayList.knownNodes),Set(document.draft.nodes.map(\.id)))
        return result
    }
}
