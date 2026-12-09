import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathNotation
import SwiftMathTeX

/// Additive compatibility controls, never replacements for new opt-in positives.
/// Frozen contexts retain their actual refusal; original positive gaps stay open.
final class W26FrozenDotlessProfileTests: XCTestCase {
    func testWholeOriginalRequestsKeepSourceIntentAndFrozenRefusals() throws {
        let requests = [
            #"i+j+\imath+\jmath"#,
            #"\hat{\imath}+\widehat{\jmath}"#,
            #"\begin{matrix}\hat{i}&\widehat{ij}\\j&\imath\end{matrix}"#,
            #"\hat{i}_j^2+\hat{\imath}+\widehat{ij}+\underline{j}"#,
            #"{\hat{\imath}}"# // C's additional original witness, not a swap.
        ]
        let projector = OpenTypeSemanticProjector()
        for source in requests {
            for mode in [MathMode.inline, .display] {
                let document = try b25Compiled(source, mode: mode)
                let bytes = try InspectionEncoding.encode(document)
                XCTAssertEqual(document.draft.sources.primary.text, source)
                XCTAssertEqual(document.draft.mode, mode)
                let dotless = document.draft.nodes.filter { node in
                    guard node.fontRecipe == nil, node.coreText == "\u{0131}" || node.coreText == "\u{0237}",
                          case .atom(_, .identifier, .ordinary, .italic) = node.kind else { return false }
                    return node.origin.expansions.contains { $0.pinnedDefinition?.recipe == .dualOutputDotless }
                }
                let first = try XCTUnwrap(dotless.first)
                for node in dotless {
                    let expansion = try XCTUnwrap(node.origin.expansions.first { $0.pinnedDefinition?.recipe == .dualOutputDotless })
                    let definition = try XCTUnwrap(expansion.pinnedDefinition)
                    try definition.validate()
                    XCTAssertEqual(node.coreText, definition.coreText)
                    XCTAssertEqual(try document.draft.sources.primary.slice(expansion.invocation), expansion.macroName)
                }
                let byID = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
                var pending = [document.draft.root], seen = Set<NodeID>()
                while let id = pending.popLast() {
                    XCTAssertTrue(seen.insert(id).inserted)
                    let node = try XCTUnwrap(byID[id])
                    try document.draft.sources.validate(node.origin)
                    pending.append(contentsOf: node.kind.children)
                }
                XCTAssertEqual(seen.count, document.draft.nodes.count)
                for profile in [LayoutProfile.openTypeW25, .openTypeW25V2, .openTypeW25V3, .openTypeW25V4] {
                    XCTAssertThrowsError(try projector.project(document, profile: profile)) { error in
                        let failure = error as? OpenTypeProjectionFailure
                        XCTAssertEqual(failure?.code, .unsupportedFeature)
                        XCTAssertEqual(failure?.nodeID, first.id)
                    }
                }
                let decoded = try JSONDecoder().decode(ValidatedNotationDocument.self, from: bytes)
                XCTAssertEqual(decoded, document)
                XCTAssertEqual(try InspectionEncoding.encode(document), bytes)
            }
        }
    }

    func testFrozenProfilesKeepOriginalMapProducerAndScalarBoundaries() throws {
        let map = try OpenTypeW25Contract.logicalMapIdentity
        XCTAssertEqual(map.digest.hex, "6e736b74b8573bc7e2ee8d3f8345035ec1a584077a28358b2ef3908b2ec5657e")
        let profiles: [(LayoutProfile, String)] = [
            (.openTypeW25, OpenTypeW25Contract.projectionProducer),
            (.openTypeW25V2, OpenTypeW26Contract.projectionProducer),
            (.openTypeW25V3, OpenTypeW26AccentContract.projectionProducer),
            (.openTypeW25V4, OpenTypeW26DecorationContract.projectionProducer)
        ]
        for (profile, producer) in profiles {
            XCTAssertEqual(try OpenTypeMathContract.semanticMapIdentity(for: profile), map)
            XCTAssertEqual(try OpenTypeMathContract.projectionProducer(for: profile), producer)
        }
        XCTAssertTrue(OpenTypeW25Contract.logicalScalars.contains(0x0131))
        XCTAssertTrue(OpenTypeW25Contract.logicalScalars.contains(0x0237))
        for scalar in [UInt32(0x1D6A4), UInt32(0x1D6A5)] {
            XCTAssertFalse(OpenTypeW25Contract.logicalScalars.contains(scalar))
            XCTAssertThrowsError(try OpenTypeSemanticAtom(nodeID: .init(rawValue: 0), scalars: [scalar],
                atomClass: .ordinary, variant: .italic, selection: map))
        }
    }
}
