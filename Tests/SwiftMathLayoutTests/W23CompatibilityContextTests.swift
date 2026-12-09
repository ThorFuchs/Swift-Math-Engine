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

    func testCurrentAndFrozenOwnersKeepIdenticalPhysicalInventoryWithDistinctProducers() throws {
        let selected = try RegistrySnapshot.w23CommonSource(), frozen = try RegistrySnapshot.featuresConvergenceDotless()
        let thread = pthread_self()
        let current = try owner(selected,context:.w23CommonSource), old = try owner(frozen,context:.featuresEmptyFractions)
        defer { try? current.close(); try? old.close() }
        XCTAssertEqual(current.closure,old.closure)
        guard case .katexCompatibility(let commit,let inventory) = current.closure.resolution else {
            return XCTFail("Physical origin was relabelled")
        }
        XCTAssertEqual(commit,EngineContract.katexCommit)
        XCTAssertEqual(inventory.hex,"58781d8b4422cc7a63f0abab0f833c67f586aadbd8d9b9d8a15ea98150c416bc")
        XCTAssertEqual(current.metrics.faces,old.metrics.faces)
        for face in current.metrics.faces {
            XCTAssertEqual(current.metrics.preparationScalars(face:face),old.metrics.preparationScalars(face:face))
        }
        XCTAssertEqual(current.metrics.producerRevision,KaTeXMetrics.w23Revision)
        XCTAssertEqual(current.producerRevision,KaTeXFontProvider.w23Revision)
        XCTAssertNotEqual(current.metrics.producerRevision,old.metrics.producerRevision)
        XCTAssertNotEqual(pthread_equal(thread,pthread_self()),0)
    }

    func testActualCommonBSourceConservesF02GeometryAndItsOwnOriginalDocuments() throws {
        let selected = try RegistrySnapshot.w23CommonSource(), frozen = try RegistrySnapshot.featuresConvergenceDotless()
        let current = try owner(selected,context:.w23CommonSource), old = try owner(frozen,context:.featuresEmptyFractions)
        defer { try? current.close(); try? old.close() }
        let texts = [#"\frac{x}{y}"#,#"\frac{}{}"#,#"\left(\frac{x}{y}\right)"#,#"\textstyle x_i^2"#]
        var sequence = 0
        for mode in [MathMode.inline,.display] {
            for text in texts {
                sequence += 1
                let doc = try compile(text,registry:selected,mode:mode,key:"C22.W23.current.\(sequence)")
                let control = try compile(text,registry:frozen,mode:mode,key:"C22.W23.frozen.\(sequence)")
                XCTAssertEqual(doc.draft.producer,.compatibilityCompiler(revision:W23Contract.compilerProducer))
                XCTAssertEqual(doc.draft.sources.primary.profile,W23Contract.sourceProfile)
                for size in [20.0,40] {
                    let result = try layout(doc,owner:current,size:size), baseline = try layout(control,owner:old,size:size)
                    XCTAssertEqual(try InspectionEncoding.encode(result.displayList.metrics),try InspectionEncoding.encode(baseline.displayList.metrics))
                    XCTAssertEqual(geometry(result.displayList.operations),geometry(baseline.displayList.operations))
                    XCTAssertEqual(result.displayList.profile,.rhoeTeXW23)
                    XCTAssertEqual(result.displayList.producer,.layoutEngine(revision:KaTeXLayout.w23Revision))
                    XCTAssertEqual(baseline.displayList.profile,.rhoeTeXFeaturesV7)
                }
            }
        }
    }

    func testActualOldSourceCannotBeStampedAsTheCurrentLayoutAndKeepsDiagnosticSourceIdentity() throws {
        let selected = try RegistrySnapshot.w23CommonSource(), old = try RegistrySnapshot.featuresConvergenceDotless()
        let current = try owner(selected,context:.w23CommonSource); defer { try? current.close() }
        let document = try compile("x",registry:old,mode:.inline,key:"C22.W23.foreign-original")
        let request = try LayoutRequest(notation:document,profile:.rhoeTeXW23,nominalSize:DrawingPoints(20),resources:current.closure)
        guard case .unsupported(let diagnostics) = try KaTeXLayout(metrics:current.metrics).layout(request) else {
            return XCTFail("Old original source crossed the new exact source/profile/producer boundary")
        }
        XCTAssertEqual(diagnostics.count,1)
        XCTAssertEqual(diagnostics.first?.code,.resourceMismatch)
        XCTAssertEqual(diagnostics.first?.sourceProfile,.katex019)
        XCTAssertEqual(diagnostics.first?.message,"W23 layout requires its exact common source/profile/producer")
    }
}
