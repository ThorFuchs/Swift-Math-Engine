import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
@testable import SwiftMathLayout

/// Uses real B compilation and exact selected C preparation. No fixture provider,
/// copied parser or reconstructed notation. These are source/layout checks;
/// drawing/PDF/optical qualification is a separate operation with its own card.
final class CompatibilityStretchSourceLayoutTests: XCTestCase {
    private struct BodyGlyph: Equatable {
        let font: FontID
        let glyph: SwiftMathModel.GlyphID
        let size, y: Double
    }
    private func bodyGlyphs(_ result: LayoutResult) -> [BodyGlyph] {
        result.displayList.operations.flatMap { operation -> [BodyGlyph] in
            guard case .glyphs(let run) = operation else { return [] }
            return run.glyphs.map { .init(font: run.font, glyph: $0.glyph,
                                          size: run.pointSize.value, y: $0.position.y.value) }
        }
    }
    private func owner(_ registry: RegistrySnapshot) throws -> KaTeXFontProvider {
        try .init(context: .featuresStretchDotlessV2,
            operatorSelection: registry.operatorDelimiterSelection(), tableSelection: registry.tableSelection(),
            authoringSelection: registry.authoringSelection(), featureSelection: registry.featureSelection())
    }

    private func compiled(_ text: String, registry: RegistrySnapshot, mode: MathMode = .display,
                          budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let source = SourceDocument(key: .init(documentID: "D17.stretch-source", revision: 1),
                                    text: text, profile: .katex019)
        let request = try CompileRequest(sources: .init(primary: source), registry: registry.identity,
                                        mode: mode, budgets: budgets)
        let compiler = TeXCompiler(registry: registry)
        guard case .compiled(let document) = try compiler.compile(request) else {
            throw ContractError.invalid("Actual B stretch source rejected: " + text)
        }
        XCTAssertEqual(document.draft.producer, .compatibilityCompiler(revision: compiler.producerRevision))
        XCTAssertEqual(document.draft.registry, registry.identity)
        XCTAssertEqual(document.draft.sources.primary, source)
        for node in document.draft.nodes { try document.draft.sources.validate(node.origin) }
        return document
    }

    private func laid(_ document: ValidatedNotationDocument, provider: KaTeXFontProvider,
                      size: Double = 20) throws -> LayoutResult {
        let request = try LayoutRequest(notation: document, profile: .rhoeTeXFeaturesV4,
                                        nominalSize: DrawingPoints(size), resources: provider.closure)
        guard case .laidOut(let result) = try KaTeXLayout(metrics: provider.metrics).layout(request) else {
            throw ContractError.invalid("Actual stretch source layout unavailable")
        }
        XCTAssertEqual(result.request.notation, document)
        XCTAssertEqual(result.displayList.profile, .rhoeTeXFeaturesV4)
        XCTAssertEqual(result.displayList.resources, provider.closure)
        return result
    }

    func testAllSixteenDecorationsThroughActualSourceAndExactOwner() throws {
        let registry = try RegistrySnapshot.featuresStretchDotlessV2()
        let provider = try owner(registry)
        defer { try? provider.close() }
        let kinds = DecorationKind.allCases.filter { !$0.isPrimary }
        XCTAssertEqual(kinds.count, 16)
        for kind in kinds {
            for mode: MathMode in [.inline, .display] {
                let document = try compiled(kind.command + "{xy}", registry: registry, mode: mode)
                let node = try XCTUnwrap(document.draft.nodes.first { $0.decorationIntent?.kind == kind })
                for size in [20.0, 40] {
                    let result = try laid(document, provider: provider, size: size)
                    let paths = result.displayList.operations.compactMap { operation -> NodeID? in
                        if case .fillPath(_, let id) = operation { return id }
                        return nil
                    }
                    XCTAssertFalse(paths.isEmpty, kind.rawValue)
                    XCTAssertTrue(paths.allSatisfy { $0 == node.id }, kind.rawValue)
                    XCTAssertGreaterThan(result.displayList.metrics.advance.value, 0)
                }
            }
        }
    }

    func testPinnedWindowsPreserveArrowheadsAndLowerPlacement() throws {
        let upper = DecorationIntent(kind: .overleftrightarrow, nucleus: .composite)
        for width in [0.0, 8, 200] {
            let p = try CompatibilityStretchGeometry.plan(upper, width: width, height: 14, depth: 4, em: 20)
            XCTAssertEqual(p.width, max(width, 17.76), accuracy: 1e-12)
            XCTAssertEqual(p.height, 24.44, accuracy: 1e-12)
            XCTAssertEqual(p.paths.count, 2)
            XCTAssertEqual(p.paths[0].scaleX, 0.02)
            XCTAssertEqual(p.paths[1].scaleX, 0.02)
            XCTAssertEqual(p.paths[0].clip.maxX - p.paths[1].clip.minX, 0.004 * p.width, accuracy: 1e-10)
        }
        let lower = try CompatibilityStretchGeometry.plan(.init(kind: .underbracket, nucleus: .composite),
            width: 8, height: 14, depth: 4, em: 20)
        XCTAssertEqual(lower.width, 32)
        XCTAssertEqual(lower.height, 14)
        XCTAssertEqual(lower.depth, 14.2, accuracy: 1e-12)
        XCTAssertEqual(lower.paths.map(\.name), ["leftbracketunder", "rightbracketunder"])
        let tilde = try CompatibilityStretchGeometry.plan(.init(kind: .utilde, nucleus: .composite, wideSourceItems: 6),
            width: 200, height: 14, depth: 4, em: 20)
        XCTAssertEqual(tilde.width, 200)
        XCTAssertEqual(tilde.depth, 13.2, accuracy: 1e-12)
        XCTAssertEqual(tilde.paths.first?.name, "tilde4")
        XCTAssertThrowsError(try CompatibilityStretchGeometry.plan(upper, width: 8001, height: 14, depth: 4, em: 20))
    }

    func testFrozenLegacyPathsAndWholeRequestPartAndSegmentLimits() throws {
        XCTAssertEqual(FeaturePathData.paths.count, 19)
        XCTAssertEqual(FeaturePathData.paths.values.reduce(0) { $0 + $1.count }, 312)
        XCTAssertEqual(FeaturePathData.compatibilityStretchPaths.count, 15)
        XCTAssertEqual(FeaturePathData.compatibilityStretchPaths.values.reduce(0) { $0 + $1.count }, 271)
        let path = FeaturePathDrawing(name: "leftgroup", scaleX: 0.02, scaleY: 0.02, x: 0, top: 10,
                                     clip: .init(minX: 0, minY: 0, maxX: 20, maxY: 10))
        var work = FeatureWorkBudget()
        for _ in 0..<FeatureContract.maximumStretchParts {
            try work.charge([path], limit: 65_536, enforcePartLimit: true)
        }
        XCTAssertEqual(work.parts, 4096)
        XCTAssertThrowsError(try work.charge([path], limit: 65_536, enforcePartLimit: true))
        var siblingWork = FeatureWorkBudget()
        try siblingWork.charge([path], limit: 17, enforcePartLimit: true)
        XCTAssertThrowsError(try siblingWork.charge([path], limit: 17, enforcePartLimit: true))
        let registry = try RegistrySnapshot.featuresStretchDotlessV2(), provider = try owner(registry)
        defer { try? provider.close() }
        let source = String(repeating: #"\overleftarrow{x}"#, count: 4)
        let doc = try compiled(source, registry: registry, budgets: .init(drawOperations: 80))
        let request = try LayoutRequest(notation: doc, profile: .rhoeTeXFeaturesV4,
                                       nominalSize: DrawingPoints(20), resources: provider.closure)
        guard case .failed(let diagnostics) = try KaTeXLayout(metrics: provider.metrics).layout(request) else {
            return XCTFail("Sibling paths reset the whole-request work budget")
        }
        XCTAssertEqual(diagnostics.first?.code, .resourceExhausted)
    }

    func testAllEightFractionCommandsPreserveOriginalSemanticOwners() throws {
        let registry = try RegistrySnapshot.featuresStretchDotlessV2(), provider = try owner(registry)
        defer { try? provider.close() }
        let samples: [(FeatureFractionCommand, String)] = [
            (.cfrac, #"\cfrac{a}{b}"#), (.genfrac, #"\genfrac{[}{]}{1pt}{9}{a}{b}"#),
            (.over, #"{a\over b}"#), (.choose, #"{a\choose b}"#), (.atop, #"{a\atop b}"#),
            (.brace, #"{a\brace b}"#), (.brack, #"{a\brack b}"#), (.above, #"{a\above 1pt b}"#)]
        XCTAssertEqual(Set(samples.map { $0.0 }), Set(FeatureFractionCommand.allCases.filter { !$0.isPrimary }))
        for (command, source) in samples {
            for mode: MathMode in [.inline, .display] {
                let doc = try compiled(source, registry: registry, mode: mode)
                XCTAssertEqual(doc.draft.nodes.compactMap(\.generalizedFractionIntent).map(\.command), [command])
                for size in [20.0, 40] { _ = try laid(doc, provider: provider, size: size) }
            }
        }
        let continued = try laid(compiled(#"\cfrac{}{}"#, registry: registry), provider: provider)
        let ordinary = try laid(compiled(#"\dfrac{}{}"#, registry: registry), provider: provider)
        XCTAssertEqual(continued.displayList.metrics.advance.value, 2.4, accuracy: 1e-12)
        XCTAssertEqual(ordinary.displayList.metrics.advance.value, 4.8, accuracy: 1e-12)
        XCTAssertGreaterThan(continued.displayList.metrics.ascent.value, ordinary.displayList.metrics.ascent.value)
    }

    func testAllPinnedThicknessUnitsThroughRealGenfracSource() throws {
        let registry = try RegistrySnapshot.featuresStretchDotlessV2(), provider = try owner(registry)
        defer { try? provider.close() }
        // Independently transcribed units.ts ptPerUnit at nominal20, ptPerEm10;
        // em/ex use text metrics, mu uses the forced display quad (1em/18).
        let units: [(String, Double)] = [("pt", 2), ("mm", 2 * 7227.0 / 2540),
            ("cm", 2 * 7227.0 / 254), ("in", 144.54), ("bp", 2 * 803.0 / 800),
            ("pc", 24), ("dd", 2 * 1238.0 / 1157), ("cc", 2 * 14856.0 / 1157),
            ("nd", 2 * 685.0 / 642), ("nc", 2 * 1370.0 / 107), ("sp", 2.0 / 65536),
            ("px", 2 * 803.0 / 800), ("em", 20), ("ex", 8.62), ("mu", 20.0 / 18)]
        XCTAssertEqual(units.count, FeatureLengthUnit.allCases.count)
        for (unit, points) in units {
            let doc = try compiled("\\genfrac{}{}{1\(unit)}{0}{a}{b}", registry: registry)
            let result = try laid(doc, provider: provider)
            let rules = result.displayList.operations.compactMap { operation -> Double? in
                if case .fillRule(let rect, _) = operation { return rect.height.value }
                return nil
            }
            XCTAssertEqual(rules.count, 1, unit)
            XCTAssertEqual(try XCTUnwrap(rules.first), points, accuracy: 1e-9, unit)
        }
    }

    func testSourceSignedThicknessStylesAndLongBracketLabel() throws {
        let registry = try RegistrySnapshot.featuresStretchDotlessV2(), provider = try owner(registry)
        defer { try? provider.close() }
        for thickness in ["0pt", "-1pt", "+0pt", "-0pt"] {
            let doc = try compiled("\\genfrac{}{}{\(thickness)}{}{a}{b}", registry: registry)
            let result = try laid(doc, provider: provider)
            XCTAssertFalse(result.displayList.operations.contains { if case .fillRule = $0 { true } else { false } })
        }
        for style in ["", "0", "1", "2", "3", "9"] {
            let doc = try compiled("\\genfrac{}{}{1pt}{\(style)}{a}{b}x", registry: registry)
            let result = try laid(doc, provider: provider)
            let sizes = result.displayList.operations.compactMap { operation -> Double? in
                if case .glyphs(let run) = operation { return run.pointSize.value }
                return nil
            }
            XCTAssertEqual(sizes.last, 20, "Forced fraction style leaked to following x")
        }
        let shortDoc = try compiled(#"\overbracket{x}^{A}"#, registry: registry)
        let longDoc = try compiled(#"\overbracket{x}^{AAAAAAAAAAAA}"#, registry: registry)
        let short = try laid(shortDoc, provider: provider), long = try laid(longDoc, provider: provider)
        func decorationWidths(_ result: LayoutResult) -> [Double] {
            result.displayList.operations.compactMap { if case .clip(let rect) = $0 { rect.width.value } else { nil } }
        }
        XCTAssertEqual(decorationWidths(short), decorationWidths(long), "Long label stretched its short bracket")
        XCTAssertGreaterThan(long.displayList.metrics.advance.value, short.displayList.metrics.advance.value)
        XCTAssertEqual(bodyGlyphs(long).count, 13, "Bracket label was lost or duplicated")
        for text in [#"\utilde{x^2}"#, #"\underleftarrow{x^2}"#, #"\undergroup{\frac{x^2}{y}}"#,
                     #"\underbracket{x}_{A}"#, #"{\scriptstyle\overbracket{x}^{A}}x"#] {
            _ = try laid(compiled(text, registry: registry), provider: provider)
        }
    }

    func testLowerAccentBodyUsesInheritedStyleAndOppositeLabelsKeepOneOwner() throws {
        let registry = try RegistrySnapshot.featuresStretchDotlessV2(), provider = try owner(registry)
        defer { try? provider.close() }
        for mode: MathMode in [.inline, .display] {
            let body = try laid(compiled("x^2", registry: registry, mode: mode), provider: provider)
            for command in ["underleftarrow", "undergroup", "utilde"] {
                let decorated = try laid(compiled("\\\(command){x^2}", registry: registry, mode: mode), provider: provider)
                XCTAssertEqual(bodyGlyphs(decorated), bodyGlyphs(body), "Lower accent cramped the original source body")
            }
        }
        for text in [#"\overbracket{x}^{AAAA}_i"#, #"\underbracket{x}_{AAAA}^i"#] {
            let result = try laid(compiled(text, registry: registry), provider: provider)
            XCTAssertEqual(bodyGlyphs(result).count, 6, "Matching/opposite labels require distinct single-owned children")
        }
    }

    func testOldContextsStillRejectReservedSource() throws {
        let old = try RegistrySnapshot.featuresPrimaryDotless()
        for text in [#"\overrightarrow{x}"#, #"\overbracket{x}"#, #"\cfrac{a}{b}"#, #"{a\over b}"#] {
            let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "D17.old", revision: 1),
                text: text, profile: .katex019)), registry: old.identity, mode: .display)
            guard case .rejected = try TeXCompiler(registry: old).compile(request) else {
                return XCTFail("Reserved source entered frozen primary context: " + text)
            }
        }
    }

    func testV2RegistrationIsExplicitAndOldV1SquareDelimiterGapRemains() throws {
        let stretch = try RegistrySnapshot.featuresStretchDotlessV2()
        let display = try RegistrySnapshot.featuresDisplayDotlessV2()
        let oldStretch = try RegistrySnapshot.featuresStretchDotless()
        let oldDisplay = try RegistrySnapshot.featuresDisplayDotless()
        for (next, old) in [(stretch, oldStretch), (display, oldDisplay)] {
            XCTAssertEqual(next.manifest.symbols.count, old.manifest.symbols.count + 34)
            XCTAssertFalse(old.manifest.symbols.contains { $0.input == "[" })
            XCTAssertTrue(next.manifest.symbols.contains { $0.input == "[" })
            let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "D17.v1-data-gap", revision: 1),
                text: #"\genfrac{[}{]}{1pt}{}{a}{b}"#, profile: .katex019)), registry: old.identity, mode: .display)
            guard case .rejected(let diagnostics) = try TeXCompiler(registry: old).compile(request) else {
                return XCTFail("Original V1 missing-registration result was silently broadened")
            }
            XCTAssertFalse(diagnostics.isEmpty)
        }
        try KaTeXPreparationContext.featuresStretchDotlessV2.validateFeatureSelection(stretch.featureSelection(), registry: stretch.identity)
        try KaTeXPreparationContext.featuresDisplayDotlessV2.validateFeatureSelection(display.featureSelection(), registry: display.identity)
        XCTAssertThrowsError(try KaTeXPreparationContext.featuresStretchDotlessV2.validateFeatureSelection(oldStretch.featureSelection(), registry: oldStretch.identity))
        XCTAssertThrowsError(try KaTeXPreparationContext.featuresDisplayDotlessV2.validateFeatureSelection(stretch.featureSelection(), registry: stretch.identity))
        XCTAssertThrowsError(try KaTeXPreparationContext.featuresStretchDotlessV2.validateFeatureSelection(display.featureSelection(), registry: display.identity))
    }
}
