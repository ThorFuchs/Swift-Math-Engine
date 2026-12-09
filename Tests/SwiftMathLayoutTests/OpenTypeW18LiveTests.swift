import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources
import SwiftMathLayout

/// Real B compilation/projection and creating-thread C preparation/layout.
/// These package cases do not invoke Core, D drawing, PDF decoding or comparison.
final class OpenTypeW18LiveTests: XCTestCase {
    private struct Recorded: Encodable {
        let kind = "Actual package B source/projection/C preparation/layout; Core/drawing/comparison notRun"
        let testedSource: String
        let source: String
        let token: RequestToken
        let projection: OpenTypeSemanticProjection
        let preparation: ResourcePreparationOutcome
        let layout: LayoutResult
        let creatingPhysicalThread: UInt64
        let ownerID: UUID
        let metricsRevision, layoutPolicy, providerRevision: String
    }

    private func compile(_ source: String, mode: MathMode, key: String) throws -> ValidatedNotationDocument {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        let request = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:key,revision:1),text:source,profile:.katex019)),
            registry:registry.identity,mode:mode)
        guard case .compiled(let doc) = try TeXCompiler(registry:registry).compile(request) else {
            throw ContractError.invalid("C17 required actual source did not compile")
        }
        return doc
    }
    private func owner(_ profile: LayoutProfile, count: Int = 256) throws -> OpenTypeFontProvider {
        try .init(data:OpenTypeMathResources.stixData(),identity:.stixO1(),profile:profile,maximumRequests:count)
    }
    private func lay(_ source: String, mode: MathMode = .inline, size: Double = 20,
                     owner p: OpenTypeFontProvider, key: String) throws -> LayoutResult {
        let doc = try compile(source,mode:mode,key:key)
        let projection = try OpenTypeSemanticProjector().project(doc,profile:p.profile)
        let input = try LayoutRequest(notation:doc,profile:p.profile,nominalSize:DrawingPoints(size),resources:p.closure)
        let engine = try OpenTypeLayout(metrics:p.metrics,projection:projection,requestGate:p.requestGate)
        let token = RequestToken(id:key,generation:1)
        let output: (LayoutResult,ResourcePreparationOutcome) = try p.perform(token:token,request:input) { current in
            let prepared = try current.prepare(.init(profile:input.profile,resources:input.resources))
            guard case .prepared = prepared, case .laidOut(let result) = try engine.layout(input) else {
                throw ContractError.invalid("Required C17 actual profile/source layout unavailable")
            }
            return (result,prepared)
        }
        XCTAssertEqual(output.0.request,input)
        XCTAssertEqual(output.0.displayList.profile,p.profile)
        XCTAssertEqual(output.0.displayList.resources,p.closure)
        XCTAssertEqual(Set(output.0.displayList.knownNodes),Set(doc.draft.nodes.map(\.id)))
        if let folder = ProcessInfo.processInfo.environment["RHOE_C17_EVIDENCE_DIR"] {
            let directory = URL(fileURLWithPath:folder,isDirectory:true)
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            let file = directory.appendingPathComponent(key + ".json")
            guard !FileManager.default.fileExists(atPath:file.path) else { throw ContractError.invalid("Preserve existing C17 case evidence; use an invocation-specific directory") }
            let record = Recorded(testedSource:ProcessInfo.processInfo.environment["RHOE_C17_TESTED_SOURCE"] ?? "notSupplied",
                source:source,token:token,projection:projection,preparation:output.1,layout:output.0,
                creatingPhysicalThread:p.creatingPhysicalThread,ownerID:p.metrics.ownerIdentity,
                metricsRevision:p.metrics.metricsRevision,layoutPolicy:p.metrics.layoutPolicy,providerRevision:p.providerRevision)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys,.prettyPrinted]
            try encoder.encode(record).write(to:file,options:.atomic)
        }
        return output.0
    }
    private func runs(_ result: LayoutResult) -> [GlyphRun] {
        result.displayList.operations.compactMap { if case .glyphs(let run) = $0 { return run }; return nil }
    }

    func testActualAllRootStylesModesAndSizesKeepLegacyAxisAndCorrectNamedProfiles() throws {
        let declarations: [(String,Double)] = [("\\displaystyle",1),("\\textstyle",1),("\\scriptstyle",0.7),("\\scriptscriptstyle",0.55)]
        var sequence = 0
        for profile in [LayoutProfile.openTypeO1,.openTypeO1V2,.openTypeO2] {
            let p = try owner(profile); defer { try? p.close() }
            XCTAssertEqual(p.metrics.metricsRevision,try OpenTypeMathContract.metricsRevision(for:profile))
            XCTAssertEqual(p.metrics.layoutPolicy,try OpenTypeMathContract.layoutPolicy(for:profile))
            for mode in [MathMode.inline,.display] {
                for size in [20.0,40] {
                    for (declaration,multiplier) in declarations {
                        sequence += 1
                        let r = try lay(declaration + " x",mode:mode,size:size,owner:p,key:"C17.root.\(sequence)")
                        let expected = size * 0.258 * (profile == .openTypeO1 ? 1 : multiplier)
                        XCTAssertEqual(r.displayList.metrics.mathAxis.value,expected,accuracy:1e-12)
                        XCTAssertEqual(try XCTUnwrap(runs(r).first).pointSize.value,size*multiplier,accuracy:1e-12)
                        XCTAssertGreaterThan(r.displayList.metrics.advance.value,0)
                        XCTAssertGreaterThan(r.displayList.metrics.inkBounds.height.value,0)
                        XCTAssertEqual(r.displayList.producer,.layoutEngine(revision:try OpenTypeLayout.revision(for:profile)))
                    }
                }
            }
        }
    }
    func testActualRootGroupOverridesAndNestedScopeRestorationDoNotReadFirstGlyphSize() throws {
        let p = try owner(.openTypeO1V2); defer { try? p.close() }
        let cases: [(String,Double)] = [("{\\scriptstyle x}",3.612),
            ("x{\\scriptstyle y}z",5.16),("{\\scriptstyle x{\\textstyle y}}",3.612),
            ("{\\textstyle {\\scriptscriptstyle x}}",2.838),("x^{\\scriptstyle y}",5.16)]
        for (i,item) in cases.enumerated() {
            let r = try lay(item.0,owner:p,key:"C17.restore.\(i)")
            XCTAssertEqual(r.displayList.metrics.mathAxis.value,item.1,accuracy:1e-12)
        }
    }
    func testActualSourceMixedCompositeBaseScalarAProducesNonzeroPeerKern() throws {
        let p = try owner(.openTypeO1V2); defer { try? p.close() }
        let base = try lay("{x+y}",owner:p,key:"C17.mixed.base")
        let result = try lay("{x+y}^A",owner:p,key:"C17.mixed.script")
        let a = try p.metrics.data.glyph(for:0x1d434)
        let run = try XCTUnwrap(runs(result).first { $0.glyphs.first?.glyph == a })
        XCTAssertEqual(run.pointSize.value,14)
        XCTAssertEqual(try XCTUnwrap(run.glyphs.first).position.x.value-base.displayList.metrics.advance.value,1.204,accuracy:1e-12)
    }
    func testActualO2NestedForcedEmptyAsymmetricAndScriptFractionsPreserveAllOwnership() throws {
        let p = try owner(.openTypeO2); defer { try? p.close() }
        let sources = ["\\frac{x}{y}","\\dfrac{x}{y}","\\tfrac{x}{y}","\\frac{\\frac{x}{y}}{A}",
            "\\frac{}{y}","\\frac{x}{}","\\frac{}{}","\\frac{x_i^2}{y^{A}}",
            "\\frac{x}{\\frac{}{}}","\\frac{\\frac{}{}}{}","\\scriptstyle \\dfrac{x}{y}",
            "\\displaystyle \\tfrac{x}{y}","\\frac{x+y}{i}","{\\frac{x}{y}}_A^2","\\frac{x}{y_i^A}"]
        var serial = 0
        for mode in [MathMode.inline,.display] {
            for size in [20.0,40] {
                for source in sources {
                    serial += 1
                    let r = try lay(source,mode:mode,size:size,owner:p,key:"C17.frac.\(serial)")
                    let fractionIDs = Set(r.request.notation.draft.nodes.compactMap { node -> NodeID? in
                        if case .fraction = node.kind { return node.id }; return nil
                    })
                    XCTAssertFalse(fractionIDs.isEmpty)
                    for operation in r.displayList.operations {
                        if case .fillRule(let rectangle,let node) = operation {
                            XCTAssertTrue(node.map(fractionIDs.contains) == true)
                            XCTAssertGreaterThan(rectangle.width.value,0); XCTAssertGreaterThan(rectangle.height.value,0)
                        }
                    }
                    XCTAssertGreaterThan(r.displayList.metrics.ascent.value,0)
                    XCTAssertGreaterThan(r.displayList.metrics.descent.value,0)
                    if source == "\\frac{}{}" {
                        XCTAssertEqual(r.displayList.metrics.advance.value,0)
                        XCTAssertEqual(r.displayList.metrics.inkBounds.width.value,0)
                        XCTAssertEqual(r.displayList.metrics.inkBounds.height.value,0)
                        XCTAssertTrue(r.displayList.operations.isEmpty)
                    }
                }
            }
        }
    }
    func testForcedDisplayFractionBarAndExposedScriptRootAxisRemainSeparate() throws {
        let p = try owner(.openTypeO2); defer { try? p.close() }
        let r = try lay("\\scriptstyle \\dfrac{x}{y}",owner:p,key:"C17.forced.axis")
        XCTAssertEqual(r.displayList.metrics.mathAxis.value,3.612,accuracy:1e-12)
        XCTAssertEqual(Set(runs(r).map(\.pointSize.value)),[20.0])
        let rule = try XCTUnwrap(r.displayList.operations.compactMap { op -> MathRect? in
            if case .fillRule(let rect,_) = op { return rect }; return nil
        }.first)
        XCTAssertEqual(rule.height.value,1.36,accuracy:1e-12)
        XCTAssertEqual(rule.origin.y.value+rule.height.value/2,5.16,accuracy:1e-12)
    }
    func testProfilesCannotCrossOwnerRequestOrProjectionAndOldO1StillRejectsFractions() throws {
        let p = try owner(.openTypeO1V2); defer { try? p.close() }
        let doc = try compile("x",mode:.inline,key:"C17.cross.source")
        let o2 = try OpenTypeSemanticProjector().project(doc,profile:.openTypeO2)
        XCTAssertThrowsError(try OpenTypeLayout(metrics:p.metrics,projection:o2,requestGate:p.requestGate))
        let mismatch = try LayoutRequest(notation:doc,profile:.openTypeO2,nominalSize:DrawingPoints(20),resources:p.closure)
        var callbacks = 0
        XCTAssertThrowsError(try p.perform(token:.init(id:"C17.cross",generation:1),request:mismatch) { _ in callbacks += 1; return true })
        XCTAssertEqual(callbacks,0)
        XCTAssertThrowsError(try p.perform(token:.init(id:"C17.after.cross",generation:2),request:mismatch) { _ in true })
        let fraction = try compile("\\frac{x}{y}",mode:.inline,key:"C17.old.frac")
        XCTAssertThrowsError(try OpenTypeSemanticProjector().project(fraction))
        XCTAssertThrowsError(try OpenTypeSemanticProjector().project(fraction,profile:.openTypeO1V2))
        _ = try OpenTypeSemanticProjector().project(fraction,profile:.openTypeO2)
    }
}
