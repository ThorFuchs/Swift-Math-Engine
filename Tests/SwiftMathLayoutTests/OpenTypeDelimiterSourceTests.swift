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

/// Actual B source/projector + same physical C owner. No Core export, Quartz/PDF,
/// optical comparison or timing claim is made by these package functions.
final class OpenTypeDelimiterSourceTests: XCTestCase {
    private func owner(count: Int = 128) throws -> OpenTypeFontProvider {
        try .init(data:OpenTypeMathResources.stixO3Data(),identity:.stixO3(),profile:.openTypeO3,maximumRequests:count)
    }
    private func compile(_ source: String, mode: MathMode, key: String, budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        let request = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:key,revision:1),text:source,profile:.katex019)),
            registry:registry.identity,mode:mode,budgets:budgets)
        guard case .compiled(let document) = try TeXCompiler(registry:registry).compile(request) else {
            throw ContractError.invalid("C18 required original source did not compile")
        }
        return document
    }
    private func exercise(_ source: String, mode: MathMode = .inline, size: Double = 20,
                          owner: OpenTypeFontProvider, key: String, budgets: EngineBudgets = .init()) throws -> OpenTypeLayoutEvaluation {
        let document = try compile(source,mode:mode,key:key,budgets:budgets)
        let projection = try OpenTypeSemanticProjector().project(document,profile:.openTypeO3)
        let input = try LayoutRequest(notation:document,profile:.openTypeO3,nominalSize:DrawingPoints(size),resources:owner.closure)
        let engine = try OpenTypeLayout(metrics:owner.metrics,projection:projection,requestGate:owner.requestGate)
        let token = RequestToken(id:key,generation:1)
        let output: (OpenTypeLayoutEvaluation,ResourcePreparationOutcome) = try owner.perform(token:token,request:input) { current in
            let preparation = try current.prepare(.init(profile:input.profile,resources:input.resources))
            return (try engine.layoutWithSelections(input),preparation)
        }
        guard case .prepared = output.1 else { throw ContractError.invalid("C18 required resource preparation unavailable") }
        if case .laidOut(let result) = output.0.outcome {
            XCTAssertEqual(result.request,input)
            XCTAssertEqual(result.displayList.resources,owner.closure)
            XCTAssertEqual(Set(result.displayList.knownNodes),Set(document.draft.nodes.map(\.id)))
            let projected = Dictionary(uniqueKeysWithValues:projection.delimiters.map { ($0.nodeID,$0) })
            XCTAssertEqual(Set(output.0.delimiterSelections.map(\.nodeID)),Set(projected.keys))
            for selection in output.0.delimiterSelections {
                let endpoint = try XCTUnwrap(document.draft.nodes.first { $0.id == selection.nodeID })
                let fence = try XCTUnwrap(document.draft.nodes.first { $0.id == selection.fenceID }?.fenceIntent)
                XCTAssertTrue(selection.nodeID == fence.left || selection.nodeID == fence.right)
                XCTAssertEqual(selection.sourceOrigin,endpoint.origin)
                XCTAssertEqual(selection.intent,endpoint.delimiterIntent)
                XCTAssertEqual(selection.logicalScalar,projected[selection.nodeID]?.logicalScalar)
                let runs = result.displayList.operations.compactMap { op -> GlyphRun? in
                    if case .glyphs(let run) = op, run.node == selection.nodeID { return run }; return nil
                }
                if let plan = selection.plan {
                    XCTAssertEqual(runs.count,plan.glyphs.count)
                    XCTAssertGreaterThanOrEqual(plan.extent.value,plan.target.value)
                    for (index, run) in runs.enumerated() {
                        XCTAssertEqual(run.pointSize,selection.pointSize)
                        XCTAssertEqual(run.glyphs.count,1)
                        XCTAssertEqual(run.glyphs.first?.glyph,plan.glyphs[index].glyph)
                        let p = selection.placements[index]
                        let factor = selection.pointSize.value / Double(owner.metrics.identity.font.unitsPerEm)
                        XCTAssertEqual(try XCTUnwrap(run.glyphs.first).position.x.value,selection.origin.x.value+p.x.value*factor,accuracy:1e-9)
                        XCTAssertEqual(try XCTUnwrap(run.glyphs.first).position.y.value,selection.origin.y.value+p.baseline.value*factor,accuracy:1e-9)
                    }
                } else { XCTAssertTrue(runs.isEmpty && selection.logicalScalar == nil) }
            }
        }
        if let folder = ProcessInfo.processInfo.environment["RHOE_C18_EVIDENCE_DIR"] {
            struct Record: Encodable {
                let kind = "Actual package source/projection/C preparation/layout; Core/drawing/comparison notRun"
                let testedSource, source: String
                let token: RequestToken
                let projection: OpenTypeSemanticProjection
                let preparation: ResourcePreparationOutcome
                let evaluation: OpenTypeLayoutEvaluation
                let creatingPhysicalThread: UInt64
                let ownerID: UUID
                let metricsRevision, layoutPolicy, providerRevision: String
            }
            let directory = URL(fileURLWithPath:folder,isDirectory:true)
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            let file = directory.appendingPathComponent(key+".json")
            guard !FileManager.default.fileExists(atPath:file.path) else { throw ContractError.invalid("Preserve previous C18 observations; use a fresh invocation directory") }
            let record = Record(testedSource:ProcessInfo.processInfo.environment["RHOE_C18_TESTED_SOURCE"] ?? "notSupplied",source:source,
                token:token,projection:projection,preparation:output.1,evaluation:output.0,
                creatingPhysicalThread:owner.creatingPhysicalThread,ownerID:owner.metrics.ownerIdentity,
                metricsRevision:owner.metrics.metricsRevision,layoutPolicy:owner.metrics.layoutPolicy,providerRevision:owner.providerRevision)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys,.prettyPrinted]
            try encoder.encode(record).write(to:file,options:.atomic)
        }
        return output.0
    }
    private func required(_ evaluation: OpenTypeLayoutEvaluation) throws -> LayoutResult {
        guard case .laidOut(let result) = evaluation.outcome else { throw ContractError.invalid("C18 required real source layout unavailable") }
        return result
    }
    private func tall(_ levels: Int = 4) -> String {
        var source = "x"
        for _ in 0..<levels { source = "\\dfrac{"+source+"}{"+source+"}" }
        return source
    }

    func testActualFourteenLogicalEndpointsAcrossModesAndSizesKeepOriginalOwnership() throws {
        let p = try owner(); defer { try? p.close() }
        let pairs = [("(",")"),("[","]"),("\\{","\\}"),("\\langle","\\rangle"),
            ("\\vert","\\vert"),("\\Vert","\\Vert"),("\\lfloor","\\rfloor"),("\\lceil","\\rceil")]
        var seen = Set<UInt32>(), sequence = 0
        for mode in [MathMode.inline,.display] {
            for size in [20.0,40] {
                for pair in pairs {
                    sequence += 1
                    let output = try exercise("\\left"+pair.0+" \\frac{x}{y} \\right"+pair.1,
                        mode:mode,size:size,owner:p,key:"C18.families.\(sequence)")
                    _ = try required(output)
                    XCTAssertEqual(output.delimiterSelections.count,2)
                    seen.formUnion(output.delimiterSelections.compactMap(\.logicalScalar))
                }
            }
        }
        XCTAssertEqual(seen,OpenTypeMathContract.delimiterSemanticScalars)
    }

    func testActualTallSourceSelectsMultipartBeyondReadyVariantsAndBalancedBraceSlots() throws {
        let p = try owner(); defer { try? p.close() }
        for (index,pair) in [("(",")"),("\\{","\\}"),("[","]")].enumerated() {
            let output = try exercise("\\left"+pair.0+" "+tall()+" \\right"+pair.1,owner:p,key:"C18.assembly.\(index)")
            _ = try required(output)
            for selection in output.delimiterSelections {
                let plan = try XCTUnwrap(selection.plan)
                XCTAssertEqual(plan.kind,.assembly)
                let scalar = try XCTUnwrap(selection.logicalScalar)
                let c = try p.metrics.construction(for:scalar)
                XCTAssertGreaterThan(selection.target.value,try XCTUnwrap(c.variants.last).advance.value)
                XCTAssertGreaterThan(plan.glyphs.count,1)
                if scalar == 123 || scalar == 125 {
                    XCTAssertGreaterThan(plan.repeatCountPerExtender,0)
                    XCTAssertEqual(plan.glyphs.filter { $0.sourcePartIndex == 1 }.count,plan.repeatCountPerExtender)
                    XCTAssertEqual(plan.glyphs.filter { $0.sourcePartIndex == 3 }.count,plan.repeatCountPerExtender)
                    XCTAssertEqual(plan.glyphs.filter { $0.sourcePartIndex == 2 }.count,1)
                }
            }
        }
    }

    func testActualStylesNestedEmptyScriptsAndNullSidesKeepLocalAxisAndPinnedNullSpace() throws {
        let p = try owner(); defer { try? p.close() }
        let styles = [("\\displaystyle",20.0),("\\textstyle",20),("\\scriptstyle",14),("\\scriptscriptstyle",11)]
        for (index,item) in styles.enumerated() {
            let output = try exercise(item.0+" \\left. \\dfrac{x}{y} \\right)_A^2",owner:p,key:"C18.style.\(index)")
            let result = try required(output)
            XCTAssertEqual(result.displayList.metrics.mathAxis.value,item.1*0.258,accuracy:1e-12)
            XCTAssertTrue(output.delimiterSelections.allSatisfy { $0.pointSize.value == item.1 })
            let invisible = try XCTUnwrap(output.delimiterSelections.first { $0.logicalScalar == nil })
            XCTAssertEqual(invisible.intent.nullPolicy,.texNullSpace)
            XCTAssertEqual(invisible.nullAdvance.value,2.4,accuracy:1e-12)
            XCTAssertNil(invisible.plan)
        }
        let sources = ["\\left(\\right)","\\left.\\right.","\\left(\\left[\\frac{x}{y}\\right]\\right)",
            "x+\\left( x\\right)^A", "\\left(\\frac{}{}\\right)"]
        for (index,source) in sources.enumerated() {
            _ = try required(exercise(source,owner:p,key:"C18.structure.\(index)"))
        }
    }

    func testActualAngleBeyondLargestVariantIsSourceAttributedUnsupportedWithoutPartialList() throws {
        let p = try owner(); defer { try? p.close() }
        let output = try exercise("\\left\\langle "+tall()+" \\right\\rangle",owner:p,key:"C18.angle.insufficient")
        guard case .unsupported(let diagnostics) = output.outcome else { return XCTFail("Genuine no-assembly boundary must remain unsupported") }
        XCTAssertFalse(diagnostics.isEmpty)
        XCTAssertTrue(diagnostics.allSatisfy { $0.code == .unsupportedFeature && !$0.spans.isEmpty })
        XCTAssertTrue(output.delimiterSelections.isEmpty)
    }

    func testO3StillRequiresRealBRecomputingValidationAndExactProfileOwner() throws {
        let p = try owner(); defer { try? p.close() }
        let document = try compile("\\left( x\\right)",mode:.inline,key:"C18.validation")
        let projection = try OpenTypeSemanticProjector().project(document,profile:.openTypeO3)
        let first = try XCTUnwrap(projection.atoms.first)
        let replacement = try OpenTypeSemanticAtom(nodeID:first.nodeID,scalars:[0x1d466],atomClass:first.atomClass,variant:first.variant)
        let tampered = try OpenTypeSemanticProjection(document:document,semanticMap:projection.semanticMap,producer:projection.producer,
            atoms:projection.atoms.map { $0.nodeID == first.nodeID ? replacement : $0 },profile:.openTypeO3,delimiters:projection.delimiters)
        XCTAssertThrowsError(try OpenTypeLayout(metrics:p.metrics,projection:tampered,requestGate:p.requestGate))
        XCTAssertThrowsError(try OpenTypeSemanticProjector().project(document,profile:.openTypeO2))
        let foreign = try OpenTypeFontProvider(data:OpenTypeMathResources.stixData(),identity:.stixO1(),profile:.openTypeO2)
        defer { try? foreign.close() }
        XCTAssertThrowsError(try OpenTypeLayout(metrics:foreign.metrics,projection:projection,requestGate:foreign.requestGate))
    }

    func testActualFractionRuleAndDelimiterInstancesShareOneOutputBudget() throws {
        let p = try owner(); defer { try? p.close() }
        // B's real projection debits two atoms plus two retained endpoints=4.
        // C additionally needs the actual fraction rule: the same four-operation
        // budget must fail at the second fence rather than before B projection.
        let output = try exercise("\\left(\\frac{x}{y}\\right)",owner:p,key:"C18.aggregate.exhausted",
            budgets:.init(drawOperations:4))
        guard case .failed(let diagnostics) = output.outcome else { return XCTFail("Aggregate budget must fail without partial output") }
        XCTAssertTrue(diagnostics.contains { $0.code == .resourceExhausted && !$0.spans.isEmpty })
        XCTAssertTrue(output.delimiterSelections.isEmpty)
    }

    func testActualNullOnlyFractionControlsCannotHideRequiredRuleFromNestedNullAdvance() throws {
        let p = try owner(); defer { try? p.close() }
        var sequence = 0
        for mode in [MathMode.inline,.display] {
            for size in [20.0,40] {
                for (index,source) in ["\\left.\\right.","\\left.\\frac{}{}\\right."].enumerated() {
                    sequence += 1
                    let output = try exercise(source,mode:mode,size:size,owner:p,key:"C18.null-proof.\(sequence)")
                    let result = try required(output)
                    XCTAssertTrue(result.displayList.operations.isEmpty)
                    XCTAssertEqual(result.displayList.metrics.advance.value,0.24*size,accuracy:1e-12)
                    XCTAssertEqual(result.displayList.metrics.inkBounds.width.value,0)
                    XCTAssertEqual(result.displayList.metrics.inkBounds.height.value,0)
                    XCTAssertEqual(output.delimiterSelections.count,2)
                    XCTAssertTrue(output.delimiterSelections.allSatisfy {
                        $0.logicalScalar == nil && $0.plan == nil && $0.placements.isEmpty
                    })
                    if index == 0 {
                        XCTAssertEqual(result.displayList.metrics.ascent.value,0)
                        XCTAssertEqual(result.displayList.metrics.descent.value,0)
                    } else {
                        XCTAssertGreaterThan(result.displayList.metrics.ascent.value,0)
                        XCTAssertGreaterThan(result.displayList.metrics.descent.value,0)
                    }
                }
                sequence += 1
                let output = try exercise("\\left.\\frac{\\left.\\right.}{}\\right.",
                    mode:mode,size:size,owner:p,key:"C18.null-proof.\(sequence)")
                let result = try required(output)
                let fractions = result.request.notation.draft.nodes.compactMap { node -> NodeID? in
                    if case .fraction = node.kind { return node.id }; return nil
                }
                XCTAssertEqual(fractions.count,1)
                XCTAssertEqual(output.delimiterSelections.count,4)
                XCTAssertTrue(output.delimiterSelections.allSatisfy {
                    $0.logicalScalar == nil && $0.plan == nil && $0.placements.isEmpty
                })
                let rules = result.displayList.operations.compactMap { operation -> (MathRect,NodeID?)? in
                    if case .fillRule(let rectangle,let node) = operation { return (rectangle,node) }; return nil
                }
                XCTAssertEqual(result.displayList.operations.count,1)
                let rule = try XCTUnwrap(rules.first)
                XCTAssertEqual(rule.1,fractions.first)
                // Independent frozen source policy: two inner texNullSpace
                // endpoints give the numerator0.24nominal-em of real advance.
                XCTAssertEqual(rule.0.width.value,0.24*size,accuracy:1e-12)
                XCTAssertGreaterThan(rule.0.height.value,0)
                XCTAssertEqual(result.displayList.metrics.advance.value,0.48*size,accuracy:1e-12)
                XCTAssertGreaterThan(result.displayList.metrics.inkBounds.width.value,0)
                XCTAssertGreaterThan(result.displayList.metrics.inkBounds.height.value,0)
            }
        }
    }
}
