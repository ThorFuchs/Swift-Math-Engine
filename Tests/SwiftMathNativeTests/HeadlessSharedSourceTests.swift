import Foundation
import CoreGraphics
import XCTest
import SwiftMathNative
import SwiftMathModel

final class HeadlessSharedSourceTests: XCTestCase {
    func testSharedV12RingCedillaAcrossOutputs() throws {
        let engine = HeadlessEngine()
        let letters = "ÅåŮůÇçĢģĶķĻļŅņŖŗŞşŢţ"
        let cases: [(String, String, OpenTypeTextFace)] = [
            ("\\text{" + letters + "}", "Main-Regular", .regular),
            ("\\textbf{" + letters + "}", "Main-Bold", .bold),
            ("\\textit{" + letters + "}", "Main-Italic", .italic),
            ("\\def\\v{" + letters + "}\\textbf{\\textit{\\v}}", "Main-BoldItalic", .boldItalic),
        ]
        for (source, kaTeXFace, stixFace) in cases {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let live = try engine.executeShared(.init(source: source, input: .sharedV12, output: .pdf(backend)))
                let nodes = live.compilation.inspection.draft.nodes
                XCTAssertEqual(nodes.compactMap { $0.textIntent?.leafContent?.logicalText }.joined(), letters, source)
                for node in nodes where node.textIntent?.leafContent != nil {
                    for span in node.origin.spans { XCTAssertNoThrow(try live.result.sourceDocument.validate(span)) }
                }
                let runs = try XCTUnwrap(live.result.nativeLayout).displayList.operations.compactMap { op -> GlyphRun? in
                    if case .glyphs(let run) = op { return run }; return nil
                }
                let face = backend == .kaTeXFonts ? FontID(rawValue: "katex-0.19.0/" + kaTeXFace) : try stixFace.resource().id
                XCTAssertTrue(runs.contains(where: { $0.font == face }), source)
                if backend == .kaTeXFonts {
                    for node in nodes where node.textIntent?.leafContent != nil {
                        XCTAssertGreaterThanOrEqual(runs.filter { $0.node == node.id }.reduce(0) { $0 + $1.glyphs.count }, 2, source)
                    }
                }
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData)))).numberOfPages, 1)
                let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
                for scalar in letters.unicodeScalars { XCTAssertTrue(markup.contains(String(scalar)), markup) }
            }
        }
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\text{ç}"#, input: .sharedV11, output: .presentationMathML)))
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\text{☃}"#, input: .sharedV12, output: .presentationMathML)))
        XCTAssertNoThrow(try engine.executeShared(.init(source: #"\text{ok}"#, input: .sharedV12, output: .presentationMathML)))
        let placement = try engine.executeShared(.init(source: #"\text{Åģ}"#, input: .sharedV12, output: .pdf(.kaTeXFonts)))
        let placementRuns = try XCTUnwrap(placement.result.nativeLayout).displayList.operations.compactMap { op -> GlyphRun? in
            if case .glyphs(let run) = op { return run }; return nil
        }
        for (scalar, above) in [("Å", true), ("ģ", false)] {
            let node = try XCTUnwrap(placement.compilation.inspection.draft.nodes.first { $0.textIntent?.leafContent?.logicalText == scalar })
            let glyphs = placementRuns.filter { $0.node == node.id }.flatMap(\.glyphs)
            XCTAssertEqual(glyphs.count, 2)
            if glyphs.count == 2 {
                let offset = glyphs[1].position.y.value - glyphs[0].position.y.value
                if above { XCTAssertGreaterThan(offset, 0) } else { XCTAssertLessThan(offset, 0) }
            }
        }
    }
    func testRingCedillaInventoryRetainsPlacementAndFrozenPriorRecipes() throws {
        let rings = "ÅåŮů"
        let cedillas = "ÇçĢģĶķĻļŅņŖŗŞşŢţ"
        XCTAssertEqual(SharedTextUnicodeV12.addedScalars, Set((rings + cedillas).unicodeScalars.map(\.value)))
        XCTAssertTrue(SharedTextUnicodeV12.addedScalars.isDisjoint(with: SharedTextUnicodeV11.scalars))
        for scalar in rings.unicodeScalars {
            let recipe = try XCTUnwrap(SharedTextUnicodeV12.kaTeXRecipe(for: scalar.value))
            XCTAssertEqual(recipe.placement, .above)
            XCTAssertEqual(recipe.accent, 0x02da)
        }
        for scalar in cedillas.unicodeScalars {
            let recipe = try XCTUnwrap(SharedTextUnicodeV12.kaTeXRecipe(for: scalar.value))
            XCTAssertEqual(recipe.placement, .below)
            XCTAssertEqual(recipe.accent, 0x00b8)
        }
        for scalar in SharedTextUnicodeV11.scalars {
            if let prior = SharedTextUnicodeV11.kaTeXRecipe(for: scalar) {
                let current = try XCTUnwrap(SharedTextUnicodeV12.kaTeXRecipe(for: scalar))
                XCTAssertEqual(current.base, prior.base)
                XCTAssertEqual(current.accent, prior.accent)
                XCTAssertEqual(current.placement, .above)
            } else {
                XCTAssertNil(SharedTextUnicodeV12.kaTeXRecipe(for: scalar))
            }
        }
        XCTAssertNil(SharedTextUnicodeV12.kaTeXRecipe(for: 0x2603))
        XCTAssertThrowsError(try HeadlessEngine().executeShared(.init(source: #"\text{ç}"#, input: .sharedV11, output: .presentationMathML)))
    }
    func testSharedV11DotlessTextAcrossOutputs() throws {
        let engine = HeadlessEngine()
        let letters = "ìíîïĩĵıȷÍ"
        let cases: [(String, String, String, OpenTypeTextFace)] = [
            ("\\text{" + letters + "}", "normal", "Main-Regular", .regular),
            ("\\textbf{" + letters + "}", "bold", "Main-Bold", .bold),
            ("\\textit{" + letters + "}", "italic", "Main-Italic", .italic),
            ("\\def\\v{" + letters + "}\\textbf{\\textit{\\v}}", "bold-italic", "Main-BoldItalic", .boldItalic),
        ]
        for (source, style, kaTeXFace, stixFace) in cases {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let live = try engine.executeShared(.init(source: source, input: .sharedV11, output: .pdf(backend)))
                let nodes = live.compilation.inspection.draft.nodes
                XCTAssertEqual(nodes.compactMap { $0.textIntent?.leafContent?.logicalText }.joined(), letters, source)
                for node in nodes where node.textIntent?.leafContent != nil {
                    for span in node.origin.spans { XCTAssertNoThrow(try live.result.sourceDocument.validate(span)) }
                }
                let runs = try XCTUnwrap(live.result.nativeLayout).displayList.operations.compactMap { operation -> GlyphRun? in
                    if case .glyphs(let run) = operation { return run }; return nil
                }
                let face = backend == .kaTeXFonts ? FontID(rawValue: "katex-0.19.0/" + kaTeXFace) : try stixFace.resource().id
                XCTAssertTrue(runs.contains(where: { $0.font == face }), source)
                if backend == .kaTeXFonts {
                    for node in nodes where node.textIntent?.leafContent != nil {
                        let owned = runs.filter { $0.node == node.id }
                        let logical = node.textIntent?.leafContent?.logicalText ?? ""
                        let count = (logical == "ı" || logical == "ȷ") ? 1 : 2
                        XCTAssertGreaterThanOrEqual(owned.reduce(0) { $0 + $1.glyphs.count }, count, source)
                        XCTAssertTrue(owned.allSatisfy { $0.font == face }, source)
                    }
                }
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData)))).numberOfPages, 1)
                let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
                for scalar in letters.unicodeScalars { XCTAssertTrue(markup.contains(String(scalar)), markup) }
                if style.contains("bold") { XCTAssertTrue(markup.contains("font-weight:bold"), markup) }
                if style.contains("italic") { XCTAssertTrue(markup.contains("font-style:italic"), markup) }
            }
        }
        let italic = try engine.executeShared(.init(source: #"\textit{í}"#, input: .sharedV11, output: .pdf(.kaTeXFonts)))
        // Pinned Main-Italic glyph advance is physical; the M fallback supplies height.
        XCTAssertEqual(try XCTUnwrap(italic.result.nativeLayout).displayList.metrics.advance.value, 0.307 * 20, accuracy: 0.00001)
        let direct = try engine.executeShared(.init(source: #"\textit{ı}"#, input: .sharedV11, output: .pdf(.kaTeXFonts)))
        XCTAssertEqual(try XCTUnwrap(direct.result.nativeLayout).displayList.metrics.advance.value, 0.307 * 20, accuracy: 0.00001)
        XCTAssertEqual(try XCTUnwrap(direct.result.nativeLayout).displayList.metrics.ascent.value, 0.68333 * 20, accuracy: 0.00001)
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\text{í}"#, input: .sharedV10, output: .presentationMathML)))
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\text{ç}"#, input: .sharedV11, output: .presentationMathML)))
        XCTAssertNoThrow(try engine.executeShared(.init(source: #"\text{ok}"#, input: .sharedV11, output: .presentationMathML)))
    }
    func testSharedV10AboveAccentTextAcrossOutputs() throws {
        let engine = HeadlessEngine()
        let letters = "ÌÍÎÏÝýÿĆćĈĉĜĝĤĥĨĴĹĺŃńŔŕŚśŜŝŨũŴŵŶŷŸŹźãñ"
        let cases: [(String, String, String, OpenTypeTextFace)] = [
            ("\\text{" + letters + "}", "normal", "Main-Regular", .regular),
            ("\\textbf{" + letters + "}", "bold", "Main-Bold", .bold),
            ("\\textit{" + letters + "}", "italic", "Main-Italic", .italic),
            ("\\def\\v{" + letters + "}\\textbf{\\textit{\\v}}", "bold-italic", "Main-BoldItalic", .boldItalic),
        ]
        for (source, style, kaTeXFace, stixFace) in cases {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let live = try engine.executeShared(.init(source: source, input: .sharedV10, output: .pdf(backend)))
                let nodes = live.compilation.inspection.draft.nodes
                XCTAssertEqual(nodes.compactMap { $0.textIntent?.leafContent?.logicalText }.joined(), letters, source)
                for node in nodes where node.textIntent?.leafContent != nil {
                    for span in node.origin.spans { XCTAssertNoThrow(try live.result.sourceDocument.validate(span)) }
                }
                let runs = try XCTUnwrap(live.result.nativeLayout).displayList.operations.compactMap { operation -> GlyphRun? in
                    if case .glyphs(let run) = operation { return run }; return nil
                }
                let face = backend == .kaTeXFonts ? FontID(rawValue: "katex-0.19.0/" + kaTeXFace) : try stixFace.resource().id
                XCTAssertTrue(runs.contains(where: { $0.font == face }), source)
                if backend == .kaTeXFonts {
                    for node in nodes where node.textIntent?.leafContent != nil {
                        let owned = runs.filter { $0.node == node.id }
                        XCTAssertGreaterThanOrEqual(owned.reduce(0) { $0 + $1.glyphs.count }, 2, source)
                        XCTAssertTrue(owned.allSatisfy { $0.font == face }, source)
                    }
                }
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData)))).numberOfPages, 1)
                let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
                for scalar in letters.unicodeScalars { XCTAssertTrue(markup.contains(String(scalar)), markup) }
                if style.contains("bold") { XCTAssertTrue(markup.contains("font-weight:bold"), markup) }
                if style.contains("italic") { XCTAssertTrue(markup.contains("font-style:italic"), markup) }
            }
        }
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\text{Í}"#, input: .sharedV9, output: .presentationMathML)))
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\text{í}"#, input: .sharedV10, output: .presentationMathML)))
        XCTAssertNoThrow(try engine.executeShared(.init(source: #"\text{ok}"#, input: .sharedV10, output: .presentationMathML)))
    }
    func testSharedV9TildeCircumflexTextAcrossOutputs() throws {
        let engine = HeadlessEngine()
        let letters = "ãñõÃÑÕâêôûÂÊÔÛáéöü"
        let cases: [(String, String, String, OpenTypeTextFace)] = [
            ("\\text{" + letters + "}", "normal", "Main-Regular", .regular),
            ("\\textbf{" + letters + "}", "bold", "Main-Bold", .bold),
            ("\\textit{" + letters + "}", "italic", "Main-Italic", .italic),
            ("\\def\\v{" + letters + "}\\textbf{\\textit{\\v}}", "bold-italic", "Main-BoldItalic", .boldItalic),
        ]
        for (source, style, kaTeXFace, stixFace) in cases {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let live = try engine.executeShared(.init(source: source, input: .sharedV9, output: .pdf(backend)))
                let nodes = live.compilation.inspection.draft.nodes
                XCTAssertEqual(nodes.compactMap { $0.textIntent?.leafContent?.logicalText }.joined(), letters, source)
                for node in nodes where node.textIntent?.leafContent != nil {
                    for span in node.origin.spans { XCTAssertNoThrow(try live.result.sourceDocument.validate(span)) }
                }
                let runs = try XCTUnwrap(live.result.nativeLayout).displayList.operations.compactMap { operation -> GlyphRun? in
                    if case .glyphs(let run) = operation { return run }; return nil
                }
                let face = backend == .kaTeXFonts ? FontID(rawValue: "katex-0.19.0/" + kaTeXFace) : try stixFace.resource().id
                XCTAssertTrue(runs.contains(where: { $0.font == face }), source)
                if backend == .kaTeXFonts {
                    for node in nodes where node.textIntent?.leafContent != nil {
                        let owned = runs.filter { $0.node == node.id }
                        XCTAssertGreaterThanOrEqual(owned.reduce(0) { $0 + $1.glyphs.count }, 2, source)
                        XCTAssertTrue(owned.allSatisfy { $0.font == face }, source)
                    }
                }
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData)))).numberOfPages, 1)
                let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
                for scalar in letters.unicodeScalars { XCTAssertTrue(markup.contains(String(scalar)), markup) }
                if style.contains("bold") { XCTAssertTrue(markup.contains("font-weight:bold"), markup) }
                if style.contains("italic") { XCTAssertTrue(markup.contains("font-style:italic"), markup) }
            }
        }
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\text{ñ}"#, input: .sharedV8, output: .presentationMathML)))
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\text{í}"#, input: .sharedV9, output: .presentationMathML)))
        XCTAssertNoThrow(try engine.executeShared(.init(source: #"\text{ok}"#, input: .sharedV9, output: .presentationMathML)))
    }
    func testSharedV8StyledPrecomposedTextAcrossOutputs() throws {
        let engine = HeadlessEngine()
        let letters = "áéóúÁÉÓÚàèòùÀÈÒÙäëöüÄËÖÜ"
        let cases: [(String, String, String, OpenTypeTextFace)] = [
            ("\\text{" + letters + "}", "normal", "Main-Regular", .regular),
            ("\\textbf{" + letters + "}", "bold", "Main-Bold", .bold),
            ("\\textit{" + letters + "}", "italic", "Main-Italic", .italic),
            ("\\def\\v{" + letters + "}\\textbf{\\textit{\\v}}", "bold-italic", "Main-BoldItalic", .boldItalic),
        ]
        for (source, style, kaTeXFace, stixFace) in cases {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let live = try engine.executeShared(.init(source: source, input: .sharedV8, output: .pdf(backend)))
                let nodes = live.compilation.inspection.draft.nodes
                let text = nodes.compactMap { $0.textIntent?.leafContent?.logicalText }.joined()
                XCTAssertEqual(text, letters, source)
                for node in nodes where node.textIntent?.leafContent != nil {
                    for span in node.origin.spans { XCTAssertNoThrow(try live.result.sourceDocument.validate(span)) }
                }
                let operations = try XCTUnwrap(live.result.nativeLayout).displayList.operations
                let runs = operations.compactMap { operation -> GlyphRun? in
                    if case .glyphs(let run) = operation { return run }; return nil
                }
                let face = backend == .kaTeXFonts ? FontID(rawValue: "katex-0.19.0/" + kaTeXFace) : try stixFace.resource().id
                XCTAssertTrue(runs.contains(where: { $0.font == face }), source)
                if backend == .kaTeXFonts {
                    for node in nodes where node.textIntent?.leafContent != nil {
                        XCTAssertGreaterThanOrEqual(runs.filter { $0.node == node.id }.reduce(0) { $0 + $1.glyphs.count }, 2, source)
                        XCTAssertTrue(runs.filter { $0.node == node.id }.allSatisfy { $0.font == face }, source)
                    }
                }
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData)))).numberOfPages, 1)
                let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
                for scalar in letters.unicodeScalars { XCTAssertTrue(markup.contains(String(scalar)), markup) }
                if style.contains("bold") { XCTAssertTrue(markup.contains("font-weight:bold"), markup) }
                if style.contains("italic") { XCTAssertTrue(markup.contains("font-style:italic"), markup) }
            }
        }
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\text{à}"#, input: .sharedV7, output: .presentationMathML)))
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\textbf{é}"#, input: .sharedV7, output: .pdf(.kaTeXFonts))))
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\text{ñ}"#, input: .sharedV8, output: .presentationMathML)))
        XCTAssertNoThrow(try engine.executeShared(.init(source: #"\text{ok}"#, input: .sharedV8, output: .presentationMathML)))
    }
    func testSharedV7PrecomposedTextAcrossOutputs() throws {
        let engine = HeadlessEngine()
        let cases = [(#"\text{café}"#, "café"), (#"\text{über}"#, "über"),
                     (#"\def\v{é}\text{caf\v}"#, "café"),
                     (#"x+\text{é ü}"#, "é ü")]
        for (source, expected) in cases {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let live = try engine.executeShared(.init(source: source, input: .sharedV7, output: .pdf(backend)))
                let nodes = live.compilation.inspection.draft.nodes
                let text = nodes.compactMap { $0.textIntent?.leafContent?.logicalText }.joined()
                    .replacingOccurrences(of: "\u{00a0}", with: " ")
                XCTAssertEqual(text, expected, source)
                for node in nodes where node.textIntent?.leafContent != nil {
                    for span in node.origin.spans { XCTAssertNoThrow(try live.result.sourceDocument.validate(span)) }
                    if backend == .kaTeXFonts, let text = node.textIntent?.leafContent?.logicalText,
                       text == "é" || text == "ü" {
                        let operations = try XCTUnwrap(live.result.nativeLayout).displayList.operations
                        let glyphCount = operations.reduce(0) { count, operation in
                            if case .glyphs(let run) = operation, run.node == node.id { return count + run.glyphs.count }
                            return count
                        }
                        XCTAssertGreaterThanOrEqual(glyphCount, 2, "Base and accent must retain the source node")
                    }
                }
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData)))).numberOfPages, 1)
                let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
                for scalar in expected.unicodeScalars where scalar.value == 0x00e9 || scalar.value == 0x00fc {
                    XCTAssertTrue(markup.contains(String(scalar)), markup)
                }
            }
        }
        for source in [#"\text{café}"#, #"\text{über}"#] {
            XCTAssertThrowsError(try engine.executeShared(.init(source: source, input: .sharedV6, output: .presentationMathML)))
        }
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\text{😀}"#, input: .sharedV7, output: .presentationMathML)))
        XCTAssertNoThrow(try engine.executeShared(.init(source: #"\text{ok}"#, input: .sharedV7, output: .presentationMathML)))
    }
    func testSharedV6GeneratedTextCommandsStyledUnicodeAndProvenance() throws {
        let engine = HeadlessEngine()
        let cases = [(#"\def\t{\text}\t{hi}"#, "hi"),
                     (#"\def\t{\text{hi}}\t"#, "hi"),
                     (#"\textbf{bold}"#, "bold"),
                     (#"\text{a \textit{hi} b}"#, "a hi b"),
                     (#"\def\p{£}\textbf{\p}"#, "£")]
        for (source, expected) in cases {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let live = try engine.executeShared(.init(source: source, input: .sharedV6, output: .pdf(backend)))
                let draft = live.compilation.inspection.draft
                let content = draft.nodes.compactMap { $0.textIntent?.leafContent?.logicalText }
                    .joined().replacingOccurrences(of: "\u{00a0}", with: " ")
                XCTAssertEqual(content, expected, source)
                let scopes = draft.nodes.filter { if case .macroScope = $0.textIntent { true } else { false } }
                XCTAssertFalse(scopes.isEmpty, source)
                for scope in scopes {
                    if case .macroScope(_, let command, let opening, let closing, let spans, _) = scope.textIntent {
                        XCTAssertFalse(spans.isEmpty)
                        XCTAssertEqual(scope.origin.spans, spans)
                        XCTAssertTrue(live.compilation.inspection.trace.events.contains {
                            if case .textScope(let node, let c, let o, let z, _) = $0 {
                                node == scope.id && c == command && o == opening && z == closing
                            } else { false }
                        })
                        for span in spans { XCTAssertNoThrow(try live.result.sourceDocument.validate(span)) }
                    }
                }
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData)))).numberOfPages, 1)
                let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
                XCTAssertTrue(markup.contains("<mtext"))
                let fonts = Set(try XCTUnwrap(live.result.nativeLayout).displayList.operations.compactMap { operation -> FontID? in
                    if case .glyphs(let run) = operation { return run.font }; return nil
                })
                if source.contains("\\textbf") {
                    XCTAssertTrue(markup.contains("font-weight:bold"), markup)
                    let expected = backend == .kaTeXFonts ? FontID(rawValue: "katex-0.19.0/Main-Bold") : try OpenTypeTextFace.bold.resource().id
                    XCTAssertTrue(fonts.contains(expected), source)
                }
                if source.contains("\\textit") {
                    XCTAssertTrue(markup.contains("font-style:italic"), markup)
                    let expected = backend == .kaTeXFonts ? FontID(rawValue: "katex-0.19.0/Main-Italic") : try OpenTypeTextFace.italic.resource().id
                    XCTAssertTrue(fonts.contains(expected), source)
                }
            }
        }
        for source in [#"\def\t{\text}\t{hi}"#, #"\textbf{bold}"#, #"\text{£}"#] {
            XCTAssertThrowsError(try engine.executeShared(.init(source: source, input: .sharedV5, output: .presentationMathML)))
        }
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\text{😀}"#, input: .sharedV6, output: .presentationMathML)))
        XCTAssertNoThrow(try engine.executeShared(.init(source: #"\text{ok}"#, input: .sharedV6, output: .presentationMathML)))
    }
    func testSharedV5GeneratedTextCarriesActualContributorsAcrossOutputs() throws {
        let engine = HeadlessEngine()
        // Expected complete text follows the pinned KaTeX 0.19.1 parse;
        // its control-word lexer consumes the space after \f in case two.
        let cases = [(#"\def\f{hi}\text{\f}"#, "hi", "hi"),
                     (#"\def\f{hi}x+\text{a \f b}"#, "hi", "a hib"),
                     (#"\def\a{hi}\def\b{\a}\text{\b}"#, "hi", "hi"),
                     (#"\def\f#1{#1#1}\text{\f{a}}"#, "aa", "aa")]
        for (source, expectedGeneratedText, expectedFullText) in cases {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let live = try engine.executeShared(.init(source: source, input: .sharedV5, output: .pdf(backend)))
                let inspection = live.compilation.inspection
                let generated = Set(inspection.trace.generated.map(\.id))
                let leaves = inspection.draft.nodes.compactMap { node -> (NodeID, UInt32, [SourceSpan], String)? in
                    if case .generatedLeaf(_, let id, let contributors, let text) = node.textIntent { return (node.id, id, contributors, text) }
                    return nil
                }
                XCTAssertFalse(leaves.isEmpty, source)
                XCTAssertEqual(leaves.map(\.3).joined(), expectedGeneratedText, source)
                let fullText = inspection.draft.nodes.compactMap { $0.textIntent?.leafContent?.logicalText }
                    .joined().replacingOccurrences(of: "\u{00a0}", with: " ")
                XCTAssertEqual(fullText, expectedFullText, source)
                for (node, id, contributors, _) in leaves {
                    XCTAssertTrue(generated.contains(id), source)
                    XCTAssertFalse(contributors.isEmpty, source)
                    XCTAssertEqual(inspection.draft.nodes.first(where: { $0.id == node })?.origin.spans, contributors)
                    XCTAssertTrue(inspection.trace.events.contains { if case .textLeaf(let bound, let token, _) = $0 { bound == node && token == id } else { false } })
                    for span in contributors { XCTAssertNoThrow(try live.result.sourceDocument.validate(span)) }
                }
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData)))).numberOfPages, 1)
                let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
                XCTAssertTrue(markup.contains("<mtext"), markup)
            }
        }
        let generated = #"\def\f{hi}\text{\f}"#
        XCTAssertThrowsError(try engine.executeShared(.init(source: generated, input: .sharedV4, output: .presentationMathML)))
        for invalid in [#"\text{\unknown}"#, #"\text{\TextOrMath{x}{y}}"#, #"\def\f{\f}\text{\f}"#] {
            XCTAssertThrowsError(try engine.executeShared(.init(source: invalid, input: .sharedV5,
                output: .presentationMathML, budgets: .init(expansionSteps: 8))), invalid)
        }
        XCTAssertNoThrow(try engine.executeShared(.init(source: generated, input: .sharedV5, output: .presentationMathML)))
    }
    func testSharedV4GroupedFixedDelimiterProvenanceAndOutputs() throws {
        let engine = HeadlessEngine()
        let cases = [#"\big{(}"#, #"\Bigl{\lbrace}x\Bigr{\rbrace}"#,
                     #"\def\d{(}\big{\d}"#, #"\def\f{\big{(}}\f"#,
                     #"\big{ ( }+\text{hi}"#]
        for source in cases {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let live = try engine.executeShared(.init(source: source, input: .sharedV4, output: .pdf(backend)))
                XCTAssertEqual(live.compilation.request.selection, .sharedV4)
                let trace = live.compilation.inspection.trace
                let tokens = Set(trace.originals.map(\.id) + trace.generated.map(\.id))
                let bindings = trace.events.compactMap { event -> (NodeID, UInt32, UInt32, UInt32, UInt32)? in
                    if case .groupedDelimiter(let node, let command, let open, let delimiter, let close, _) = event {
                        return (node, command, open, delimiter, close)
                    }
                    return nil
                }
                XCTAssertFalse(bindings.isEmpty, source)
                for (node, command, open, delimiter, close) in bindings {
                    XCTAssertTrue([command, open, delimiter, close].allSatisfy(tokens.contains), source)
                    let notation = try XCTUnwrap(live.compilation.inspection.draft.nodes.first { $0.id == node })
                    XCTAssertGreaterThanOrEqual(notation.origin.spans.count, 4, source)
                    XCTAssertNotNil(notation.delimiterIntent)
                    let matchingScope = trace.events.compactMap { event -> UInt32? in
                        if case .enterScope(let id, _, let opening) = event, opening == open { return id }
                        return nil
                    }
                    XCTAssertEqual(matchingScope.count, 1, source)
                    if let scope = matchingScope.first {
                        XCTAssertTrue(trace.events.contains { if case .groupedDelimiter(let n, _, _, _, _, let owner) = $0 { n == node && owner == scope } else { false } }, source)
                        XCTAssertTrue(trace.events.contains { if case .leaveScope(let id, let closing) = $0 { id == scope && closing == close } else { false } }, source)
                    }
                }
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData)))).numberOfPages, 1)
                let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
                XCTAssertTrue(markup.contains("<mo"), markup)
            }
        }
        for source in [#"\big{}"#, #"\big{ab}"#, #"\big{{(}}"#, #"\big{("#] {
            XCTAssertThrowsError(try engine.executeShared(.init(source: source, input: .sharedV4, output: .presentationMathML)), source)
        }
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\big{(}"#, input: .sharedV3, output: .presentationMathML)))
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\big{(}"#, input: .sharedV4,
            output: .presentationMathML, budgets: .init(tokens: 1))))
        XCTAssertNoThrow(try engine.executeShared(.init(source: #"\big{(}"#, input: .sharedV4, output: .presentationMathML)))
    }
    func testSharedV3MixedTextAndStructuralOutputsStayOnOneCompilation() throws {
        let engine = HeadlessEngine()
        let cases = [#"\left(x+\text{hi}\right)"#, #"\begin{matrix}a&\text{hi}\\b&c\end{matrix}"#,
                     #"\sum_{i}^{n}i+\text{terms}"#, #"\hat{x}+\text{hi}"#]
        for (index, source) in cases.enumerated() {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                do {
                    let live = try engine.executeShared(.init(source: source, documentID: "shared-v3-mixed-\(index)",
                        input: .sharedV3, output: .pdf(backend)))
                    XCTAssertEqual(live.result.layoutProfile, backend == .kaTeXFonts ? .rhoeTeXMacroSharedV3 : .openTypeMacroSharedV3)
                    XCTAssertEqual(live.result.compilerProducer, MacroCompilationContract.sharedV3CompilerProducer)
                    XCTAssertTrue(live.compilation.inspection.draft.nodes.contains { $0.textIntent != nil })
                    XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData)))).numberOfPages, 1)
                    XCTAssertTrue(String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self).contains("<mtext"))
                } catch { XCTFail("Shared v3 mixed case \(source), backend \(backend): \(error)") }
            }
        }
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"x+\text{hi}"#, input: .sharedV2, output: .pdf(.openType))))
    }
    func testSharedV3ExplicitOperatorControlsAcrossOutputs() throws {
        let engine = HeadlessEngine()
        for source in [#"\sum\limits_{i}^{n}i"#, #"\sum\nolimits_{i}^{n}i"#,
                       #"\def\op{\sum\limits}\op_{i}^{n}i"#] {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                do {
                    let live = try engine.executeShared(.init(source: source, input: .sharedV3, output: .pdf(backend)))
                    XCTAssertTrue(live.compilation.inspection.trace.events.contains { if case .limitControl = $0 { true } else { false } })
                    let expected: OperatorLimitControlKind = source.contains(#"\nolimits"#) ? .nolimits : .limits
                    XCTAssertEqual(live.compilation.notation.draft.nodes.compactMap(\.operatorIntent).first?.controls.last?.kind, expected)
                    let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
                    XCTAssertTrue(markup.contains(expected == .limits ? "<munderover" : "<msubsup"), markup)
                    XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData)))).numberOfPages, 1)
                } catch { XCTFail("Shared v3 limit case \(source), backend \(backend): \(error)") }
            }
        }
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\sum\limits_i"#, input: .sharedV2, output: .presentationMathML)))
    }
    func testSharedV3FixedDelimitersWideAccentsAndFlexibleMatrices() throws {
        let engine = HeadlessEngine()
        let cases = [#"\bigl(x\bigr)"#, #"\widehat{abc}"#, #"\widetilde{xy}"#, #"\underline{xy}"#,
                     #"\begin{matrix}a&b\\c\end{matrix}"#, #"\begin{matrix}a&\\&d\end{matrix}"#,
                     #"\begin{pmatrix}a&b\\c&d\end{pmatrix}"#,
                     #"\begin{bmatrix}x&\text{hi}\\y&z\end{bmatrix}"#,
                     #"\begin{cases}x&y\\a&b\end{cases}"#,
                     #"\begin{array}{lr}a&b\\c&d\end{array}"#,
                     #"\def\m{\begin{pmatrix}a&b\\c&d\end{pmatrix}}\m"#]
        for source in cases {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                do {
                    let live = try engine.executeShared(.init(source: source, input: .sharedV3, output: .pdf(backend)))
                    XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData)))).numberOfPages, 1)
                    XCTAssertTrue(String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self).contains("<math"))
                } catch { XCTFail("Shared v3 structural case \(source), backend \(backend): \(error)") }
            }
        }
        for source in cases {
            XCTAssertThrowsError(try engine.executeShared(.init(source: source, input: .sharedV2, output: .presentationMathML)))
        }
        // Preserve the pinned W26 construction failure: a generated PDF or
        // altered overlap policy would not prove this physical joint is valid.
        let arrow = #"\overrightarrow{xy}"#
        let katex = try engine.executeShared(.init(source: arrow, input: .sharedV3, output: .pdf(.kaTeXFonts)))
        XCTAssertTrue(String(decoding: try engine.exportSharedPresentation(katex).data, as: UTF8.self).contains("<math"))
        XCTAssertThrowsError(try engine.executeShared(.init(source: arrow, input: .sharedV3, output: .pdf(.openType)))) { error in
            guard let failure = error as? HeadlessFailure else { return XCTFail("Expected native layout failure") }
            XCTAssertEqual(failure.stage, .layout)
            XCTAssertTrue(failure.diagnostics.contains { $0.message.contains("active joint below minimum overlap") })
        }
    }
    func testSharedV2StructuralCasesDrawBothBackendsAndExportSameCompilation() throws {
        let engine = HeadlessEngine()
        for (index, source) in [#"\sum_{i=1}^{n}i"#, #"\left(x+y\right)"#, #"\begin{matrix}a&b\\c&d\end{matrix}"#, #"\hat{x}"#].enumerated() {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let execution = try engine.executeShared(.init(source: source, documentID: "shared-v2-\(index)",
                    input: .sharedV2, output: .pdf(backend)))
                XCTAssertEqual(execution.result.layoutProfile, backend == .kaTeXFonts ? .rhoeTeXMacroSharedV2 : .openTypeMacroSharedV2)
                XCTAssertEqual(execution.result.compilerProducer, MacroCompilationContract.sharedV2CompilerProducer)
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: execution.result.data as CFData)))).numberOfPages, 1)
                XCTAssertTrue(String(decoding: try engine.exportSharedPresentation(execution).data, as: UTF8.self).contains("<math"))
            }
        }
    }

    func testSharedV2GeneratedStructuralCommandsRetainProvenanceAcrossOutputs() throws {
        let engine = HeadlessEngine()
        let cases = [#"\def\f{\sum_{i=1}^{n}i}\f"#, #"\def\f{\left(x+y\right)}\f"#,
            #"\def\f{\begin{matrix}a&b\\c&d\end{matrix}}\f"#, #"\def\f{\hat{x}}\f"#]
        for (index, source) in cases.enumerated() {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                do {
                    let live = try engine.executeShared(.init(source: source, documentID: "shared-v2-generated-\(index)",
                        input: .sharedV2, output: .pdf(backend)))
                    XCTAssertFalse(live.compilation.inspection.trace.generated.isEmpty, source)
                    XCTAssertEqual(live.compilation.inspection.request.compile.sources.primary.text, source)
                    XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData)))).numberOfPages, 1)
                    XCTAssertTrue(String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self).contains("<math"))
                } catch { XCTFail("Generated structural case \(source), backend \(backend): \(error)") }
            }
        }
    }

    func testSharedExecutionRetainsActualCompilationAndPDFReceipt() throws {
        let engine = HeadlessEngine()
        let source = #"\overbrace{a+\cdots+a}^{n\text{ terms}}"#
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let execution = try engine.executeShared(.init(source: source, documentID: "shared-seam", revision: 7,
                input: .sharedV1, mode: .display, output: .pdf(backend)))
            let document = execution.compilation.inspection
            let layout = try XCTUnwrap(execution.result.nativeLayout)
            let pdf = try XCTUnwrap(execution.result.nativePDF)
            XCTAssertEqual(document.request.compile.sources.primary.text, source)
            XCTAssertEqual(document.request.compile.sources.primary.key.documentID, "shared-seam")
            XCTAssertEqual(document.request.compile.sources.primary.key.revision, 7)
            XCTAssertEqual(layout.request.notation.draft, document.draft)
            XCTAssertEqual(pdf.receipt.displayList, layout.displayList)
            XCTAssertEqual(pdf.data, execution.result.data)
            XCTAssertTrue(document.trace.events.contains { if case .textScope = $0 { true } else { false } })
            let presentation = try engine.exportSharedPresentation(execution)
            XCTAssertEqual(presentation.sourceDocument, execution.result.sourceDocument)
            XCTAssertEqual(presentation.compilerProducer, execution.result.compilerProducer)
            XCTAssertEqual(presentation.mathMLTarget, .presentationW23)
            XCTAssertTrue(String(decoding: presentation.data, as: UTF8.self).contains("⋯"))
        }
        let mathML = try engine.executeShared(.init(source: source, input: .sharedV1, output: .presentationMathML))
        XCTAssertNil(mathML.result.nativeLayout)
        XCTAssertNil(mathML.result.nativePDF)
        XCTAssertEqual(mathML.compilation.inspection.request.compile.sources.primary.text, source)
        XCTAssertThrowsError(try engine.executeShared(.init(source: "x", output: .presentationMathML)))
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\cdots,"#, input: .sharedV1, output: .presentationMathML)))
    }
    private func retain(_ result: HeadlessResult, _ name: String) throws {
        guard let path = ProcessInfo.processInfo.environment["RHOE_SHARED_OUTPUT_DIR"] else { return }
        try result.data.write(to: URL(fileURLWithPath: path).appendingPathComponent(name), options: .withoutOverwriting)
    }
    func testSharedExpressionsInInlineModeAndFailureRecovery() throws {
        let engine = HeadlessEngine()
        for source in [#"\underbrace{x_1+\cdots+x_n}_{S}"#, #"\overbrace{a+\cdots+a}^{n\text{ terms}}"#] {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let result = try engine.render(.init(source: source, input: .sharedV1, mode: .inline, output: .pdf(backend)))
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: result.data as CFData)))).numberOfPages, 1)
            }
            let markup = try engine.render(.init(source: source, input: .sharedV1, mode: .inline, output: .presentationMathML))
            XCTAssertTrue(String(decoding: markup.data, as: UTF8.self).contains("⋯"))
        }
        XCTAssertThrowsError(try engine.render(.init(source: #"\cdots,"#, input: .sharedV1, output: .presentationMathML))) { error in
            XCTAssertEqual((error as? HeadlessFailure)?.stage, .source)
        }
        let recovered = try engine.render(.init(source: "x", input: .sharedV1, output: .presentationMathML))
        XCTAssertEqual(recovered.compilerProducer, MacroCompilationContract.sharedCompilerProducer)
    }
    func testSharedMathAndAuthoredTextDrawWithExplicitOpenTypeOwner() throws {
        let engine = HeadlessEngine()
        let source = #"\underbrace{x_1+\cdots+x_n}_{S}"#
        let output = try engine.render(.init(source: source, input: .sharedV1, mode: .display, output: .pdf(.openType)))
        XCTAssertEqual(output.layoutProfile, .openTypeMacroSharedV1)
        XCTAssertEqual(output.sourceDocument.text, source)
        XCTAssertEqual(output.fontResources.first?.binarySHA256.hex, "3a5f3f26f40d5698b3c62dd085d48d6663696a3f80825aab8b553d5097518e8c")
        XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: output.data as CFData)))).numberOfPages, 1)
        try retain(output, "underbrace-opentype.pdf")
        let text = try engine.render(.init(source: #"\overbrace{a+\cdots+a}^{n\text{ terms}}"#,
            input: .sharedV1, mode: .display, output: .pdf(.openType)))
        XCTAssertEqual(text.layoutProfile, .openTypeMacroSharedV1)
        // STIX Two Math plus the twelve text faces (STIX Two Text, IBM Plex Sans and Mono).
        XCTAssertEqual(text.fontResources.count, 1 + OpenTypeMathFace.stixTwo.textFaces.count)
        XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: text.data as CFData)))).numberOfPages, 1)
        try retain(text, "overbrace-text-opentype.pdf")
        let recovered = try engine.render(.init(source: source, input: .sharedV1, mode: .display, output: .pdf(.openType)))
        XCTAssertEqual(recovered.layoutProfile, .openTypeMacroSharedV1)
    }
    func testSharedSourceDrawsKaTeXFontPDFForRealLabExpressions() throws {
        let engine = HeadlessEngine()
        for (index, source) in [#"\underbrace{x_1+\cdots+x_n}_{S}"#, #"\overbrace{a+\cdots+a}^{n\text{ terms}}"#].enumerated() {
            let output = try engine.render(.init(source: source, input: .sharedV1, mode: .display, output: .pdf(.kaTeXFonts)))
            XCTAssertEqual(output.layoutProfile, .rhoeTeXMacroSharedV1)
            XCTAssertEqual(output.compilerProducer, MacroCompilationContract.sharedCompilerProducer)
            XCTAssertEqual(output.sourceDocument.text, source)
            XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: output.data as CFData)))).numberOfPages, 1)
            try retain(output, index == 0 ? "underbrace-katex.pdf" : "overbrace-text-katex.pdf")
        }
    }
    func testSharedSourceEmitsPresentationForRealLabExpressions() throws {
        let engine = HeadlessEngine()
        for (index, source) in [#"\underbrace{x_1+\cdots+x_n}_{S}"#, #"\overbrace{a+\cdots+a}^{n\text{ terms}}"#].enumerated() {
            let output = try engine.render(.init(source: source, input: .sharedV1, mode: .display, output: .presentationMathML))
            let markup = String(decoding: output.data, as: UTF8.self)
            XCTAssertEqual(output.sourceDocument.text, source)
            XCTAssertEqual(output.compilerProducer, MacroCompilationContract.sharedCompilerProducer)
            XCTAssertTrue(markup.contains("<munder") || markup.contains("<mover"), markup)
            XCTAssertTrue(markup.contains("⋯"), markup)
            if source.contains(#"\text"#) { XCTAssertTrue(markup.contains("terms") || markup.contains("<mtext"), markup) }
            try retain(output, index == 0 ? "underbrace.mathml" : "overbrace-text.mathml")
        }
    }
}
