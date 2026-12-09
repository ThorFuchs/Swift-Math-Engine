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

    func testActualCommonEligibilityMatchesFrozenF02GeometryAndKeepsEntriesSeparate() throws {
        let commonRegistry = try RegistrySnapshot.w23CommonSource(), frozenRegistry = try RegistrySnapshot.featuresConvergenceDotless()
        let common = try owner(commonRegistry,context:.w23CommonSource), frozen = try owner(frozenRegistry,context:.featuresEmptyFractions)
        defer { try? common.close(); try? frozen.close() }
        for mode in [MathMode.inline,.display] { for (s,style) in ["\\displaystyle ","\\textstyle ","\\scriptstyle ","\\scriptscriptstyle "].enumerated() {
            for (i,text) in ["\\frac{}{}","{\\frac{}{}}","\\frac{}{}\\frac{}{}"].enumerated() {
                let a = try lay(style+text,registry:commonRegistry,mode:mode,owner:common,key:"C22.blank.common.\(mode).\(s).\(i)")
                let b = try lay(style+text,registry:frozenRegistry,mode:mode,owner:frozen,key:"C22.blank.frozen.\(mode).\(s).\(i)")
                XCTAssertEqual(a.displayList.metrics,b.displayList.metrics)
                XCTAssertTrue(try KaTeXEmptyFractionValidation.permitsCommonSource(a,expectedResources:common.closure))
                XCTAssertTrue(try KaTeXEmptyFractionValidation.permits(b,expectedResources:frozen.closure))
                XCTAssertThrowsError(try KaTeXEmptyFractionValidation.permits(a,expectedResources:common.closure))
                XCTAssertThrowsError(try KaTeXEmptyFractionValidation.permitsCommonSource(b,expectedResources:frozen.closure))
            }
        } }
    }

    func testActualCommonPositiveWidthNullNestedAndScriptControlsCannotBeDroppedToEmpty() throws {
        let registry = try RegistrySnapshot.w23CommonSource(), p = try owner(registry,context:.w23CommonSource)
        defer { try? p.close() }
        let texts = ["\\frac{x}{}","\\frac{}{x}","\\frac{\\frac{}{}}{\\frac{}{}}", "\\frac{}{}_i^2",
            "\\frac{\\left.\\right.}{}","\\frac{}{\\left.\\right.}","\\frac{\\left.\\right.}{\\left.\\right.}","{}"]
        for mode in [MathMode.inline,.display] { for (i,text) in texts.enumerated() {
            let result = try lay(text,registry:registry,mode:mode,owner:p,key:"C22.blank.reject.\(mode).\(i)")
            XCTAssertFalse(try KaTeXEmptyFractionValidation.permitsCommonSource(result,expectedResources:p.closure))
            let dropped = try copy(result,operations:[]) // adversarial result-only mutation, never positive source evidence
            XCTAssertFalse(try KaTeXEmptyFractionValidation.permitsCommonSource(dropped,expectedResources:p.closure))
        } }
    }

    func testCommonGuardRefusesChangedProducerMetricsAndUnobservedResourceAuthority() throws {
        let registry = try RegistrySnapshot.w23CommonSource(), p = try owner(registry,context:.w23CommonSource)
        defer { try? p.close() }
        let result = try lay("\\frac{}{}",registry:registry,mode:.display,owner:p,key:"C22.blank.mutation")
        let m = result.displayList.metrics
        let changed = try FormulaMetrics(advance:DrawingPoints(m.advance.value+1),ascent:m.ascent,descent:m.descent,
            mathAxis:m.mathAxis,inkBounds:m.inkBounds)
        XCTAssertThrowsError(try KaTeXEmptyFractionValidation.permitsCommonSource(copy(result,metrics:changed),expectedResources:p.closure))
        XCTAssertThrowsError(try KaTeXEmptyFractionValidation.permitsCommonSource(copy(result,producer:.manualContractFixture(id:"C22.corrupt")),expectedResources:p.closure))
        let declared = try FontClosure(resolution:p.closure.resolution,fonts:p.closure.fonts,stage:.declared)
        XCTAssertThrowsError(try KaTeXEmptyFractionValidation.permitsCommonSource(result,expectedResources:declared))
    }

    func testActualDeepCommonEmptyGroupsHaveFlatProofAndExactOriginalOwnership() throws {
        let registry = try RegistrySnapshot.w23CommonSource(), p = try owner(registry,context:.w23CommonSource)
        defer { try? p.close() }
        for mode in [MathMode.inline,.display] { for depth in [16,32,48] {
            let text = String(repeating:"{",count:depth)+"\\frac{}{}"+String(repeating:"}",count:depth)
            let result = try lay(text,registry:registry,mode:mode,owner:p,key:"C22.blank.deep.\(mode).\(depth)")
            let before = try InspectionEncoding.encode(result)
            XCTAssertTrue(try KaTeXEmptyFractionValidation.permitsCommonSource(result,expectedResources:p.closure))
            XCTAssertEqual(try InspectionEncoding.encode(result),before)
        } }
    }
}
