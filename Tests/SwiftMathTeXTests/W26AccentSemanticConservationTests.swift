import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathNotation
import SwiftMathTeX

/// Logical conservation only. C selects dtls/flac glyphs and measures actual
/// post-dtls ink; no physical substitution or height is asserted by these tests.
final class W26AccentSemanticConservationTests: XCTestCase {
    func testExplicitV5PreservesAllOriginalControlsAndFrozenCompatibleWires() throws {
        // Explicit partition: all12 original whole requests remain positives in
        // v5; only the9 old-admitted requests can conserve v1–v4 positive wires.
        let controls: [(source: String, requiresDotlessMap: Bool)] = [
            (#"i+j+\imath+\jmath"#, true),
            (#"\hat{i}_j^2+\hat{j}_i^2"#, false),
            (#"\widehat{\mathbf{i}}_j^2"#, false),
            (#"\widehat{ij}_k^2"#, false),
            (#"\hat{\hat{i}}^2"#, false),
            (#"{\scriptstyle\hat{i}_j^2}"#, false),
            (#"\hat{{\scriptstyle i}}_j^2"#, false),
            (#"\underline{i}+\underbrace{i}_k"#, false),
            (#"\hat{\imath}+\widehat{\jmath}"#, true),
            (#"\hat{\mathrm{i}}+\widehat{\mathsf{j}}"#, false),
            (#"\begin{matrix}\hat{i}&\widehat{ij}\\j&\imath\end{matrix}"#, true),
            (#"\left(\hat{i}+\widehat{ij}\right)_j^2"#, false)
        ]
        let projector = OpenTypeSemanticProjector()
        for (source, requiresDotlessMap) in controls {
            for mode in [MathMode.inline, .display] {
                let document = try b25Compiled(source, mode: mode)
                let v5 = try b25ConserveTreeAndProjection(document, profile: .openTypeW25V5)
                XCTAssertEqual(v5.profile, .openTypeW25V5)
                XCTAssertEqual(v5.producer, OpenTypeW26DotlessContract.projectionProducer)
                XCTAssertEqual(v5.producer, "W26.B.OpenType.dotless.v1")
                XCTAssertEqual(v5.semanticMap, try OpenTypeW26DotlessContract.logicalMapIdentity)
                XCTAssertNotEqual(v5.semanticMap, try OpenTypeW25Contract.logicalMapIdentity)
                XCTAssertTrue(v5.atoms.allSatisfy { $0.selection == v5.semanticMap })
                XCTAssertTrue(v5.delimiters.allSatisfy { $0.selection == v5.semanticMap })
                let v5Bytes = try InspectionEncoding.encode(v5)
                XCTAssertEqual(try InspectionEncoding.encode(projector.project(document, profile: .openTypeW25V5)), v5Bytes)
                if requiresDotlessMap {
                    let aliases = document.draft.nodes.filter {
                        guard case .atom(_, .identifier, .ordinary, .italic) = $0.kind else { return false }
                        return $0.origin.expansions.contains { $0.pinnedDefinition?.recipe == .dualOutputDotless }
                    }
                    XCTAssertFalse(aliases.isEmpty)
                    for alias in aliases {
                        let atom = try XCTUnwrap(v5.atoms.first { $0.nodeID == alias.id })
                        let core = try XCTUnwrap(alias.coreText)
                        XCTAssertTrue(core == "\u{0131}" || core == "\u{0237}")
                        XCTAssertEqual(atom.scalars, core == "\u{0131}" ? [0x1D6A4] : [0x1D6A5])
                        XCTAssertEqual(atom.variant, .italic)
                    }
                    // Separate W26FrozenDotlessProfileTests retain all old
                    // refusals; no negative replaces any v5 positive above.
                    continue
                }
                let v1 = try b25ConserveTreeAndProjection(document, profile: .openTypeW25)
                let v2 = try b25ConserveTreeAndProjection(document, profile: .openTypeW25V2)
                let v1Bytes = try InspectionEncoding.encode(v1)
                let v2Bytes = try InspectionEncoding.encode(v2)
                let v3 = try b25ConserveTreeAndProjection(document, profile: .openTypeW25V3)
                let v4 = try b25ConserveTreeAndProjection(document, profile: .openTypeW25V4)
                XCTAssertEqual(v3.profile, .openTypeW25V3)
                XCTAssertEqual(v3.producer, OpenTypeW26AccentContract.projectionProducer)
                XCTAssertEqual(v3.producer, "W26.B.OpenType.accents.v1")
                for old in [v1, v2, v4] {
                    XCTAssertEqual(v3.document, old.document)
                    XCTAssertEqual(v3.semanticMap, old.semanticMap)
                    XCTAssertEqual(v3.atoms, old.atoms)
                    XCTAssertEqual(v3.delimiters, old.delimiters)
                }
                // The map selections intentionally differ. Compare retained
                // semantic payload field-by-field, never erase that identity.
                XCTAssertEqual(v5.document, v3.document)
                XCTAssertEqual(v5.atoms.map(\.nodeID), v3.atoms.map(\.nodeID))
                XCTAssertEqual(v5.atoms.map(\.scalars), v3.atoms.map(\.scalars))
                XCTAssertEqual(v5.atoms.map(\.atomClass), v3.atoms.map(\.atomClass))
                XCTAssertEqual(v5.atoms.map(\.variant), v3.atoms.map(\.variant))
                XCTAssertEqual(v5.delimiters.map(\.nodeID), v3.delimiters.map(\.nodeID))
                XCTAssertEqual(v5.delimiters.map(\.logicalScalar), v3.delimiters.map(\.logicalScalar))
                XCTAssertEqual(v5.delimiters.map(\.intent), v3.delimiters.map(\.intent))
                XCTAssertEqual(try InspectionEncoding.encode(projector.project(document, profile: .openTypeW25)), v1Bytes)
                XCTAssertEqual(try InspectionEncoding.encode(projector.project(document, profile: .openTypeW25V2)), v2Bytes)
                for old in [v3, v4] {
                    XCTAssertEqual(try InspectionEncoding.encode(projector.project(document, profile: old.profile)),
                        try InspectionEncoding.encode(old))
                }
            }
        }
    }

    func testV5KeepsDottedDotlessCompositeUnderAndScriptOwners() throws {
        let source = #"\hat{i}_j^2+\hat{\imath}+\widehat{ij}+\underline{j}"#
        for mode in [MathMode.inline, .display] {
            let document = try b25Compiled(source, mode: mode)
            let before = try InspectionEncoding.encode(document)
            let projection = try b25ConserveTreeAndProjection(document, profile: .openTypeW25V5)
            let logical = projection.atoms.flatMap(\.scalars)
            XCTAssertTrue(logical.contains(0x1D456)) // mathematical italic dotted i
            XCTAssertTrue(logical.contains(0x1D457)) // mathematical italic dotted j
            XCTAssertTrue(logical.contains(0x1D6A4)) // explicit logical dotless i
            let decorations = document.draft.nodes.compactMap(\.decorationIntent)
            XCTAssertEqual(decorations.count, 4)
            XCTAssertEqual(decorations.filter { $0.kind == .hat }.map(\.nucleus), [.character, .character])
            XCTAssertEqual(decorations.first { $0.kind == .widehat }?.nucleus, .composite)
            XCTAssertEqual(decorations.first { $0.kind == .underline }?.kind.placement, .below)
            let byID = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
            let script = try XCTUnwrap(document.draft.nodes.first {
                if case .scripts = $0.kind { return true }; return false
            })
            guard case .scripts(let base, let lower, let upper, .side) = script.kind else {
                return XCTFail("Scripts must retain the original accent base")
            }
            XCTAssertNotNil(lower)
            XCTAssertNotNil(upper)
            XCTAssertEqual(byID[base]?.decorationIntent?.kind, .hat)
            for node in document.draft.nodes {
                try document.draft.sources.validate(node.origin)
                if node.decorationIntent != nil {
                    XCTAssertFalse(projection.atoms.contains { $0.nodeID == node.id })
                }
            }
            XCTAssertEqual(try InspectionEncoding.encode(projection.document), before)
        }
    }

    func testV3RejectsMixedProducerWiresForgedMeaningAndRecordOrder() throws {
        let document = try b25Compiled(#"\hat{i}+j"#)
        let projector = OpenTypeSemanticProjector()
        let selected = try projector.project(document, profile: .openTypeW25V3)
        let selectedWire = try XCTUnwrap(JSONSerialization.jsonObject(
            with: InspectionEncoding.encode(selected)) as? [String: Any])
        for oldProfile in [LayoutProfile.openTypeW25, .openTypeW25V2] {
            var wrongProfile = selectedWire
            wrongProfile["profile"] = oldProfile.rawValue
            XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                from: JSONSerialization.data(withJSONObject: wrongProfile)))
            var wrongProducer = selectedWire
            wrongProducer["producer"] = try OpenTypeMathContract.projectionProducer(for: oldProfile)
            XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                from: JSONSerialization.data(withJSONObject: wrongProducer)))
            let old = try projector.project(document, profile: oldProfile)
            var relabeledOld = try XCTUnwrap(JSONSerialization.jsonObject(
                with: InspectionEncoding.encode(old)) as? [String: Any])
            relabeledOld["profile"] = LayoutProfile.openTypeW25V3.rawValue
            XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                from: JSONSerialization.data(withJSONObject: relabeledOld)))
        }

        // Both i and j are admitted logical scalars: DTO shape validation alone
        // cannot authenticate replacing the original i with a valid different j.
        let original = try XCTUnwrap(selected.atoms.first { $0.scalars == [0x1D456] })
        let changed = try OpenTypeSemanticAtom(nodeID: original.nodeID, scalars: [0x1D457],
            atomClass: original.atomClass, variant: original.variant, selection: selected.semanticMap)
        let forged = try OpenTypeSemanticProjection(document: document, semanticMap: selected.semanticMap,
            producer: selected.producer, atoms: selected.atoms.map { $0.nodeID == original.nodeID ? changed : $0 },
            profile: selected.profile, delimiters: selected.delimiters)
        XCTAssertThrowsError(try projector.validate(forged)) { error in
            XCTAssertEqual((error as? OpenTypeProjectionFailure)?.code, .resourceMismatch)
        }
        // Model construction already rejects the unchanged malformed order.
        XCTAssertThrowsError(try OpenTypeSemanticProjection(document: document, semanticMap: selected.semanticMap,
            producer: selected.producer, atoms: Array(selected.atoms.reversed()),
            profile: selected.profile, delimiters: selected.delimiters))
        var reorderedWire = selectedWire
        reorderedWire["atoms"] = Array(try XCTUnwrap(selectedWire["atoms"] as? [Any]).reversed())
        XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
            from: JSONSerialization.data(withJSONObject: reorderedWire)))
    }

    func testV3DoesNotExpandSourceGrammarAndRecoversOnSameCompiler() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        let request = try b25Request(#"\hat{i}_j^2"#)
        let normal = try compiler.compile(request)
        guard case .compiled(let document) = normal else { return XCTFail("Expected normal source") }
        let sourceBytes = try InspectionEncoding.encode(normal)
        let projector = OpenTypeSemanticProjector()
        let projectionBytes = try InspectionEncoding.encode(projector.project(document, profile: .openTypeW25V3))
        let negatives: [(String, Diagnostic.Code)] = [
            (#"\text{a b}"#, .unsupportedFeature),
            (#"\def\a{i}\hat{\a}"#, .unsupportedFeature),
            (#"\hat{"#, .invalidSyntax)
        ]
        for (source, code) in negatives {
            guard case .rejected(let diagnostics) = try compiler.compile(b25Request(source)) else {
                XCTFail("Physical context must not activate new source syntax"); continue
            }
            XCTAssertEqual(diagnostics.first?.code, code)
            let recovered = try compiler.compile(request)
            XCTAssertEqual(try InspectionEncoding.encode(recovered), sourceBytes)
            guard case .compiled(let recoveredDocument) = recovered else { return XCTFail("Missing recovery") }
            XCTAssertEqual(try InspectionEncoding.encode(projector.project(recoveredDocument,
                profile: .openTypeW25V3)), projectionBytes)
        }
    }
}
