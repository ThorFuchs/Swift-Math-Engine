import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathNotation
import SwiftMathTeX

// Logical source/projection contracts only. No layout, font, Core or native oracle.
func b25Request(_ text: String, mode: MathMode = .display,
                budgets: EngineBudgets = .init(), id: String = "B.W25.structure") throws -> CompileRequest {
    let registry = try RegistrySnapshot.w24EverydaySource()
    return try .init(sources: .init(primary: .init(key: .init(documentID: id, revision: 1),
        text: text, profile: W24Contract.sourceProfile)), registry: registry.identity, mode: mode, budgets: budgets)
}

func b25Compiled(_ text: String, mode: MathMode = .display) throws -> ValidatedNotationDocument {
    let compiler = TeXCompiler(registry: try .w24EverydaySource())
    let outcome = try compiler.compile(b25Request(text, mode: mode))
    guard case .compiled(let document) = outcome else {
        throw ContractError.invalid("Expected selected structural source: "
            + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self))
    }
    return document
}

func b25ConserveTreeAndProjection(_ document: ValidatedNotationDocument,
                                 profile: LayoutProfile = .openTypeW25) throws -> OpenTypeSemanticProjection {
    let before = try InspectionEncoding.encode(document)
    let byID = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
    var pending = [document.draft.root], seen = Set<NodeID>()
    while let id = pending.popLast() {
        XCTAssertTrue(seen.insert(id).inserted, "Duplicate original owner")
        let node = try XCTUnwrap(byID[id])
        for span in node.origin.spans { try document.draft.sources.primary.validate(span) }
        pending.append(contentsOf: node.kind.children)
    }
    XCTAssertEqual(seen.count, document.draft.nodes.count)
    let projection = try OpenTypeSemanticProjector().project(document, profile: profile)
    XCTAssertEqual(projection.document, document)
    XCTAssertEqual(try OpenTypeSemanticProjector().validate(projection), projection)
    let wire = try InspectionEncoding.encode(projection)
    let decoded = try JSONDecoder().decode(OpenTypeSemanticProjection.self, from: wire)
    XCTAssertEqual(try OpenTypeSemanticProjector().validate(decoded), projection)
    XCTAssertEqual(try InspectionEncoding.encode(decoded.document), before)
    return projection
}

final class W25StructuralSourceContractTests: XCTestCase {
    func testExplicitW25ProjectionRetainsW24MeaningAndRefusesCrossContextWires() throws {
        let source = #"\Bigl(\binom{n}{k}\Bigr)+\left.\widehat{ABC}\middle|x\right)+\begin{matrix}a&\hat{b}\end{matrix}"#
        for mode in [MathMode.inline, .display] {
            let document = try b25Compiled(source, mode: mode)
            let old = try b25ConserveTreeAndProjection(document, profile: .openTypeW24)
            let selected = try b25ConserveTreeAndProjection(document)
            XCTAssertEqual(selected.profile, .openTypeW25)
            XCTAssertEqual(selected.producer, OpenTypeW25Contract.projectionProducer)
            XCTAssertEqual(selected.semanticMap, try OpenTypeW25Contract.logicalMapIdentity)
            XCTAssertNotEqual(selected.semanticMap, old.semanticMap)
            XCTAssertEqual(old.producer, W24Contract.openTypeProjectionProducer)
            XCTAssertEqual(selected.document, old.document)
            XCTAssertEqual(selected.atoms.map(\.nodeID), old.atoms.map(\.nodeID))
            XCTAssertEqual(selected.atoms.map(\.scalars), old.atoms.map(\.scalars))
            XCTAssertEqual(selected.atoms.map(\.atomClass), old.atoms.map(\.atomClass))
            XCTAssertEqual(selected.atoms.map(\.variant), old.atoms.map(\.variant))
            XCTAssertEqual(selected.delimiters.map(\.nodeID), old.delimiters.map(\.nodeID))
            XCTAssertEqual(selected.delimiters.map(\.logicalScalar), old.delimiters.map(\.logicalScalar))
            XCTAssertEqual(selected.delimiters.map(\.intent), old.delimiters.map(\.intent))
            XCTAssertTrue(selected.atoms.allSatisfy { $0.selection == selected.semanticMap })
            XCTAssertTrue(selected.delimiters.allSatisfy { $0.selection == selected.semanticMap })
            // A new layout profile cannot relabel a frozen old projection wire.
            var oldWire = try XCTUnwrap(JSONSerialization.jsonObject(with: InspectionEncoding.encode(old)) as? [String: Any])
            oldWire["profile"] = LayoutProfile.openTypeW25.rawValue
            XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                from: JSONSerialization.data(withJSONObject: oldWire)))
            // A valid selected scalar still needs recomputation against the original node.
            let first = try XCTUnwrap(selected.atoms.first)
            let replacement: [UInt32] = first.scalars == [0x31] ? [0x32] : [0x31]
            var changed = selected.atoms
            changed[0] = try .init(nodeID: first.nodeID, scalars: replacement,
                atomClass: first.atomClass, variant: first.variant, selection: selected.semanticMap)
            let forged = try OpenTypeSemanticProjection(document: document, semanticMap: selected.semanticMap,
                producer: selected.producer, atoms: changed, profile: .openTypeW25, delimiters: selected.delimiters)
            XCTAssertThrowsError(try OpenTypeSemanticProjector().validate(forged)) { error in
                XCTAssertEqual((error as? OpenTypeProjectionFailure)?.code, .resourceMismatch)
            }
        }
        let registry = try RegistrySnapshot.w23CommonSource()
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "B25.foreign", revision: 1),
            text: "x", profile: W23Contract.sourceProfile)), registry: registry.identity, mode: .display)
        guard case .compiled(let foreign) = try TeXCompiler(registry: registry).compile(request) else {
            return XCTFail("Missing independent W23 source control")
        }
        XCTAssertThrowsError(try OpenTypeSemanticProjector().project(foreign, profile: .openTypeW25)) { error in
            XCTAssertEqual((error as? OpenTypeProjectionFailure)?.code, .resourceMismatch)
        }
    }

    func testFixedSizesAndClassesRemainOriginalEndpointRecords() throws {
        let text = #"\bigl(x\bigr)+\Bigl(x\Bigr)+\biggl(x\biggr)+\Biggl(x\Biggr)"#
        for mode in [MathMode.inline, .display] {
            let document = try b25Compiled(text, mode: mode)
            let projection = try b25ConserveTreeAndProjection(document)
            XCTAssertEqual(projection.delimiters.count, 8)
            var sizes: [Int] = []
            for endpoint in projection.delimiters {
                guard case .fixed(let command, let size) = endpoint.intent.size else {
                    return XCTFail("Fixed delimiter was retagged automatic")
                }
                sizes.append(size)
                XCTAssertEqual(endpoint.intent.side, .fixed)
                XCTAssertEqual(endpoint.intent.nullPolicy, .zero)
                XCTAssertTrue([AtomClass.open, .close].contains(endpoint.intent.atomClass))
                let node = try XCTUnwrap(document.draft.nodes.first { $0.id == endpoint.nodeID })
                XCTAssertEqual(node.delimiterIntent, endpoint.intent)
                let source = try document.draft.sources.primary.slice(XCTUnwrap(node.origin.spans.first))
                XCTAssertTrue(source.hasPrefix(command))
            }
            XCTAssertEqual(sizes.sorted(), [1, 1, 2, 2, 3, 3, 4, 4])
            XCTAssertEqual(document.draft.sources.primary.text, text)
        }
        let classes = try b25Compiled(#"\big(x\big)+\bigm|+\big."#)
        let projected = try b25ConserveTreeAndProjection(classes)
        XCTAssertEqual(projected.delimiters.count, 4)
        XCTAssertEqual(projected.delimiters.map { $0.intent.atomClass }, [.ordinary, .ordinary, .relation, .ordinary])
        XCTAssertTrue(projected.delimiters.allSatisfy { $0.intent.side == .fixed && $0.intent.nullPolicy == .zero })
        XCTAssertNil(projected.delimiters.last?.logicalScalar)
    }

    func testMiddleNearestFenceParticipationAndNullMeaningSurviveProjection() throws {
        let text = #"\left(\left[a\middle|b\right]\middle|c\right)+\left.\frac{a}{b}\right|_0^1"#
        let document = try b25Compiled(text)
        let projection = try b25ConserveTreeAndProjection(document)
        let byID = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
        var pending: [(NodeID, NodeID?)] = [(document.draft.root, nil)], middleOwners = Set<NodeID>()
        while let (id, inheritedFence) = pending.popLast() {
            let node = try XCTUnwrap(byID[id])
            if let intent = node.delimiterIntent, intent.side == .middle {
                guard case .automatic(let owner, let exposed) = intent.size else {
                    return XCTFail("Middle lost its actual fence association")
                }
                XCTAssertEqual(owner, inheritedFence)
                XCTAssertTrue(exposed)
                middleOwners.insert(owner)
            }
            let nearest = node.fenceIntent == nil ? inheritedFence : node.id
            if let fence = node.fenceIntent {
                XCTAssertEqual(node.kind.children, [fence.left, fence.body, fence.right])
            }
            pending.append(contentsOf: node.kind.children.map { ($0, nearest) })
        }
        XCTAssertEqual(middleOwners.count, 2)
        let nulls = projection.delimiters.filter { $0.logicalScalar == nil }
        XCTAssertEqual(nulls.count, 1)
        XCTAssertEqual(nulls.first?.intent.nullPolicy, .texNullSpace)
        let grouped = try b25Compiled(#"\left(a{\middle|}b\right)"#)
        let middle = try XCTUnwrap(grouped.draft.nodes.first { $0.delimiterIntent?.side == .middle })
        let groupedIntent = try XCTUnwrap(middle.delimiterIntent)
        guard case .automatic(_, let exposed) = groupedIntent.size else {
            return XCTFail("Grouped middle lost original ownership")
        }
        XCTAssertFalse(exposed) // Pinned ordinary group hides sizing participation.
        _ = try b25ConserveTreeAndProjection(grouped)
    }

    func testBarlessFractionsKeepChildrenDelimitersAndFullStyleIntent() throws {
        for (source, style) in [(#"\binom{n}{k}"#, FeatureFractionStyle.inherited),
                                (#"\dbinom{n}{k}"#, .display), (#"\tbinom{n}{k}"#, .text)] {
            for mode in [MathMode.inline, .display] {
                let document = try b25Compiled(source, mode: mode)
                _ = try b25ConserveTreeAndProjection(document)
                let node = try XCTUnwrap(document.draft.nodes.first { $0.generalizedFractionIntent != nil })
                let intent = try XCTUnwrap(node.generalizedFractionIntent)
                XCTAssertEqual(intent.style, style)
                XCTAssertEqual(intent.thickness, .none)
                XCTAssertNotNil(intent.leftDelimiterID); XCTAssertNotNil(intent.rightDelimiterID)
                guard case .fraction(let numerator, let denominator, let legacy, let bar) = node.kind else {
                    return XCTFail("Binomial was flattened")
                }
                XCTAssertNotEqual(numerator, denominator)
                XCTAssertEqual(legacy, style.legacyStyle); XCTAssertFalse(bar)
            }
        }
        for (selector, style) in [("", FeatureFractionStyle.inherited), ("0", .display),
                                   ("1", .text), ("2", .script), ("3", .scriptScript)] {
            let source = #"\genfrac{(}{)}{0pt}{"# + selector + "}{a}{b}"
            let document = try b25Compiled(source)
            _ = try b25ConserveTreeAndProjection(document)
            let node = try XCTUnwrap(document.draft.nodes.first { $0.generalizedFractionIntent?.command == .genfrac })
            let intent = try XCTUnwrap(node.generalizedFractionIntent)
            XCTAssertEqual(intent.style, style)
            XCTAssertEqual(intent.thickness, .explicit(.init(value: 0, unit: .pt)))
            let provenance = try XCTUnwrap(intent.provenance)
            XCTAssertEqual(provenance.arguments.map(\.role), [.leftDelimiter, .rightDelimiter, .thickness, .style, .numerator, .denominator])
            XCTAssertEqual(try document.draft.sources.primary.slice(provenance.command), #"\genfrac"#)
            guard case .fraction(_, _, let legacy, let bar) = node.kind else { return XCTFail("Missing real fraction") }
            XCTAssertEqual(legacy, style.legacyStyle); XCTAssertFalse(bar)
        }
        _ = try b25ConserveTreeAndProjection(b25Compiled(#"\frac{\binom{}{k}}{\binom{n}{}}"#))
    }

    func testAccentOwnerAttachmentCardinalityAndAuthoredStyleAreRetained() throws {
        for mode in [MathMode.inline, .display] {
            let text = #"{\scriptstyle\widehat{ABC}_i^2}+\hat{\hat{x}}+\overlinesegment{\frac{a}{b}}+\underlinesegment{AB}"#
            let document = try b25Compiled(text, mode: mode)
            let projection = try b25ConserveTreeAndProjection(document)
            let decorated = document.draft.nodes.filter { $0.decorationIntent != nil }
            XCTAssertEqual(decorated.count, 5)
            let wide = try XCTUnwrap(decorated.first { $0.decorationIntent?.kind == .widehat })
            XCTAssertEqual(wide.decorationIntent?.wideSourceItems, 3)
            XCTAssertEqual(wide.decorationIntent?.nucleus, .composite)
            XCTAssertTrue(document.draft.nodes.contains { node in
                if case .scripts(let base, let lower, let upper, .side) = node.kind {
                    return base == wide.id && lower != nil && upper != nil
                }
                return false
            })
            XCTAssertTrue(document.draft.nodes.contains { $0.mathStyle == .script })
            for node in decorated {
                XCTAssertEqual(node.kind.children.count, 1)
                XCTAssertFalse(projection.atoms.contains { $0.nodeID == node.id })
                let intent = try XCTUnwrap(node.decorationIntent)
                XCTAssertEqual(node.origin.recipeID, FeatureContract.decorationRecipeID(intent.kind))
                let source = try document.draft.sources.primary.slice(XCTUnwrap(node.origin.spans.first))
                XCTAssertTrue(source.hasPrefix(intent.kind.command))
            }
        }
    }

    func testTablesKeepRectangularCellsStyleGapsAndDisplayOnlyProvenance() throws {
        let matrix = try b25Compiled(#"\mathbf{\begin{pmatrix}\frac{a}{b}&\sqrt{x}\\\binom{n}{k}&\hat{y}\end{pmatrix}}"#)
        _ = try b25ConserveTreeAndProjection(matrix)
        let node = try XCTUnwrap(matrix.draft.nodes.first { if case .table = $0.kind { return true }; return false })
        guard case .table(let rows, let intent) = node.kind else { return XCTFail("Table was flattened") }
        XCTAssertEqual(rows.count, 2); XCTAssertTrue(rows.allSatisfy { $0.count == 2 })
        XCTAssertEqual(Set(rows.flatMap { $0 }).count, 4)
        XCTAssertEqual(intent.columnAlignments, [.center, .center])
        XCTAssertEqual(intent.cellStyle, .text); XCTAssertTrue(intent.resetsCellFont)
        for environment in ["aligned", "align*"] {
            let text = "\\begin{" + environment + #"}a&=b\\[1pt]c&=d\end{"# + environment + "}"
            let document = try b25Compiled(text)
            _ = try b25ConserveTreeAndProjection(document)
            let table = try XCTUnwrap(document.draft.nodes.first { if case .table = $0.kind { return true }; return false })
            guard case .table(_, let config) = table.kind else { return XCTFail("Missing alignment table") }
            XCTAssertEqual(config.columnAlignments, [.right, .left])
            XCTAssertEqual(config.cellStyle, .display); XCTAssertTrue(config.ignoredDisplayBreaks.isEmpty)
            let distance = try XCTUnwrap(config.authoring?.rowDistances.first)
            XCTAssertEqual(distance.row, 0); XCTAssertEqual(distance.length, .init(value: 1, unit: .pt))
            XCTAssertEqual(try document.draft.sources.primary.slice(XCTUnwrap(distance.origin.spans.first)), #"\\[1pt]"#)
            XCTAssertEqual(config.displayProvenance != nil, environment == "align*")
        }
    }

    func testStructuralFailuresAndProjectionForgeryKeepFreshPerCallState() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        let normal = try b25Request(#"\binom{n}{k}+\hat{x}"#)
        let normalOutcome = try compiler.compile(normal)
        guard case .compiled(let document) = normalOutcome else { return XCTFail("Missing structural recovery control") }
        let before = try InspectionEncoding.encode(normalOutcome)
        for (source, mode, code) in [(#"\binom{n}"#, MathMode.display, Diagnostic.Code.invalidSyntax),
                                    (#"\middle|x"#, .display, .invalidSyntax),
                                    (#"\begin{align*}a&=b\end{align*}"#, .inline, .invalidSyntax),
                                    (#"\mathit{\lim}\limits_i"#, .display, .invalidSyntax),
                                    (#"\text{hello}"#, .display, .unsupportedFeature)] {
            guard case .rejected(let diagnostics) = try compiler.compile(b25Request(source, mode: mode)) else {
                XCTFail("Expected a distinct structural source refusal"); continue
            }
            XCTAssertEqual(diagnostics.first?.code, code)
            XCTAssertEqual(try InspectionEncoding.encode(compiler.compile(normal)), before)
        }
        let deep = String(repeating: #"\hat{"#, count: 16) + "x" + String(repeating: "}", count: 16)
        guard case .rejected(let exhausted) = try compiler.compile(b25Request(deep, budgets: .init(depth: 4))) else {
            return XCTFail("Nested structure escaped the unchanged source depth budget")
        }
        XCTAssertEqual(exhausted.first?.code, .resourceExhausted)
        XCTAssertEqual(try InspectionEncoding.encode(compiler.compile(normal)), before)
        let projection = try b25ConserveTreeAndProjection(document)
        var reordered = projection.atoms; reordered.reverse()
        do {
            let forged = try OpenTypeSemanticProjection(document: document, semanticMap: projection.semanticMap,
                producer: projection.producer, atoms: reordered, profile: projection.profile, delimiters: projection.delimiters)
            _ = try OpenTypeSemanticProjector().validate(forged)
            XCTFail("Reordered structural projection survived original-tree validation")
        } catch is ContractError {
            // Public construction may refuse before semantic recomputation.
        } catch let failure as OpenTypeProjectionFailure {
            XCTAssertEqual(failure.code, .resourceMismatch)
        }
        XCTAssertEqual(try InspectionEncoding.encode(compiler.compile(normal)), before)
    }
}
