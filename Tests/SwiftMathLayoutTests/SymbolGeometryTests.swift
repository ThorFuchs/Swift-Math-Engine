import Foundation
import CoreText
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

final class SymbolGeometryTests: XCTestCase {
    func testSixSelectedSymbolsUseExactPreparedGlyphsAndIndependentPinnedMetrics() throws {
        let registry = try RegistrySnapshot.selected(), thread = try C04Support.thread()
        let owner = try KaTeXFontProvider(); defer { try? owner.close() }
        // Independent pinned fontMetricsData.js tuples, also documented by A03 provenance.
        let values: [(String, KaTeXFace, Double, Double, Double, Double)] = [
            ("b", .mathItalic, 0, 0.69444, 0, 0.42917),
            ("c", .mathItalic, 0, 0.43056, 0, 0.43276),
            ("i", .mathItalic, 0, 0.65952, 0, 0.34451),
            ("j", .mathItalic, 0.19444, 0.65952, 0.05724, 0.41181),
            ("y", .mathItalic, 0.19444, 0.43056, 0.03588, 0.49028),
            ("3", .main, 0, 0.64444, 0, 0.5)
        ]
        for (text, face, depth, height, italic, width) in values {
            let scalar = try XCTUnwrap(text.unicodeScalars.first).value
            let m = try XCTUnwrap(KaTeXMetrics.character(scalar, face: face))
            XCTAssertEqual(m.depth, depth); XCTAssertEqual(m.height, height)
            XCTAssertEqual(m.italic, italic); XCTAssertEqual(m.advance, width)
            let prepared = try XCTUnwrap(owner.metrics.glyph(scalar, face: face))
            // Query the actual verified owner face, not a system name or a guessed glyph ID.
            let receipt = try owner.withVerifiedFont(face.fontID, pointSize: DrawingPoints(20)) { font in
                var character = UniChar(scalar), actual = CGGlyph(0)
                XCTAssertTrue(CTFontGetGlyphsForCharacters(font, &character, &actual, 1))
                XCTAssertEqual(actual, prepared.glyph.rawValue)
                XCTAssertEqual(CTFontCopyPostScriptName(font) as String, "KaTeX_" + face.rawValue)
            }
            XCTAssertEqual(receipt.providerRevision, "W01.C.katex-provider.v1")
            let (request, compilation, notation) = try C04Support.compile(text, id: "C04.symbol/" + text, registry: registry)
            let result = try C04Support.layout(notation, owner: owner)
            let run = try C04Support.glyph(C04Support.atom(text, in: notation), in: result)
            XCTAssertEqual(run.font, face.fontID); XCTAssertEqual(run.glyphs[0].glyph, prepared.glyph)
            XCTAssertEqual(result.displayList.metrics.advance.value, (width + italic) * 20, accuracy: 1e-10)
            XCTAssertEqual(result.displayList.metrics.ascent.value, height * 20, accuracy: 1e-10)
            XCTAssertEqual(result.displayList.metrics.descent.value, depth * 20, accuracy: 1e-10)
            XCTAssertNotEqual(result.displayList.metrics.advance, result.displayList.metrics.inkBounds.width)
            if depth > 0 { XCTAssertLessThan(prepared.inkY, 0); XCTAssertGreaterThan(italic, 0) }
            XCTAssertEqual(try C04Support.thread(), thread)
            try C04Support.record("selected-symbol-" + text, request: request, compilation: compilation,
                result: result, thread: thread, input: "explicit selected-source test control; not a canonical fixture")
        }
        try owner.close()
    }

    func testCandidateAndSelectedLiveCatalogueRowsAndPairedDescenderScripts() throws {
        for (label, registry) in [("candidate", try C04Support.candidate()), ("selected", try RegistrySnapshot.selected())] {
            for id in ["g00-f01", "g00-f02", "g00-f03", "g00-f04", "g00-f05"] {
                let f = try C04Support.fixture(id), thread = try C04Support.thread()
                let owner = try KaTeXFontProvider(); defer { try? owner.close() }
                let (request, compilation, notation) = try C04Support.compile(f.source, id: f.id, registry: registry,
                    mode: f.displayMode ? .display : .inline)
                let result = try C04Support.layout(notation, owner: owner), list = result.displayList
                if id == "g00-f02" {
                    // Pinned render-tree extents and independent symbol widths + 2*4mu + 2*5mu.
                    XCTAssertEqual(list.metrics.ascent.value / 20, 0.69444, accuracy: 1e-10)
                    XCTAssertEqual(list.metrics.descent.value / 20, 0.08333, accuracy: 1e-10)
                    XCTAssertEqual(list.metrics.advance.value / 20, 3.94608, accuracy: 1e-10)
                }
                if id == "g00-f04" {
                    // Captured from unchanged pinned __renderToDomTree; Tex metrics, not native ink/CSS boxes.
                    XCTAssertEqual(list.metrics.ascent.value / 20, 0.864108, accuracy: 1e-10)
                    XCTAssertEqual(list.metrics.descent.value / 20, 0.383108, accuracy: 1e-10)
                    let y = try C04Support.glyph(C04Support.atom("y", in: notation), in: result)
                    let j = try C04Support.glyph(C04Support.atom("j", in: notation), in: result)
                    let three = try C04Support.glyph(C04Support.atom("3", in: notation), in: result)
                    XCTAssertEqual(j.font, KaTeXFace.mathItalic.fontID)
                    XCTAssertEqual(three.font, KaTeXFace.main.fontID)
                    XCTAssertEqual(j.pointSize.value, 14); XCTAssertEqual(three.pointSize.value, 14)
                    XCTAssertEqual(j.glyphs[0].position.y.value, -0.247 * 20, accuracy: 1e-10)
                    XCTAssertEqual(three.glyphs[0].position.y.value, 0.413 * 20, accuracy: 1e-10)
                    // Subscript cancels y's italic correction; superscript retains it.
                    XCTAssertEqual(j.glyphs[0].position.x.value - y.glyphs[0].position.x.value, 0.49028 * 20, accuracy: 1e-10)
                    XCTAssertEqual(three.glyphs[0].position.x.value - j.glyphs[0].position.x.value, 0.03588 * 20, accuracy: 1e-10)
                    XCTAssertLessThan(list.metrics.inkBounds.origin.y.value, j.glyphs[0].position.y.value)
                }
                XCTAssertEqual(try C04Support.thread(), thread)
                try C04Support.record(label + "-" + id, request: request, compilation: compilation,
                    result: result, thread: thread, input: label == "candidate" ? "live B source with development candidate injection" : "live B source with E05 selected registry")
                try owner.close()
            }
        }
    }
}
