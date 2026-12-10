import Darwin
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Requires E's exact FeatureMetrics gate and B's common-source release joined.
/// Actual public compilation/preparation/layout; no Core/draw/optical/timing claim.
final class W23CompatibilityContextTests: XCTestCase {
    private func owner(_ registry: RegistrySnapshot, context: KaTeXPreparationContext) throws -> KaTeXFontProvider {
        try .init(context:context,operatorSelection:registry.operatorDelimiterSelection(),
            tableSelection:registry.tableSelection(),authoringSelection:registry.authoringSelection(),
            featureSelection:registry.featureSelection())
    }

    private func compile(_ text: String, registry: RegistrySnapshot, mode: MathMode, key: String) throws -> ValidatedNotationDocument {
        let request = try CompileRequest(sources:.init(primary:.init(
            key:.init(documentID:key,revision:1),text:text,profile:registry.manifest.sourceProfile)),
            registry:registry.identity,mode:mode)
        guard case .compiled(let document) = try TeXCompiler(registry:registry).compile(request) else {
            throw ContractError.invalid("Required actual W23/control B source did not compile")
        }
        XCTAssertEqual(document.draft.sources,request.sources)
        XCTAssertEqual(document.draft.registry,registry.identity)
        return document
    }

    private func layout(_ doc: ValidatedNotationDocument, owner: KaTeXFontProvider, size: Double) throws -> LayoutResult {
        let original = try InspectionEncoding.encode(doc), thread = pthread_self()
        let request = try LayoutRequest(notation:doc,profile:owner.context.layoutProfile,
            nominalSize:DrawingPoints(size),resources:owner.closure)
        guard case .prepared = try owner.prepare(.init(profile:request.profile,resources:request.resources)),
              case .laidOut(let result) = try KaTeXLayout(metrics:owner.metrics).layout(request) else {
            throw ContractError.invalid("Required joined W23/control C preparation/layout unavailable")
        }
        XCTAssertNotEqual(pthread_equal(thread,pthread_self()),0)
        XCTAssertEqual(result.request,request)
        XCTAssertEqual(try InspectionEncoding.encode(doc),original)
        XCTAssertEqual(Set(result.displayList.knownNodes),Set(doc.draft.nodes.map(\.id)))
        XCTAssertEqual(result.displayList.resources,owner.closure)
        return result
    }

    /// Comparable geometry only. Original results above keep every actual owner.
    private func geometry(_ operations: [DisplayOperation]) -> [DisplayOperation] {
        operations.map { operation in
            switch operation {
            case .glyphs(let run): .glyphs(.init(font:run.font,pointSize:run.pointSize,glyphs:run.glyphs,node:nil))
            case .fillRule(let rect,_): .fillRule(rect,node:nil)
            case .fillPath(let path,_): .fillPath(path,node:nil)
            default: operation
            }
        }
    }

    func testExplicitContextKeepsLegacyProfilesAndSelectsOnlyTheNewSourcePolicy() throws {
        XCTAssertEqual(KaTeXPreparationContext.w23CommonSource.layoutProfile,.rhoeTeXW23)
        XCTAssertEqual(KaTeXPreparationContext.w23CommonSource.sourceProfile,.katex0191)
        XCTAssertTrue(KaTeXPreparationContext.w23CommonSource.usesEmptyFractionPolicy)
        XCTAssertEqual(KaTeXPreparationContext.featuresEmptyFractions.layoutProfile,.rhoeTeXFeaturesV7)
        XCTAssertEqual(KaTeXPreparationContext.featuresConvergenceDotless.layoutProfile,.rhoeTeXFeaturesV6)
        XCTAssertEqual(KaTeXPreparationContext.featuresEmptyFractions.sourceProfile,.katex019)
        XCTAssertTrue(KaTeXPreparationContext.featuresEmptyFractions.usesEmptyFractionPolicy)
        XCTAssertFalse(KaTeXPreparationContext.featuresConvergenceDotless.usesEmptyFractionPolicy)
        XCTAssertEqual(KaTeXPreparationContext.legacy.layoutProfile,.katex019)
    }



}
