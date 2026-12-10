import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
@testable import SwiftMathLayout

/// Real B source and exact E display selection, not a private table/provider.
/// Framework execution and native/PDF qualification are recorded separately.
final class CompatibilityDisplayEnvironmentTests: XCTestCase {
    private func owner(_ registry: RegistrySnapshot) throws -> KaTeXFontProvider {
        try .init(context: .featuresDisplayDotlessV2,
            operatorSelection: registry.operatorDelimiterSelection(), tableSelection: registry.tableSelection(),
            authoringSelection: registry.authoringSelection(), featureSelection: registry.featureSelection())
    }
    private func compiled(_ source: String, registry: RegistrySnapshot, mode: MathMode = .display) throws -> ValidatedNotationDocument {
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "D17.display-source", revision: 1),
            text: source, profile: .katex019)), registry: registry.identity, mode: mode)
        guard case .compiled(let doc) = try TeXCompiler(registry: registry).compile(request) else {
            throw ContractError.invalid("Actual display-source compilation unavailable: " + source)
        }
        XCTAssertEqual(doc.draft.registry, registry.identity)
        for node in doc.draft.nodes { try doc.draft.sources.validate(node.origin) }
        return doc
    }
    private func tables(_ document: ValidatedNotationDocument) -> [(NotationNode, [[NodeID]], TableIntent)] {
        document.draft.nodes.compactMap { node in
            if case .table(let rows, let intent) = node.kind { return (node, rows, intent) }
            return nil
        }
    }
    private func laid(_ source: String, registry: RegistrySnapshot, provider: KaTeXFontProvider,
                      size: Double = 20) throws -> LayoutResult {
        let document = try compiled(source, registry: registry)
        let request = try LayoutRequest(notation: document, profile: .rhoeTeXFeaturesV5,
                                       nominalSize: DrawingPoints(size), resources: provider.closure)
        guard case .laidOut(let result) = try KaTeXLayout(metrics: provider.metrics).layout(request) else {
            throw ContractError.invalid("Real display table layout unavailable: " + source)
        }
        XCTAssertEqual(result.request.notation, document)
        XCTAssertEqual(result.displayList.resources, provider.closure)
        return result
    }
    private func extent(_ result: LayoutResult) -> Double {
        result.displayList.metrics.ascent.value + result.displayList.metrics.descent.value
    }







}
