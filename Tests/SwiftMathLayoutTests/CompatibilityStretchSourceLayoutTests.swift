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







}
