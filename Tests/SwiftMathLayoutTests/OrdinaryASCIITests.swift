import Foundation
import CoreText
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFixtureKit
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

final class OrdinaryASCIITests: XCTestCase {
    private struct AuditEntry: Encodable {
        let context: String
        let expected: C05Support.Metric
        let actualTeXDepthHeightItalicSkewAdvance: [Double]
        let nativeGlyph: UInt16
        let nativeAdvancePoints: Double
        let nativeInkXYWHPoints: [Double]
        let fontUse: NativeFontUseEvidence
        let request: CompileRequest
        let compilation: CompilationAvailability
        let layout: LayoutResult
        let physicalThread: UInt64
    }
    private struct FocusEntry: Encodable {
        let context: String
        let control: C05Support.Focus
        let request: CompileRequest
        let compilation: CompilationAvailability
        let layout: LayoutResult
        let physicalThread: UInt64
    }

    func testAll62PinnedMetricsAndActualNativeGlyphsAt20And40PointsUnderBothContexts() throws {
        let reference = try C05Support.reference(), thread = try C04Support.thread()
        let owner = try KaTeXFontProvider(); defer { try? owner.close() }
        var rows: [AuditEntry] = []
        for (label, registry) in try C05Support.contexts() {
            for expected in reference.metrics {
                let face = try XCTUnwrap(KaTeXFace(rawValue: expected.face))
                let m = try XCTUnwrap(KaTeXMetrics.character(expected.scalar, face: face))
                XCTAssertEqual(m.depth, expected.depth); XCTAssertEqual(m.height, expected.height)
                XCTAssertEqual(m.italic, expected.italic); XCTAssertEqual(m.skew, expected.skew)
                XCTAssertEqual(m.advance, expected.advance)
                let prepared = try XCTUnwrap(owner.metrics.glyph(expected.scalar, face: face))
                for size in [20.0, 40.0] {
                    var actual = CGGlyph(0), nativeAdvance = CGSize.zero, nativeInk = CGRect.zero
                    let receipt = try owner.withVerifiedFont(face.fontID, pointSize: DrawingPoints(size)) { font in
                        var character = UniChar(expected.scalar)
                        XCTAssertTrue(CTFontGetGlyphsForCharacters(font, &character, &actual, 1))
                        XCTAssertEqual(actual, prepared.glyph.rawValue)
                        CTFontGetAdvancesForGlyphs(font, .horizontal, &actual, &nativeAdvance, 1)
                        nativeInk = CTFontGetBoundingRectsForGlyphs(font, .horizontal, &actual, nil, 1)
                        XCTAssertEqual(CTFontCopyPostScriptName(font) as String, "KaTeX_" + face.rawValue)
                    }
                    // Rounded TeX tuples and native hmtx values are different quantities.
                    XCTAssertEqual(nativeAdvance.width / size, expected.advance, accuracy: 0.0011)
                    XCTAssertEqual(nativeInk.minX, prepared.inkX * size, accuracy: 1e-9)
                    XCTAssertEqual(nativeInk.minY, prepared.inkY * size, accuracy: 1e-9)
                    XCTAssertEqual(nativeInk.width, prepared.inkWidth * size, accuracy: 1e-9)
                    XCTAssertEqual(nativeInk.height, prepared.inkHeight * size, accuracy: 1e-9)
                    let (request, compilation, notation) = try C04Support.compile(expected.input,
                        id: "C05.atom-" + String(expected.scalar), registry: registry)
                    let result = try C04Support.layout(notation, owner: owner, size: size)
                    let glyph = try C04Support.glyph(C04Support.atom(expected.input, in: notation), in: result)
                    XCTAssertEqual(glyph.font, face.fontID); XCTAssertEqual(glyph.glyphs[0].glyph.rawValue, actual)
                    XCTAssertEqual(glyph.pointSize.value, size)
                    XCTAssertEqual(result.displayList.metrics.advance.value, (expected.advance + expected.italic) * size, accuracy: 1e-10)
                    XCTAssertEqual(result.displayList.metrics.ascent.value, max(0, expected.height * size), accuracy: 1e-10)
                    XCTAssertEqual(result.displayList.metrics.descent.value, max(0, expected.depth * size), accuracy: 1e-10)
                    XCTAssertEqual(result.displayList.metrics.inkBounds.origin.x.value, nativeInk.minX, accuracy: 1e-9)
                    XCTAssertEqual(result.displayList.metrics.inkBounds.origin.y.value, nativeInk.minY, accuracy: 1e-9)
                    XCTAssertEqual(result.displayList.metrics.inkBounds.width.value, nativeInk.width, accuracy: 1e-9)
                    XCTAssertEqual(result.displayList.metrics.inkBounds.height.value, nativeInk.height, accuracy: 1e-9)
                    if ["Q", "f", "g", "p", "q"].contains(expected.input) {
                        XCTAssertGreaterThan(expected.depth, 0); XCTAssertLessThan(nativeInk.minY, 0)
                    }
                    XCTAssertEqual(try C04Support.thread(), thread)
                    rows.append(.init(context: label, expected: expected,
                        actualTeXDepthHeightItalicSkewAdvance: [m.depth, m.height, m.italic, m.skew, m.advance],
                        nativeGlyph: actual, nativeAdvancePoints: nativeAdvance.width,
                        nativeInkXYWHPoints: [nativeInk.minX, nativeInk.minY, nativeInk.width, nativeInk.height],
                        fontUse: .init(resource: receipt.resource, pointSize: receipt.pointSize, providerRevision: receipt.providerRevision),
                        request: request, compilation: compilation, layout: result, physicalThread: thread))
                }
            }
        }
        XCTAssertEqual(rows.count, 248) // 62 inputs × 2 explicit registries × 2 point sizes, one XCTest.
        try owner.close(); XCTAssertEqual(try C04Support.thread(), thread)
        try C05Support.write(rows, named: "all62-audit.json")
    }

    func testFocusedUppercaseDescenderScriptsAndScaleAgainstIndependentPinnedReference() throws {
        let reference = try C05Support.reference(), thread = try C04Support.thread()
        let owner = try KaTeXFontProvider(); defer { try? owner.close() }
        var rows: [FocusEntry] = [], candidate: [String: LayoutResult] = [:]
        for (label, registry) in try C05Support.contexts() {
            for control in reference.focus {
                let (request, compilation, notation) = try C04Support.compile(control.source,
                    id: "C05." + control.id, registry: registry, mode: control.displayMode ? .display : .inline)
                for size in [20.0, 40.0] {
                    let result = try C04Support.layout(notation, owner: owner, size: size)
                    XCTAssertEqual(result.displayList.metrics.ascent.value / size, control.heightEm, accuracy: 1e-10)
                    XCTAssertEqual(result.displayList.metrics.descent.value / size, control.depthEm, accuracy: 1e-10)
                    let key = control.id + "-" + String(size)
                    if label == "candidate" { candidate[key] = result }
                    else {
                        let earlier = try XCTUnwrap(candidate[key])
                        XCTAssertEqual(result.displayList.metrics, earlier.displayList.metrics)
                        XCTAssertEqual(C05Support.geometry(result.displayList), C05Support.geometry(earlier.displayList))
                        XCTAssertNotEqual(result.request.notation.draft.registry, earlier.request.notation.draft.registry)
                    }
                    if control.id.hasPrefix("paired-corrections") {
                        var scriptBases = 0
                        for node in notation.draft.nodes {
                            guard case .scripts(let baseID, let lower, let upper, .side) = node.kind else { continue }
                            scriptBases += 1
                            let baseNode = try XCTUnwrap(notation.draft.nodes.first { $0.id == baseID })
                            guard case .atom(let text, _, _, _) = baseNode.kind else { throw ContractError.invalid("Expected bare atom base") }
                            let scalar = try XCTUnwrap(text.unicodeScalars.first).value
                            let pinned = try XCTUnwrap(reference.metrics.first { $0.scalar == scalar })
                            let base = try C04Support.glyph(baseID, in: result)
                            let low = try C04Support.glyph(XCTUnwrap(lower), in: result)
                            let high = try C04Support.glyph(XCTUnwrap(upper), in: result)
                            XCTAssertEqual(low.glyphs[0].position.x.value - base.glyphs[0].position.x.value, pinned.advance * size, accuracy: 1e-10)
                            XCTAssertEqual(high.glyphs[0].position.x.value - low.glyphs[0].position.x.value, pinned.italic * size, accuracy: 1e-10)
                            XCTAssertEqual(low.pointSize.value, 0.7 * size); XCTAssertEqual(high.pointSize.value, 0.7 * size)
                            // Pinned supsub.ts Rule18: text pairs need 4-rule clearance.
                            XCTAssertEqual(high.glyphs[0].position.y.value, (control.displayMode ? 0.413 : 0.363) * size, accuracy: 1e-10)
                            XCTAssertEqual(low.glyphs[0].position.y.value, -(control.displayMode ? 0.247 : 0.248108) * size, accuracy: 1e-10)
                        }
                        XCTAssertEqual(scriptBases, 7)
                    }
                    rows.append(.init(context: label, control: control, request: request,
                        compilation: compilation, layout: result, physicalThread: thread))
                }
            }
        }
        XCTAssertEqual(rows.count, 48) // 12 source/mode controls × 2 sizes × 2 registries, one XCTest.
        try owner.close(); XCTAssertEqual(try C04Support.thread(), thread)
        try C05Support.write(rows, named: "focused-layouts.json")
    }

    func testASCIIContextDoesNotAdvanceHistoricalSelectionOrBypassSourceGuards() throws {
        let candidate = try C05Support.candidate(), input = try RegistrySnapshot.ordinaryASCII()
        XCTAssertEqual(input.identity.revision, "E06.ordinary-ascii.v1")
        XCTAssertEqual(input.identity.digest.hex, "153637c3d02575521cf851fdb55ae62f48bca8975f825cc0908dbb52d26de0a3")
        let historical = try RegistrySnapshot.selected(), historicalIdentity = try RegistrySnapshot.selectedIdentity
        XCTAssertEqual(historical.identity, historicalIdentity)
        XCTAssertEqual(historicalIdentity.revision, "E05.six-symbols.v1")
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "C05.guard", revision: 1),
            text: "Q", profile: .katex019)), registry: input.identity, mode: .display)
        guard case .rejected(let mismatch) = try TeXCompiler(registry: candidate).compile(request) else { return XCTFail("Cross-context must reject") }
        XCTAssertEqual(mismatch.first?.code, .resourceMismatch)
        for registry in [candidate, input] {
            for source in ["A-B", "\\alpha", "\\displaylimits"] {
                let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "C05.outside", revision: 1),
                    text: source, profile: .katex019)), registry: registry.identity, mode: .display)
                guard case .rejected(let errors) = try TeXCompiler(registry: registry).compile(request) else { return XCTFail("Outside tranche accepted") }
                XCTAssertEqual(errors.first?.code, .unsupportedFeature)
            }
        }
    }
}
