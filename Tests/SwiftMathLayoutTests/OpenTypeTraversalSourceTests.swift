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




}
