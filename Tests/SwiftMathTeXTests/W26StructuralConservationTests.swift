import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathNotation
import SwiftMathTeX

/// Logical source contracts at the unchanged admitted source context.
/// Native rule geometry, trailing-gap policy and script anchors are C evidence.
final class W26StructuralConservationTests: XCTestCase {
    func testExplicitV2PreservesV1TreeAndWireAndRejectsMixedProducer() throws {
        let source = #"\left(\begin{array}{|l:r|}\hline a&b\\[-1pt]\hat{x}&\binom{n}{k}\\[2pt]\hline\end{array}\middle|\widehat{AB}\right)_i^2"#
        for mode in [MathMode.inline, .display] {
            let document = try b25Compiled(source, mode: mode)
            let old = try b25ConserveTreeAndProjection(document, profile: .openTypeW25)
            let oldBytes = try InspectionEncoding.encode(old)
            let selected = try b25ConserveTreeAndProjection(document, profile: .openTypeW25V2)
            XCTAssertEqual(selected.profile, .openTypeW25V2)
            XCTAssertEqual(selected.producer, OpenTypeW26Contract.projectionProducer)
            XCTAssertEqual(old.producer, OpenTypeW25Contract.projectionProducer)
            XCTAssertEqual(selected.document, old.document)
            XCTAssertEqual(selected.semanticMap, old.semanticMap)
            XCTAssertEqual(selected.atoms, old.atoms)
            XCTAssertEqual(selected.delimiters, old.delimiters)
            XCTAssertEqual(try InspectionEncoding.encode(OpenTypeSemanticProjector().project(document, profile: .openTypeW25)), oldBytes)
            var oldWire = try XCTUnwrap(JSONSerialization.jsonObject(with: oldBytes) as? [String: Any])
            oldWire["profile"] = LayoutProfile.openTypeW25V2.rawValue
            XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                from: JSONSerialization.data(withJSONObject: oldWire)))
            var newWire = try XCTUnwrap(JSONSerialization.jsonObject(with: InspectionEncoding.encode(selected)) as? [String: Any])
            newWire["profile"] = LayoutProfile.openTypeW25.rawValue
            XCTAssertThrowsError(try JSONDecoder().decode(OpenTypeSemanticProjection.self,
                from: JSONSerialization.data(withJSONObject: newWire)))
        }
    }

    func testRulesAndSignedTrailingDistancesKeepOriginalTableMetadata() throws {
        let source = #"{\scriptstyle\begin{array}{|l:r|}\hline a&b\\[-1pt]\hdashline c&d\\[2pt]\hline\end{array}}"#
        for mode in [MathMode.inline, .display] {
            let document = try b25Compiled(source, mode: mode)
            _ = try b25ConserveTreeAndProjection(document)
            let table = try XCTUnwrap(document.draft.nodes.first { if case .table = $0.kind { return true }; return false })
            guard case .table(let rows, let intent) = table.kind else { return XCTFail("Missing original table") }
            XCTAssertEqual(rows.count, 2)
            XCTAssertTrue(rows.allSatisfy { $0.count == 2 })
            XCTAssertEqual(intent.columnAlignments, [.left, .right])
            XCTAssertEqual(intent.cellStyle, .text)
            XCTAssertTrue(intent.resetsCellFont)
            XCTAssertTrue(document.draft.nodes.contains { $0.mathStyle == .script })
            let authoring = try XCTUnwrap(intent.authoring)
            XCTAssertEqual(authoring.verticalRules.map(\.boundary), [0, 1, 2])
            XCTAssertEqual(authoring.verticalRules.map(\.style), [.solid, .dashed, .solid])
            XCTAssertEqual(authoring.horizontalRules.map(\.boundary), [0, 1, 2])
            XCTAssertEqual(authoring.horizontalRules.map(\.style), [.solid, .dashed, .solid])
            XCTAssertEqual(authoring.rowDistances.map(\.row), [0, 1])
            XCTAssertEqual(authoring.rowDistances.map(\.length), [.init(value: -1, unit: .pt), .init(value: 2, unit: .pt)])
            let gaps = try authoring.rowDistances.map { try document.draft.sources.primary.slice(XCTUnwrap($0.origin.spans.first)) }
            XCTAssertEqual(gaps, [#"\\[-1pt]"#, #"\\[2pt]"#])
            for rule in authoring.horizontalRules + authoring.verticalRules {
                try document.draft.sources.validate(rule.origin)
            }
        }
        // A negative last-row distance is logical authoring, not an outer-frame
        // geometry assertion or permission to remove the actual table width.
        let trailing = try b25Compiled(#"\begin{matrix}a\\[-1pt]\end{matrix}"#)
        _ = try b25ConserveTreeAndProjection(trailing)
        let table = try XCTUnwrap(trailing.draft.nodes.first { if case .table = $0.kind { return true }; return false })
        guard case .table(let rows, let intent) = table.kind else { return XCTFail("Missing trailing-gap table") }
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(intent.authoring?.rowDistances.map(\.row), [0])
        XCTAssertEqual(intent.authoring?.rowDistances.first?.length, TableLength(value: -1, unit: .pt))
    }

    func testAccentScriptControlsRetainCharacterCompositeAndWrappedOwners() throws {
        let controls: [(String, Int, DecorationNucleus?)] = [
            (#"x_i^2"#, 0, nil), (#"\hat{x}_i^2"#, 1, .character),
            (#"\widehat{x}_i^2"#, 1, .character), (#"\widehat{AB}_i^2"#, 1, .composite),
            (#"\hat{\hat{x}}^2"#, 2, .composite),
            (#"\hat{\mathbf{x}}_i^2"#, 1, .character),
            (#"\hat{{\scriptstyle x}}_i^2"#, 1, .composite)]
        for (source, count, nucleus) in controls {
            for mode in [MathMode.inline, .display] {
                let document = try b25Compiled(source, mode: mode)
                let projection = try b25ConserveTreeAndProjection(document)
                let byID = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
                let decorated = document.draft.nodes.filter { $0.decorationIntent != nil }
                XCTAssertEqual(decorated.count, count)
                let script = try XCTUnwrap(document.draft.nodes.first { if case .scripts = $0.kind { return true }; return false })
                guard case .scripts(let base, let lower, let upper, _) = script.kind else { return XCTFail("Missing real scripts") }
                XCTAssertNotNil(upper)
                if source != #"\hat{\hat{x}}^2"# { XCTAssertNotNil(lower) }
                let owner = try XCTUnwrap(byID[base])
                XCTAssertEqual(owner.decorationIntent?.nucleus, nucleus)
                if count > 0 { XCTAssertTrue(decorated.contains { $0.id == owner.id }) }
                for decoration in decorated {
                    XCTAssertEqual(decoration.kind.children.count, 1)
                    XCTAssertFalse(projection.atoms.contains { $0.nodeID == decoration.id })
                    try document.draft.sources.validate(decoration.origin)
                }
            }
        }
    }

    func testMalformedAndUnadmittedSourceKeepsExactRefusalsAndFreshCompilerState() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        let normal = try b25Request(#"\hat{x}_i^2+\begin{matrix}a&b\end{matrix}"#)
        let normalOutcome = try compiler.compile(normal)
        guard case .compiled = normalOutcome else { return XCTFail("Missing actual normal source recovery control") }
        let baseline = try InspectionEncoding.encode(normalOutcome)
        let negatives: [(String, MathMode, Diagnostic.Code)] = [
            (#"\begin{array}{|||||||||c}x\end{array}"#, .display, .resourceExhausted),
            (#"\begin{matrix}a\\[xpt]b\end{matrix}"#, .display, .invalidSyntax),
            (#"\begin{align*}a&=b\\[1pt]c&=d\end{align*}"#, .inline, .invalidSyntax),
            (#"\text{a b}"#, .display, .unsupportedFeature),
            (#"\def\a{x}\a"#, .display, .unsupportedFeature)]
        for (source, mode, code) in negatives {
            guard case .rejected(let diagnostics) = try compiler.compile(b25Request(source, mode: mode)) else {
                XCTFail("Expected a separate source refusal"); continue
            }
            XCTAssertEqual(diagnostics.first?.code, code)
            XCTAssertEqual(try InspectionEncoding.encode(compiler.compile(normal)), baseline)
        }
    }
}
