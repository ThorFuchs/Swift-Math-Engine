import Foundation
import CoreText
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Focused old/refined delta. Historical full-font executions remain separate.
final class RefinedDotlessConvergenceTests: XCTestCase {
    struct Row: Decodable { let id, source: String }
    struct Inputs: Decodable { let records: [Row] }
    struct Gaps: Decodable { let rows: [Row] }
    struct Outcome: Encodable { let id, source, mode, context, outcome: String; let size: Double }

    func testExact24RecipeReplacementsAndPhysicalPreparationDelta() throws {
        let old = try RegistrySnapshot.fontsF2().fontStyleSelection()
        let refined = try RegistrySnapshot.fontsF2Dotless().fontStyleSelection()
        let oldIDs = Set(old.recipeIDs), newIDs = Set(refined.recipeIDs)
        XCTAssertEqual(oldIDs.count, 6611); XCTAssertEqual(newIDs.count, 6611)
        XCTAssertEqual(oldIDs.subtracting(newIDs).count, 24)
        XCTAssertEqual(newIDs.subtracting(oldIDs).count, 24)
        XCTAssertEqual(old.recipes.filter { $0.nativeGap != nil }.count, 33)
        XCTAssertEqual(refined.recipes.filter { $0.nativeGap != nil }.count, 9)
        XCTAssertEqual(FontStyleContract.recipes.count, 6635)
        let before = try KaTeXFontProvider(context: .fontStyles, selection: old)
        defer { try? before.close() }
        let after = try KaTeXFontProvider(context: .fontStyles, selection: refined)
        defer { try? after.close() }
        XCTAssertEqual(before.closure, after.closure)
        XCTAssertEqual(after.metrics.faces.count, 19)
        XCTAssertEqual(before.metrics.faces.reduce(0) { $0 + before.metrics.preparationScalars(face: $1).count }, 1472)
        XCTAssertEqual(after.metrics.faces.reduce(0) { $0 + after.metrics.preparationScalars(face: $1).count }, 1480)
        for recipe in refined.recipes where newIDs.subtracting(oldIDs).contains(recipe.id) {
            XCTAssertNil(recipe.nativeGap)
            let face = KaTeXFace(fontFace: recipe.physicalFace)
            let prepared = try XCTUnwrap(after.metrics.glyph(recipe.physicalScalar, face: face))
            let advance = try XCTUnwrap(KaTeXMetrics.physicalAdvance(recipe.physicalScalar, face: face))
            _ = try KaTeXMetrics.fontStyleCharacter(recipe)
            _ = try after.withVerifiedFont(face.fontID, pointSize: DrawingPoints(20)) { font in
                var character = UniChar(recipe.physicalScalar), glyph = CGGlyph(0), native = CGSize.zero
                XCTAssertTrue(CTFontGetGlyphsForCharacters(font, &character, &glyph, 1))
                XCTAssertEqual(glyph, prepared.glyph.rawValue)
                CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &native, 1)
                XCTAssertEqual(native.width / 20, advance, accuracy: 0.000001)
            }
        }
    }

    func testReal32DotlessAnd24EthSourcesKeepExactStagesAndOldControls() throws {
        let url = C04Support.repository.appendingPathComponent("Coordination/W01/Outbox/C/")
        let inputs = try JSONDecoder().decode(Inputs.self, from: Data(contentsOf: url.appendingPathComponent("C09/Reference/dotless-cases.json"))).records
        let eth = try JSONDecoder().decode(Gaps.self, from: Data(contentsOf: url.appendingPathComponent("C08/Reference/native-gap-controls.json"))).rows.filter {
            $0.source.contains("eth") || $0.source.contains("ð")
        }
        XCTAssertEqual(inputs.count, 32); XCTAssertEqual(eth.count, 24)
        var outcomes: [Outcome] = []
        for (name, registry) in [("frozen-v3", try RegistrySnapshot.fontsF2()), ("refined-dotless", try RegistrySnapshot.fontsF2Dotless())] {
            let owner = try KaTeXFontProvider(context: .fontStyles, selection: registry.fontStyleSelection())
            defer { try? owner.close() }
            let compiler = TeXCompiler(registry: registry)
            for input in inputs + eth { for mode in [MathMode.inline, .display] {
                let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "C09." + input.id, revision: 1),
                    text: input.source, profile: .katex019)), registry: registry.identity, mode: mode)
                guard case .compiled(let document) = try compiler.compile(request) else { return XCTFail("Real B source rejected") }
                XCTAssertEqual(document.draft.sources, request.sources)
                XCTAssertEqual(document.draft.registry, registry.identity)
                XCTAssertEqual(document.draft.producer, .compatibilityCompiler(revision: compiler.producerRevision))
                let nodes = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
                XCTAssertNotNil(nodes[document.draft.root])
                for node in nodes.values {
                    try document.draft.sources.validate(node.origin)
                    XCTAssertTrue(node.kind.children.allSatisfy { nodes[$0] != nil })
                }
                for size in [20.0, 40.0] {
                    let layout = try LayoutRequest(notation: document, profile: .rhoeTeXFontStyleV1, nominalSize: DrawingPoints(size), resources: owner.closure)
                    let expected = name == "refined-dotless" && !eth.contains(where: { $0.id == input.id })
                    let label: String
                    switch try KaTeXLayout(metrics: owner.metrics).layout(layout) {
                    case .laidOut(let result):
                        XCTAssertTrue(expected); XCTAssertEqual(result.request, layout)
                        XCTAssertEqual(result.displayList.resources, owner.closure)
                        XCTAssertEqual(Set(result.displayList.knownNodes), Set(nodes.keys))
                        label = "laidOut"
                    case .unsupported(let diagnostics):
                        XCTAssertFalse(expected); XCTAssertFalse(diagnostics.isEmpty)
                        XCTAssertTrue(diagnostics[0].message.contains("native gap"))
                        XCTAssertFalse(diagnostics[0].spans.isEmpty); label = "unsupported"
                    default: return XCTFail("Native layout failed or unavailable")
                    }
                    outcomes.append(.init(id: input.id, source: input.source, mode: mode.rawValue, context: name, outcome: label, size: size))
                }
            }}
        }
        XCTAssertEqual(outcomes.count, 448)
        if let directory = ProcessInfo.processInfo.environment["RHOE_C09_EVIDENCE_DIR"] {
            let path = URL(fileURLWithPath: directory)
            try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
            try InspectionEncoding.encode(outcomes).write(to: path.appendingPathComponent("dotless-source-layout.json"))
        }
    }
}
