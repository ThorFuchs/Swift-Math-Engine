import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Actual source/native layout; authentication of current consumer token/card and
/// fresh source replay remains E's separate helper. No hand notation positives.
final class W23CommonEmptyFractionValidationTests: XCTestCase {
    private func owner(_ registry: RegistrySnapshot, context: KaTeXPreparationContext) throws -> KaTeXFontProvider {
        try .init(context:context,selection:registry.fontStyleSelection(),operatorSelection:registry.operatorDelimiterSelection(),
            tableSelection:registry.tableSelection(),authoringSelection:registry.authoringSelection(),featureSelection:registry.featureSelection())
    }
    private func lay(_ text: String, registry: RegistrySnapshot, mode: MathMode, owner: KaTeXFontProvider, key: String) throws -> LayoutResult {
        let input = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:key,revision:1),text:text,
            profile:registry.manifest.sourceProfile)),registry:registry.identity,mode:mode)
        guard case .compiled(let document) = try TeXCompiler(registry:registry).compile(input) else {
            throw ContractError.invalid("Required common/F02 empty-control source did not compile")
        }
        let request = try LayoutRequest(notation:document,profile:owner.context.layoutProfile,nominalSize:DrawingPoints(20),resources:owner.closure)
        guard case .prepared = try owner.prepare(.init(profile:request.profile,resources:request.resources)),
              case .laidOut(let result) = try KaTeXLayout(metrics:owner.metrics).layout(request) else {
            throw ContractError.invalid("Required actual common/F02 empty-control native layout unavailable")
        }
        XCTAssertEqual(result.request,request)
        XCTAssertEqual(Set(result.displayList.knownNodes),Set(document.draft.nodes.map(\.id)))
        return result
    }
    private func copy(_ value: LayoutResult, metrics: FormulaMetrics? = nil, operations: [DisplayOperation]? = nil,
                      producer: DisplayProducer? = nil) throws -> LayoutResult {
        let list = value.displayList
        return try .init(request:value.request,displayList:.init(profile:list.profile,resources:list.resources,
            metrics:metrics ?? list.metrics,producer:producer ?? list.producer,operations:operations ?? list.operations,
            budgets:list.budgets,knownNodes:Set(list.knownNodes)))
    }




}
