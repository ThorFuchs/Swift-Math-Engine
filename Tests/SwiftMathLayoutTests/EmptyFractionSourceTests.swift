import Darwin
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
@testable import SwiftMathLayout

/// Actual B source + real same-thread C provider/preparation/layout. No Core
/// call, Quartz/PDF, reference, optical or timing result is claimed by these tests.
final class EmptyFractionSourceTests: XCTestCase {
    private let styles: [(String, Double, Double, Double, Double, Double)] = [
        ("\\displaystyle ", 1, 0.677, 0.686, 0.24, 0.48),
        ("\\textstyle ", 1, 0.394, 0.345, 0.168, 0.408),
        ("\\scriptstyle ", 0.7, 0.384, 0.344, 0.12, 0.288),
        ("\\scriptscriptstyle ", 0.5, 0.387, 0.532, 0.12, 0.24)
    ]

    private func withOwner<T: Sendable>(registry: RegistrySnapshot, context: KaTeXPreparationContext,
                                       _ body: (KaTeXFontProvider) throws -> T) throws -> T {
        let thread = pthread_self()
        let owner = try KaTeXFontProvider(context: context, selection: registry.fontStyleSelection(),
            operatorSelection: registry.operatorDelimiterSelection(), tableSelection: registry.tableSelection(),
            authoringSelection: registry.authoringSelection(), featureSelection: registry.featureSelection())
        do {
            let value = try body(owner)
            XCTAssertNotEqual(pthread_equal(thread, pthread_self()), 0)
            try owner.close()
            return value
        } catch {
            try owner.close()
            throw error
        }
    }
    private func compile(_ text: String, registry: RegistrySnapshot, mode: MathMode,
                         key: String) throws -> ValidatedNotationDocument {
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: key, revision: 1),
            text: text, profile: .katex019)), registry: registry.identity, mode: mode)
        guard case .compiled(let document) = try TeXCompiler(registry: registry).compile(request) else {
            throw ContractError.invalid("C19 required actual source did not compile")
        }
        XCTAssertEqual(document.draft.sources, request.sources)
        XCTAssertEqual(document.draft.registry, request.registry)
        return document
    }
    private func lay(_ document: ValidatedNotationDocument, owner: KaTeXFontProvider,
                     size: Double) throws -> LayoutResult {
        let request = try LayoutRequest(notation: document, profile: owner.context.layoutProfile,
            nominalSize: DrawingPoints(size), resources: owner.closure)
        guard case .prepared(let receipt) = try owner.prepare(.init(profile: request.profile, resources: request.resources)) else {
            throw ContractError.invalid("C19 actual resource preparation unavailable")
        }
        XCTAssertEqual(receipt.providerRevision, owner.producerRevision)
        guard case .laidOut(let result) = try KaTeXLayout(metrics: owner.metrics).layout(request) else {
            throw ContractError.invalid("C19 required actual layout unavailable")
        }
        XCTAssertEqual(result.request, request)
        XCTAssertEqual(result.displayList.resources, owner.closure)
        XCTAssertEqual(Set(result.displayList.knownNodes), Set(document.draft.nodes.map(\.id)))
        return result
    }
    private func rules(_ result: LayoutResult) -> [(MathRect, NodeID?)] {
        result.displayList.operations.compactMap { if case .fillRule(let rect, let node) = $0 { return (rect, node) }; return nil }
    }
    private func outerFraction(_ doc: ValidatedNotationDocument) throws -> NotationNode {
        let nodes = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
        var id = doc.draft.root
        for _ in 0..<128 {
            let n = try XCTUnwrap(nodes[id])
            switch n.kind {
            case .fraction: return n
            case .group(let child): id = child
            case .row(let ids) where ids.count == 1: id = ids[0]
            default: throw ContractError.invalid("No wrapper-owned outer fraction")
            }
        }
        throw ContractError.invalid("C19 wrapper bound")
    }
    private func copy(_ result: LayoutResult, profile: LayoutProfile? = nil,
                      producer: DisplayProducer? = nil, metrics: FormulaMetrics? = nil,
                      operations: [DisplayOperation]? = nil) throws -> LayoutResult {
        let request = try LayoutRequest(notation: result.request.notation, profile: profile ?? result.request.profile,
            nominalSize: result.request.nominalSize, resources: result.request.resources, overflow: result.request.overflow)
        let old = result.displayList
        let list = try DisplayList(profile: request.profile, resources: old.resources, metrics: metrics ?? old.metrics,
            producer: producer ?? old.producer, operations: operations ?? old.operations,
            budgets: old.budgets, knownNodes: Set(old.knownNodes))
        return try LayoutResult(request: request, displayList: list)
    }








}

private extension Array {
    var only: Element? { count == 1 ? first : nil }
}
