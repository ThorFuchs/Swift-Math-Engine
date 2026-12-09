import Darwin
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources
import SwiftMathLayout

/// Real B documents and the physical creating-thread C owner. These tests are
/// source/layout controls, separate from P/E's original-worker stack/oracle runs.
final class OpenTypeTraversalSourceTests: XCTestCase {
    private func owner(_ profile: LayoutProfile) throws -> OpenTypeFontProvider {
        let o3 = profile == .openTypeO3
        return try .init(data:o3 ? OpenTypeMathResources.stixO3Data():OpenTypeMathResources.stixData(),
            identity:o3 ? .stixO3():.stixO1(),profile:profile,maximumRequests:64)
    }

    private func compile(_ text: String, mode: MathMode, key: String) throws -> ValidatedNotationDocument {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        let request = try CompileRequest(sources:.init(primary:.init(
            key:.init(documentID:key,revision:1),text:text,profile:.katex019)),registry:registry.identity,mode:mode)
        guard case .compiled(let document) = try TeXCompiler(registry:registry).compile(request) else {
            throw ContractError.invalid("C22 required original OpenType traversal source did not compile")
        }
        XCTAssertEqual(document.draft.sources,request.sources)
        return document
    }

    private func evaluate(_ document: ValidatedNotationDocument, owner: OpenTypeFontProvider,
                          key: String) throws -> OpenTypeLayoutEvaluation {
        let original = try InspectionEncoding.encode(document), thread = pthread_self()
        let projection = try OpenTypeSemanticProjector().project(document,profile:owner.profile)
        let request = try LayoutRequest(notation:document,profile:owner.profile,
            nominalSize:DrawingPoints(20),resources:owner.closure)
        let layout = try OpenTypeLayout(metrics:owner.metrics,projection:projection,requestGate:owner.requestGate)
        let result: OpenTypeLayoutEvaluation = try owner.perform(token:.init(id:key,generation:1),request:request) { current in
            guard case .prepared = try current.prepare(.init(profile:request.profile,resources:request.resources)) else {
                throw ContractError.invalid("C22 actual OpenType preparation unavailable")
            }
            return try layout.layoutWithSelections(request)
        }
        XCTAssertNotEqual(pthread_equal(thread,pthread_self()),0)
        XCTAssertEqual(try InspectionEncoding.encode(document),original)
        if case .laidOut(let output) = result.outcome {
            XCTAssertEqual(output.request,request)
            XCTAssertEqual(output.displayList.resources,owner.closure)
            XCTAssertEqual(Set(output.displayList.knownNodes),Set(document.draft.nodes.map(\.id)))
            XCTAssertEqual(output.displayList.producer,.layoutEngine(revision:try OpenTypeLayout.revision(for:owner.profile)))
        } else { XCTAssertTrue(result.delimiterSelections.isEmpty) }
        return result
    }

    private func required(_ evaluation: OpenTypeLayoutEvaluation) throws -> LayoutResult {
        guard case .laidOut(let result) = evaluation.outcome else {
            throw ContractError.invalid("C22 required actual OpenType layout unavailable")
        }
        return result
    }

    private func descendants(_ id: NodeID, in document: ValidatedNotationDocument) -> Set<NodeID> {
        let nodes = Dictionary(uniqueKeysWithValues:document.draft.nodes.map { ($0.id,$0) })
        var pending = [id], seen = Set<NodeID>()
        while let next = pending.popLast() {
            guard seen.insert(next).inserted, let node = nodes[next] else { continue }
            pending.append(contentsOf:node.kind.children)
        }
        return seen
    }

    private func runs(_ result: LayoutResult) -> [GlyphRun] {
        result.displayList.operations.compactMap { if case .glyphs(let run) = $0 { return run }; return nil }
    }

    func testActualDeepGroupsPreserveExactSingleAtomGeometryAcrossOldProfiles() throws {
        for profile in [LayoutProfile.openTypeO1,.openTypeO1V2,.openTypeO2,.openTypeO3] {
            let p = try owner(profile); defer { try? p.close() }
            for mode in [MathMode.inline,.display] {
                let key = "C22.groups.\(profile).\(mode)"
                let control = try required(evaluate(compile("x",mode:mode,key:key+".control"),owner:p,key:key+".control"))
                let controlRun = try XCTUnwrap(runs(control).first)
                for depth in [16,48] {
                    let source = String(repeating:"{",count:depth)+"x"+String(repeating:"}",count:depth)
                    let document = try compile(source,mode:mode,key:key+".\(depth)")
                    let result = try required(evaluate(document,owner:p,key:key+".\(depth)"))
                    let actual = try XCTUnwrap(runs(result).first)
                    XCTAssertEqual(result.displayList.operations.count,1)
                    XCTAssertEqual(try InspectionEncoding.encode(result.displayList.metrics),try InspectionEncoding.encode(control.displayList.metrics))
                    XCTAssertEqual(actual.font,controlRun.font)
                    XCTAssertEqual(actual.pointSize,controlRun.pointSize)
                    XCTAssertEqual(actual.glyphs,controlRun.glyphs)
                    XCTAssertTrue(actual.node.map { descendants(document.draft.root,in:document).contains($0) } == true)
                }
            }
        }
    }

    func testActualDeepFractionsRetainRuleOwnershipAndGlyphBeforeRuleOrder() throws {
        for profile in [LayoutProfile.openTypeO2,.openTypeO3] {
            let p = try owner(profile); defer { try? p.close() }
            for depth in [16,24] {
                var source = "x"
                for _ in 0..<depth { source = "\\frac{"+source+"}{x}" }
                if profile == .openTypeO3 { source = "\\left("+source+"\\right)" }
                let key = "C22.fractions.\(profile).\(depth)"
                let document = try compile(source,mode:.inline,key:key)
                let evaluation = try evaluate(document,owner:p,key:key)
                let result = try required(evaluation)
                let fractionIDs = Set(document.draft.nodes.compactMap { node -> NodeID? in
                    if case .fraction = node.kind { return node.id }; return nil
                })
                var seenRule = false, ruleIDs: [NodeID] = []
                for operation in result.displayList.operations {
                    switch operation {
                    case .glyphs: XCTAssertFalse(seenRule)
                    case .fillRule(let rect, let node):
                        seenRule = true
                        ruleIDs.append(try XCTUnwrap(node))
                        XCTAssertGreaterThan(rect.width.value,0); XCTAssertGreaterThan(rect.height.value,0)
                    default: XCTFail("Unexpected old OpenType operation family")
                    }
                }
                XCTAssertEqual(ruleIDs.count,depth); XCTAssertEqual(Set(ruleIDs),fractionIDs)
                XCTAssertEqual(evaluation.delimiterSelections.count,profile == .openTypeO3 ? 2:0)
            }
        }
    }

    func testActualUpperBeforeLowerScriptsPreserveGlyphRuleAndSelectionOrder() throws {
        let p = try owner(.openTypeO3); defer { try? p.close() }
        let source = "x_{\\left[\\frac{y}{2}\\right]}^{\\left(\\frac{A}{i}\\right)}"
        let document = try compile(source,mode:.inline,key:"C22.scripts.order")
        let script = try XCTUnwrap(document.draft.nodes.first { if case .scripts = $0.kind { return true }; return false })
        guard case .scripts(let base, let lowerID, let upperID, .side) = script.kind else { return XCTFail("Missing original side scripts") }
        let upper = descendants(try XCTUnwrap(upperID),in:document)
        let lower = descendants(try XCTUnwrap(lowerID),in:document)
        let baseIDs = descendants(base,in:document)
        let evaluation = try evaluate(document,owner:p,key:"C22.scripts.order")
        let result = try required(evaluation)
        let runIDs = try runs(result).map { try XCTUnwrap($0.node) }
        XCTAssertTrue(baseIDs.contains(try XCTUnwrap(runIDs.first)))
        let firstLower = try XCTUnwrap(runIDs.firstIndex { lower.contains($0) })
        XCTAssertGreaterThan(firstLower,1)
        guard firstLower > 1 else { return }
        XCTAssertTrue(runIDs[1..<firstLower].allSatisfy(upper.contains))
        XCTAssertTrue(runIDs[firstLower...].allSatisfy(lower.contains))
        let ruleIDs = result.displayList.operations.compactMap { op -> NodeID? in
            if case .fillRule(_,let node) = op { return node }; return nil
        }
        XCTAssertEqual(ruleIDs.count,2)
        guard ruleIDs.count == 2 else { return }
        XCTAssertTrue(upper.contains(ruleIDs[0])); XCTAssertTrue(lower.contains(ruleIDs[1]))
        XCTAssertEqual(evaluation.delimiterSelections.count,4)
        XCTAssertTrue(evaluation.delimiterSelections.prefix(2).allSatisfy { upper.contains($0.nodeID) })
        XCTAssertTrue(evaluation.delimiterSelections.suffix(2).allSatisfy { lower.contains($0.nodeID) })
    }

    func testActualUpperFailurePrecedesLowerAndPublishesNoPartialSelections() throws {
        let p = try owner(.openTypeO3); defer { try? p.close() }
        var tall = "x"
        for _ in 0..<4 { tall = "\\dfrac{"+tall+"}{"+tall+"}" }
        let angle = "\\left\\langle "+tall+" \\right\\rangle"
        let document = try compile("x_{"+angle+"}^{"+angle+"}",mode:.inline,key:"C22.scripts.failure-order")
        let script = try XCTUnwrap(document.draft.nodes.first { if case .scripts = $0.kind { return true }; return false })
        guard case .scripts(_,_,let upperID,.side) = script.kind else { return XCTFail("Missing original side scripts") }
        let upper = descendants(try XCTUnwrap(upperID),in:document)
        let fence = try XCTUnwrap(document.draft.nodes.first { upper.contains($0.id) && $0.fenceIntent != nil }?.fenceIntent)
        let endpoint = try XCTUnwrap(document.draft.nodes.first { $0.id == fence.left })
        let output = try evaluate(document,owner:p,key:"C22.scripts.failure-order")
        guard case .unsupported(let diagnostics) = output.outcome else { return XCTFail("Original tall-angle frontier changed") }
        XCTAssertEqual(diagnostics.count,1)
        XCTAssertEqual(diagnostics.first?.code,.unsupportedFeature)
        XCTAssertEqual(diagnostics.first?.spans,endpoint.origin.spans)
        XCTAssertEqual(diagnostics.first?.message,"O3 delimiter has no sufficient ready variant or assembly")
        XCTAssertTrue(output.delimiterSelections.isEmpty)
    }
}
