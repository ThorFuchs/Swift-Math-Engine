import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathNotation
import SwiftMathTeX

/// Existing source owners in a new physical context. Neither source acceptance
/// nor a physical construction key asserts native layout/drawing availability.
final class W26DecorationSemanticConservationTests: XCTestCase {
    func testAllFifteenRolesPreserveV1V2V3MeaningAndWireInBothModes() throws {
        let kinds: [DecorationKind] = [
            .overbrace, .underbrace, .overbracket, .underbracket, .overgroup, .undergroup,
            .overleftarrow, .underleftarrow, .overrightarrow, .underrightarrow,
            .overleftrightarrow, .underleftrightarrow, .Overrightarrow,
            .overleftharpoon, .overrightharpoon
        ]
        XCTAssertEqual(Set(kinds), Set(OpenTypeW26DecorationContract.decorationScalars.keys))
        let projector = OpenTypeSemanticProjector()
        for kind in kinds {
            for mode in [MathMode.inline, .display] {
                let document = try b25Compiled(kind.command + "{a+b}", mode: mode)
                var previous: [(OpenTypeSemanticProjection, Data)] = []
                for profile in [LayoutProfile.openTypeW25, .openTypeW25V2, .openTypeW25V3] {
                    let value = try b25ConserveTreeAndProjection(document, profile: profile)
                    previous.append((value, try InspectionEncoding.encode(value)))
                }
                let selected = try b25ConserveTreeAndProjection(document, profile: .openTypeW25V4)
                XCTAssertEqual(selected.producer, "W26.B.OpenType.decorations.v1")
                XCTAssertEqual(selected.producer, OpenTypeW26DecorationContract.projectionProducer)
                for (old, bytes) in previous {
                    XCTAssertEqual(selected.document, old.document)
                    XCTAssertEqual(selected.semanticMap, old.semanticMap)
                    XCTAssertEqual(selected.atoms, old.atoms)
                    XCTAssertEqual(selected.delimiters, old.delimiters)
                    XCTAssertEqual(try InspectionEncoding.encode(projector.project(document,
                        profile: old.profile)), bytes)
                }
                let owner = try XCTUnwrap(document.draft.nodes.first { $0.decorationIntent?.kind == kind })
                XCTAssertEqual(owner.kind.children.count, 1)
                XCTAssertFalse(selected.atoms.contains { $0.nodeID == owner.id })
                XCTAssertEqual(owner.decorationIntent?.kind.placement, kind.placement)
            }
        }
    }

    func testEmptyNestedWrappedAndWideBodiesStayLogicalWithoutNativeClaims() throws {
        let controls = [
            #"\overbrace{}"#,
            #"\underbrace{}"#,
            #"\overgroup{abcdefghijklmnopqrstuvwx}"#,
            #"\undergroup{\mathbf{ij}}"#,
            #"\overrightarrow{abcdefghijklmnopqrstuvwx}"#,
            #"\overleftrightarrow{\frac{a}{b}+i}"#,
            #"{\scriptstyle\underleftarrow{\hat{i}}_j^2}"#,
            #"\overbrace{\underbrace{a+b}_n}^k"#
        ]
        for source in controls {
            for mode in [MathMode.inline, .display] {
                let document = try b25Compiled(source, mode: mode)
                let before = try InspectionEncoding.encode(document)
                let previous = try b25ConserveTreeAndProjection(document, profile: .openTypeW25V3)
                let selected = try b25ConserveTreeAndProjection(document, profile: .openTypeW25V4)
                XCTAssertEqual(selected.atoms, previous.atoms)
                XCTAssertEqual(selected.delimiters, previous.delimiters)
                XCTAssertEqual(try InspectionEncoding.encode(selected.document), before)
                // A wide group/arrow can later exceed a real finite construction
                // or hit the pinned bad joint; projection must not erase its body.
                for node in document.draft.nodes where node.decorationIntent != nil {
                    try document.draft.sources.validate(node.origin)
                    XCTAssertEqual(node.kind.children.count, 1)
                    XCTAssertFalse(selected.atoms.contains { $0.nodeID == node.id })
                }
            }
        }
    }

    func testBraceAndBracketLabelsKeepLimitsAndOppositeScriptOwners() throws {
        for kind in [DecorationKind.overbrace, .underbrace, .overbracket, .underbracket] {
            for mode in [MathMode.inline, .display] {
                let source = kind.command + "{a+b}_i^n"
                let document = try b25Compiled(source, mode: mode)
                let selected = try b25ConserveTreeAndProjection(document, profile: .openTypeW25V4)
                let owner = try XCTUnwrap(document.draft.nodes.first { $0.decorationIntent?.kind == kind })
                let label = try XCTUnwrap(document.draft.nodes.first {
                    if case .scripts(let base, _, _, .limits) = $0.kind { return base == owner.id }
                    return false
                })
                let opposite = try XCTUnwrap(document.draft.nodes.first {
                    if case .scripts(let base, _, _, .side) = $0.kind { return base == label.id }
                    return false
                })
                guard case .scripts(let labelBase, let labelLower, let labelUpper, .limits) = label.kind,
                      case .scripts(let outerBase, let sideLower, let sideUpper, .side) = opposite.kind else {
                    return XCTFail("Missing actual label/side owner structure")
                }
                XCTAssertEqual(labelBase, owner.id)
                XCTAssertEqual(outerBase, label.id)
                if kind.placement == .above {
                    XCTAssertNil(labelLower); XCTAssertNotNil(labelUpper)
                    XCTAssertNotNil(sideLower); XCTAssertNil(sideUpper)
                } else {
                    XCTAssertNotNil(labelLower); XCTAssertNil(labelUpper)
                    XCTAssertNil(sideLower); XCTAssertNotNil(sideUpper)
                }
                let spans = try label.origin.spans.map { try document.draft.sources.primary.slice($0) }
                XCTAssertTrue(spans.last?.hasPrefix(kind.placement == .above ? "^" : "_") ?? false)
                XCTAssertEqual(selected.document, document)
            }
        }
    }

    func testV4RejectsMixedWiresForgedMeaningAndPhysicalKeysAsAtoms() throws {
        let document = try b25Compiled(#"\overrightarrow{i}+j"#)
        let projector = OpenTypeSemanticProjector()
        let selected = try projector.project(document, profile: .openTypeW25V4)
        let wire = try XCTUnwrap(JSONSerialization.jsonObject(
            with: InspectionEncoding.encode(selected)) as? [String: Any])
        for profile in [LayoutProfile.openTypeW25, .openTypeW25V2, .openTypeW25V3] {
            var wrongProfile = wire
            wrongProfile["profile"] = profile.rawValue
            XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                from: JSONSerialization.data(withJSONObject: wrongProfile)))
            var wrongProducer = wire
            wrongProducer["producer"] = try OpenTypeMathContract.projectionProducer(for: profile)
            XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                from: JSONSerialization.data(withJSONObject: wrongProducer)))
            let old = try projector.project(document, profile: profile)
            var oldWire = try XCTUnwrap(JSONSerialization.jsonObject(
                with: InspectionEncoding.encode(old)) as? [String: Any])
            oldWire["profile"] = LayoutProfile.openTypeW25V4.rawValue
            XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                from: JSONSerialization.data(withJSONObject: oldWire)))
        }
        let original = try XCTUnwrap(selected.atoms.first { $0.scalars == [0x1D456] })
        // These six physical construction keys are explicitly absent from the
        // frozen atom logical map. A new role must not mint atom authority.
        let constructionOnly: [UInt32] = [9140, 9141, 9182, 9183, 9184, 9185]
        for scalar in constructionOnly {
            XCTAssertThrowsError(try OpenTypeSemanticAtom(nodeID: original.nodeID, scalars: [scalar],
                atomClass: original.atomClass, variant: original.variant, selection: selected.semanticMap))
        }
        let changed = try OpenTypeSemanticAtom(nodeID: original.nodeID, scalars: [0x1D457],
            atomClass: original.atomClass, variant: original.variant, selection: selected.semanticMap)
        let forged = try OpenTypeSemanticProjection(document: document, semanticMap: selected.semanticMap,
            producer: selected.producer, atoms: selected.atoms.map { $0.nodeID == original.nodeID ? changed : $0 },
            profile: selected.profile, delimiters: selected.delimiters)
        XCTAssertThrowsError(try projector.validate(forged)) { error in
            XCTAssertEqual((error as? OpenTypeProjectionFailure)?.code, .resourceMismatch)
        }
    }
}
