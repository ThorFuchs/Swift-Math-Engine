import Foundation
import CoreText
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFixtureKit
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout
import SwiftMathEngine
import SwiftMathTeX

final class GreekLayoutTests: XCTestCase {
    private struct LiveObservation: Encodable {
        let inputKind: String = "actual B source; separate fixed/manual controls remain unchanged"
        let id: String
        let request: CompileRequest
        let compilation: CompilationAvailability
        let preparation: ResourcePreparationOutcome
        let layout: LayoutResult
        let creatingPhysicalThread: UInt64
    }
    private struct Observation: Encodable {
        let inputKind: String = "manual direct notation diagnostic; source/Core/drawing notRun"
        let expected: C06Support.Expected
        let context: KaTeXPreparationContext
        let preparation: ResourcePreparationOutcome
        let layout: LayoutResult
        let actualTuple: [Double]
        let nativeAdvancePoints: Double
        let nativeInkXYWHPoints: [Double]
        let fontUse: NativeFontUseEvidence
        let creatingPhysicalThread: UInt64
    }
    func testBulk95Then98And123AgainstIndependentPinnedMetricsCmapInkAndInlineDisplayExtents() throws {
        let reference = try C06Support.reference(), thread = try C04Support.thread()
        var observations: [Observation] = []
        for context in [KaTeXPreparationContext.greek95, .greek98, .greek123] {
            let owner = try KaTeXFontProvider(context: context); defer { try? owner.close() }
            XCTAssertEqual(owner.context, context); XCTAssertEqual(owner.metrics.context, context)
            XCTAssertEqual(owner.metrics.producerRevision, KaTeXMetrics.greekRevision)
            XCTAssertEqual(Set(owner.closure.fonts.map(\.id)), Set(context.faces.map(\.fontID)))
            let preparation = try owner.prepare(.init(profile: .katex019, resources: owner.closure))
            guard case .prepared(let prepared) = preparation else { return XCTFail("Greek preparation unavailable") }
            XCTAssertEqual(prepared.providerRevision, KaTeXFontProvider.greekRevision)
            let entries = C06Support.entries(reference, context: context)
            XCTAssertEqual(entries.count, context == .greek95 ? 95 : context == .greek98 ? 98 : 123)
            for (index, expected) in entries.enumerated() {
                let face = try XCTUnwrap(KaTeXFace(rawValue: expected.face))
                let metric = try XCTUnwrap(KaTeXMetrics.character(expected.scalar, face: face))
                let tuple = [metric.depth, metric.height, metric.italic, metric.skew, metric.advance]
                XCTAssertEqual(tuple, expected.tuple)
                let glyph = try XCTUnwrap(owner.metrics.glyph(expected.scalar, face: face))
                XCTAssertEqual(glyph.glyph.rawValue, expected.glyph)
                for size in [20.0, 40.0] {
                    var actual = CGGlyph(0), advance = CGSize.zero, ink = CGRect.zero
                    let receipt = try owner.withVerifiedFont(face.fontID, pointSize: DrawingPoints(size)) { font in
                        var character = UniChar(expected.scalar)
                        XCTAssertTrue(CTFontGetGlyphsForCharacters(font, &character, &actual, 1))
                        XCTAssertEqual(actual, expected.glyph)
                        XCTAssertEqual(CTFontCopyPostScriptName(font) as String, "KaTeX_" + expected.face)
                        CTFontGetAdvancesForGlyphs(font, .horizontal, &actual, &advance, 1)
                        ink = CTFontGetBoundingRectsForGlyphs(font, .horizontal, &actual, nil, 1)
                    }
                    XCTAssertEqual(receipt.providerRevision, KaTeXFontProvider.greekRevision)
                    XCTAssertEqual(receipt.resource.binarySHA256.hex, expected.fontSHA256)
                    XCTAssertEqual(advance.width / size, expected.hmtxAdvanceEm, accuracy: 1e-10)
                    XCTAssertEqual(advance.width / size, metric.advance, accuracy: 0.0011)
                    let bounds = [ink.minX, ink.minY, ink.width, ink.height].map { Double($0) }
                    let snapshot = [glyph.inkX, glyph.inkY, glyph.inkWidth, glyph.inkHeight]
                    for i in bounds.indices {
                        XCTAssertEqual(bounds[i] / size, snapshot[i], accuracy: 1e-10)
                        // CTFontGetBoundingRects reports conservative SFNT glyph-header
                        // bounds, not analytic quadratic extrema. Compare like units/
                        // quantities exactly; independently retain tight contours too.
                        XCTAssertEqual(bounds[i] / size, expected.fontHeaderBoundsXYWHEm[i], accuracy: 1e-10)
                    }
                    let tight = expected.outlineInkXYWHEm, header = expected.fontHeaderBoundsXYWHEm
                    XCTAssertGreaterThanOrEqual(tight[0] + 1e-10, header[0])
                    XCTAssertGreaterThanOrEqual(tight[1] + 1e-10, header[1])
                    XCTAssertLessThanOrEqual(tight[0] + tight[2], header[0] + header[2] + 1e-10)
                    XCTAssertLessThanOrEqual(tight[1] + tight[3], header[1] + header[3] + 1e-10)
                    for mode in [MathMode.display, .inline] {
                        let notation = try C06Support.manual(expected, context: context, mode: mode, id: UInt32(907 + index * 19))
                        XCTAssertEqual(notation.schemaVersion, 2)
                        let request = try LayoutRequest(notation: notation, profile: .katex019,
                            nominalSize: DrawingPoints(size), resources: owner.closure)
                        let layouter = KaTeXLayout(metrics: owner.metrics)
                        guard case .laidOut(let result) = try layouter.layout(request) else { return XCTFail("Explicit Greek layout unavailable") }
                        XCTAssertEqual(result.request, request)
                        XCTAssertEqual(result.displayList.producer, .layoutEngine(revision: KaTeXLayout.greekRevision))
                        let run = try C04Support.glyph(notation.draft.root, in: result)
                        XCTAssertEqual(run.font, face.fontID); XCTAssertEqual(run.glyphs[0].glyph.rawValue, expected.glyph)
                        XCTAssertEqual(run.pointSize.value, size)
                        XCTAssertEqual(result.displayList.metrics.advance.value, (metric.advance + metric.italic) * size, accuracy: 1e-10)
                        let extent = try XCTUnwrap(reference.atomExtents.first {
                            $0.input.utf8.elementsEqual(expected.input.utf8) && $0.displayMode == (mode == .display)
                        })
                        XCTAssertEqual(result.displayList.metrics.ascent.value / size, max(0, extent.heightEm), accuracy: 1e-10)
                        XCTAssertEqual(result.displayList.metrics.descent.value / size, max(0, extent.depthEm), accuracy: 1e-10)
                        XCTAssertEqual(try C04Support.thread(), thread)
                        observations.append(.init(expected: expected, context: context, preparation: preparation, layout: result,
                            actualTuple: tuple, nativeAdvancePoints: advance.width, nativeInkXYWHPoints: bounds,
                            fontUse: .init(resource: receipt.resource, pointSize: receipt.pointSize, providerRevision: receipt.providerRevision),
                            creatingPhysicalThread: thread))
                    }
                }
            }
            try owner.close()
        }
        XCTAssertEqual(observations.count, 1264) // (95+98+123) × two sizes × two modes; one XCTest.
        try C06Support.write(observations, name: "manual-atom-audit.json")
    }

    func testExplicitContextsPreserveLegacyAndRejectUnavailableFacesResourcesAndImplicitGreek() throws {
        let reference = try C06Support.reference()
        let legacy = try KaTeXFontProvider(), primary = try KaTeXFontProvider(context: .greek95)
        let ams = try KaTeXFontProvider(context: .greek98), full = try KaTeXFontProvider(context: .greek123)
        defer { try? legacy.close(); try? primary.close(); try? ams.close(); try? full.close() }
        XCTAssertEqual(legacy.context, .legacy); XCTAssertEqual(legacy.closure.fonts.count, 6)
        XCTAssertEqual(primary.closure.fonts.count, 6); XCTAssertEqual(ams.closure.fonts.count, 7); XCTAssertEqual(full.closure.fonts.count, 8)
        XCTAssertEqual(legacy.closure, primary.closure) // Same binaries; explicit producer/snapshot capability differs.
        XCTAssertEqual(legacy.producerRevision, KaTeXFontProvider.revision)
        XCTAssertNil(legacy.metrics.glyph(0x391, face: .main)); XCTAssertNil(legacy.metrics.glyph(0x393, face: .main))
        XCTAssertNil(primary.metrics.glyph(0x3dd, face: .ams)); XCTAssertNil(ams.metrics.glyph(0x393, face: .mainItalic))
        XCTAssertNil(full.metrics.glyph(0x393, face: .mathItalic)) // Generic italic is not Main-Italic.
        XCTAssertEqual(KaTeXMetrics.character(0x393, face: .mainItalic)?.advance, 0.62722)
        XCTAssertEqual(KaTeXMetrics.character(0x393, face: .mathItalic)?.advance, 0.61528)
        for (input, owner) in [("\\Gamma", legacy), ("\\digamma", primary), ("\\varGamma", ams)] {
            let entry = try XCTUnwrap(reference.records.first { $0.input == input })
            let notation = try C06Support.manual(entry, context: .greek123, mode: .display)
            let request = try LayoutRequest(notation: notation, profile: .katex019, nominalSize: DrawingPoints(20), resources: owner.closure)
            guard case .unsupported(let errors) = try KaTeXLayout(metrics: owner.metrics).layout(request) else { return XCTFail("Unavailable context was substituted") }
            XCTAssertEqual(errors.first?.code, .unsupportedFeature)
        }
        let greek = try C06Support.manual(XCTUnwrap(reference.records.first { $0.input == "\\alpha" }), context: .greek123, mode: .display)
        let wrongResources = try LayoutRequest(notation: greek, profile: .katex019, nominalSize: DrawingPoints(20), resources: primary.closure)
        guard case .unsupported(let mismatch) = try KaTeXLayout(metrics: full.metrics).layout(wrongResources) else { return XCTFail("Wrong closure accepted") }
        XCTAssertEqual(mismatch.first?.code, .resourceMismatch)
        let node = greek.draft.nodes[0]
        let implicit = NotationNode(id: node.id, kind: node.kind, origin: node.origin)
        let untyped = try ValidatedNotationDocument(.init(sources: greek.draft.sources, registry: greek.draft.registry,
            mode: .display, producer: .manualContractFixture(id: "C06.implicit-negative"), root: implicit.id, nodes: [implicit]))
        guard case .unsupported = try KaTeXLayout(metrics: full.metrics).layout(.init(notation: untyped,
            profile: .katex019, nominalSize: DrawingPoints(20), resources: full.closure)) else { return XCTFail("Implicit Greek face guessed") }
        for text in ["Ω", "𝐀", "ϰ\u{0301}", "\u{1f600}"] {
            XCTAssertFalse(KaTeXAtomFace.mainRegular.admits(text: text, role: .identifier, atomClass: .ordinary, variant: .normal))
            XCTAssertNil(full.metrics.glyph(text.unicodeScalars.first!.value, face: .main))
        }
        let snapshot = full.metrics
        try full.close()
        guard case .laidOut = try KaTeXLayout(metrics: snapshot).layout(.init(notation: greek, profile: .katex019,
            nominalSize: DrawingPoints(20), resources: snapshot.closure)) else { return XCTFail("Portable snapshot depended on closed native handle") }
        XCTAssertThrowsError(try full.withVerifiedFont(KaTeXFace.mainItalic.fontID, pointSize: DrawingPoints(20)) { _ in })
    }


}
