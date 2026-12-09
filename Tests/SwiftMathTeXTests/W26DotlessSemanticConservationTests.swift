import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathNotation
import SwiftMathTeX

/// Explicit v5 logical positives. These are not preparation/layout/draw/Core
/// results; the original three native-positive failures remain historical facts.
final class W26DotlessSemanticConservationTests: XCTestCase {
    func testV5RetainsEveryOriginalDotlessRequestAndExactAliasMeaning() throws {
        let requests: [(source: String, aliases: Int)] = [
            (#"i+j+\imath+\jmath"#, 2),
            (#"\hat{\imath}+\widehat{\jmath}"#, 2),
            (#"\begin{matrix}\hat{i}&\widehat{ij}\\j&\imath\end{matrix}"#, 1),
            (#"\hat{i}_j^2+\hat{\imath}+\widehat{ij}+\underline{j}"#, 1),
            (#"{\hat{\imath}}"#, 1) // Additional unchanged C witness.
        ]
        for (source, aliasCount) in requests {
            for mode in [MathMode.inline, .display] {
                let document = try b25Compiled(source, mode: mode)
                let before = try InspectionEncoding.encode(document)
                let projection = try b25ConserveTreeAndProjection(document, profile: .openTypeW25V5)
                XCTAssertEqual(document.draft.sources.primary.text, source)
                XCTAssertEqual(document.draft.mode, mode)
                XCTAssertTrue(document.draft.sources.definitions.isEmpty)
                let aliases = document.draft.nodes.filter { $0.coreText == "\u{0131}" || $0.coreText == "\u{0237}" }
                XCTAssertEqual(aliases.count, aliasCount)
                for node in aliases {
                    guard case .atom(let physical, .identifier, .ordinary, .italic) = node.kind else {
                        XCTFail("Original alias must remain an ordinary italic identifier"); continue
                    }
                    let isI = node.coreText == "\u{0131}"
                    XCTAssertEqual(physical, isI ? "\u{E131}" : "\u{E237}")
                    XCTAssertEqual(node.compatibilityFace, .mathItalic)
                    XCTAssertNil(node.fontRecipe)
                    let expansion = try XCTUnwrap(node.origin.expansions.first { $0.pinnedDefinition?.recipe == .dualOutputDotless })
                    let definition = try XCTUnwrap(expansion.pinnedDefinition)
                    try definition.validate()
                    XCTAssertEqual(expansion.macroName, isI ? "\\imath" : "\\jmath")
                    XCTAssertEqual(try document.draft.sources.primary.slice(expansion.invocation), expansion.macroName)
                    XCTAssertNil(expansion.definition)
                    XCTAssertEqual(node.coreText, definition.coreText)
                    XCTAssertEqual(physical, definition.text)
                    let atom = try XCTUnwrap(projection.atoms.first { $0.nodeID == node.id })
                    XCTAssertEqual(atom.scalars, isI ? [0x1D6A4] : [0x1D6A5])
                    XCTAssertEqual(atom.variant, .italic)
                    XCTAssertEqual(atom.atomClass, .ordinary)
                    XCTAssertEqual(atom.selection, projection.semanticMap)
                }
                for node in document.draft.nodes {
                    try document.draft.sources.validate(node.origin)
                    if node.decorationIntent != nil {
                        XCTAssertFalse(projection.atoms.contains { $0.nodeID == node.id })
                    }
                }
                XCTAssertEqual(try InspectionEncoding.encode(document), before)
                XCTAssertEqual(try InspectionEncoding.encode(projection.document), before)
            }
        }
    }

    func testV5RejectsMixedContextsWrongMeaningAndOriginalRecordReordering() throws {
        let projector = OpenTypeSemanticProjector()
        let document = try b25Compiled(#"\left(\hat{\imath}+\jmath+i\right)_j^2"#)
        let selected = try projector.project(document, profile: .openTypeW25V5)
        let before = try InspectionEncoding.encode(document)
        let selectedWire = try XCTUnwrap(JSONSerialization.jsonObject(
            with: InspectionEncoding.encode(selected)) as? [String: Any])
        let compatible = try b25Compiled(#"\left(\hat{i}+j\right)_j^2"#)
        for oldProfile in [LayoutProfile.openTypeW25, .openTypeW25V2, .openTypeW25V3, .openTypeW25V4] {
            let old = try projector.project(compatible, profile: oldProfile)
            let oldMapWire = try JSONSerialization.jsonObject(with: InspectionEncoding.encode(old.semanticMap))
            for (key, value) in [("profile", oldProfile.rawValue as Any), ("producer", old.producer as Any), ("semanticMap", oldMapWire)] {
                var mixed = selectedWire
                mixed[key] = value
                XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                    from: JSONSerialization.data(withJSONObject: mixed)))
            }
            var mixedAtoms = selectedWire
            var atomWires = try XCTUnwrap(selectedWire["atoms"] as? [[String: Any]])
            XCTAssertFalse(atomWires.isEmpty)
            atomWires[0]["selection"] = oldMapWire
            mixedAtoms["atoms"] = atomWires
            XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                from: JSONSerialization.data(withJSONObject: mixedAtoms)))
            var mixedDelimiters = selectedWire
            var delimiterWires = try XCTUnwrap(selectedWire["delimiters"] as? [[String: Any]])
            XCTAssertEqual(delimiterWires.count, 2)
            delimiterWires[0]["selection"] = oldMapWire
            mixedDelimiters["delimiters"] = delimiterWires
            XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                from: JSONSerialization.data(withJSONObject: mixedDelimiters)))
            let oldWire = try XCTUnwrap(JSONSerialization.jsonObject(with: InspectionEncoding.encode(old)) as? [String: Any])
            for (key, value) in [("profile", LayoutProfile.openTypeW25V5.rawValue as Any),
                                 ("producer", selected.producer as Any),
                                 ("semanticMap", try JSONSerialization.jsonObject(with: InspectionEncoding.encode(selected.semanticMap)))] {
                var relabeledOld = oldWire
                relabeledOld[key] = value
                XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                    from: JSONSerialization.data(withJSONObject: relabeledOld)))
            }
        }
        for (meaning, forgeries) in [(UInt32(0x1D6A4), [UInt32(0x0131), 0x1D6A5]),
                                    (UInt32(0x1D6A5), [UInt32(0x0237), 0x1D6A4])] {
            let original = try XCTUnwrap(selected.atoms.first { $0.scalars == [meaning] })
            for forgedScalar in forgeries {
                // All replacement scalars are members of the real new map.
                // Shape/membership can succeed; semantic recomputation must fail.
                let changed = try OpenTypeSemanticAtom(nodeID: original.nodeID, scalars: [forgedScalar],
                    atomClass: original.atomClass, variant: original.variant, selection: selected.semanticMap)
                let forged = try OpenTypeSemanticProjection(document: document, semanticMap: selected.semanticMap,
                    producer: selected.producer, atoms: selected.atoms.map { $0.nodeID == original.nodeID ? changed : $0 },
                    profile: selected.profile, delimiters: selected.delimiters)
                XCTAssertThrowsError(try projector.validate(forged)) { error in
                    XCTAssertEqual((error as? OpenTypeProjectionFailure)?.code, .resourceMismatch)
                }
                let decodedForgery = try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                    from: InspectionEncoding.encode(forged))
                XCTAssertThrowsError(try projector.validate(decodedForgery))
            }
        }
        XCTAssertThrowsError(try OpenTypeSemanticProjection(document: document, semanticMap: selected.semanticMap,
            producer: selected.producer, atoms: Array(selected.atoms.reversed()),
            profile: selected.profile, delimiters: selected.delimiters))
        XCTAssertThrowsError(try OpenTypeSemanticProjection(document: document, semanticMap: selected.semanticMap,
            producer: selected.producer, atoms: selected.atoms,
            profile: selected.profile, delimiters: Array(selected.delimiters.reversed())))
        for key in ["atoms", "delimiters"] {
            var reordered = selectedWire
            reordered[key] = Array(try XCTUnwrap(selectedWire[key] as? [Any]).reversed())
            XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                from: JSONSerialization.data(withJSONObject: reordered)))
        }
        XCTAssertEqual(try InspectionEncoding.encode(document), before)
        XCTAssertEqual(try projector.validate(selected), selected)
    }

    func testV5DoesNotExpandSourceGrammarAndRecoversOnSameCompiler() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        let request = try b25Request(#"\hat{\imath}+\widehat{\jmath}"#)
        let normal = try compiler.compile(request)
        guard case .compiled(let document) = normal else { return XCTFail("Expected original selected source") }
        let sourceBytes = try InspectionEncoding.encode(normal)
        let projector = OpenTypeSemanticProjector()
        let projectionBytes = try InspectionEncoding.encode(projector.project(document, profile: .openTypeW25V5))
        let negatives: [(String, Diagnostic.Code)] = [
            (#"\text{a b}"#, .unsupportedFeature),
            (#"\def\a{i}\hat{\a}"#, .unsupportedFeature),
            (#"\hat{"#, .invalidSyntax)
        ]
        for (source, code) in negatives {
            guard case .rejected(let diagnostics) = try compiler.compile(b25Request(source)) else {
                XCTFail("Logical map selection must not activate source grammar"); continue
            }
            XCTAssertEqual(diagnostics.first?.code, code)
            let recovered = try compiler.compile(request)
            XCTAssertEqual(try InspectionEncoding.encode(recovered), sourceBytes)
            guard case .compiled(let recoveredDocument) = recovered else { return XCTFail("Missing recovery") }
            XCTAssertEqual(try InspectionEncoding.encode(projector.project(recoveredDocument,
                profile: .openTypeW25V5)), projectionBytes)
        }
    }
}
