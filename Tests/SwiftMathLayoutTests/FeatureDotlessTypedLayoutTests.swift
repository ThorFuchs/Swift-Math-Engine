import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Source-prepared manual DTO resource/layout controls, not B source/Core or D drawing.
final class FeatureDotlessTypedLayoutTests: XCTestCase {
    func testExactPinnedDotlessBodiesUseExistingPhysicalGlyphsAndRejectTheOldRegistryOwner() throws {
        let old = try RegistrySnapshot.featuresPrimary(), next = try RegistrySnapshot.featuresPrimaryDotless()
        let provider = try KaTeXFontProvider(context:.featuresPrimaryDotless,
            operatorSelection:next.operatorDelimiterSelection(),tableSelection:next.tableSelection(),
            authoringSelection:next.authoringSelection(),featureSelection:next.featureSelection())
        defer { try? provider.close() }
        let oldProvider = try KaTeXFontProvider(context:.featuresPrimary,
            operatorSelection:old.operatorDelimiterSelection(),tableSelection:old.tableSelection(),
            authoringSelection:old.authoringSelection(),featureSelection:old.featureSelection())
        defer { try? oldProvider.close() }
        XCTAssertEqual(provider.closure,oldProvider.closure)
        XCTAssertEqual(provider.producerRevision,KaTeXFontProvider.featuresDotlessRevision)
        XCTAssertEqual(provider.metrics.producerRevision,KaTeXMetrics.featuresDotlessRevision)
        for name in PinnedBuiltinDefinition.featureDotlessNames {
            let definition = try PinnedBuiltinDefinition(macroName:name)
            let text = #"\hat{"# + name + "}"
            let source = SourceDocument(key:.init(documentID:"C15.dotless-typed."+name,revision:1),text:text,profile:.katex019)
            let invocation = try source.span(5..<(5+name.utf8.count))
            let origin = NotationOrigin(spans:[invocation],expansions:[.init(macroName:name,invocation:invocation,definition:nil,pinnedDefinition:definition)])
            let body = NotationNode(id:.init(rawValue:203),kind:.atom(text:definition.text,role:.identifier,atomClass:.ordinary,variant:definition.variant),
                origin:origin,compatibilityFace:definition.compatibilityFace,coreText:definition.coreText)
            let root = NotationNode(id:.init(rawValue:17),kind:.group(body.id),
                origin:.init(spans:[try source.span(0..<text.utf8.count)],recipeID:FeatureContract.decorationRecipeID(.hat)),
                decorationIntent:.init(kind:.hat,nucleus:.character))
            let doc = try ValidatedNotationDocument(.init(sources:.init(primary:source),registry:next.identity,mode:.inline,
                producer:.manualContractFixture(id:"C15.dotless-typed-not-B"),root:root.id,nodes:[root,body],atomContractRevision:FeatureContract.revision))
            let request = try LayoutRequest(notation:doc,profile:.rhoeTeXFeaturesV1,nominalSize:DrawingPoints(20),resources:provider.closure)
            guard case .laidOut(let result) = try KaTeXLayout(metrics:provider.metrics).layout(request) else { return XCTFail("Exact typed dotless body unsupported") }
            XCTAssertEqual(result.request.notation,doc)
            XCTAssertEqual(result.displayList.producer,.layoutEngine(revision:KaTeXLayout.featuresDotlessRevision))
            let run = try XCTUnwrap(result.displayList.operations.compactMap { op -> GlyphRun? in
                if case .glyphs(let value) = op, value.node == body.id { return value }; return nil
            }.first)
            let scalar = try XCTUnwrap(definition.text.unicodeScalars.first).value
            let glyph = try XCTUnwrap(provider.metrics.glyph(scalar,face:.mathItalic))
            XCTAssertEqual(run.font,KaTeXFace.mathItalic.fontID)
            XCTAssertEqual(run.glyphs.first?.glyph,glyph.glyph)
            XCTAssertGreaterThan(try XCTUnwrap(KaTeXMetrics.character(scalar,face:.mathItalic)).skew,0)
            guard case .unsupported(let diagnostics) = try KaTeXLayout(metrics:oldProvider.metrics).layout(request) else { return XCTFail("New registry entered old owner") }
            XCTAssertEqual(diagnostics.first?.code,.resourceMismatch)
            // Shared schema8 validation is source-neutral. Changing only this
            // manual envelope's registry cannot admit new alias provenance to
            // the frozen old owner, even with identical physical resources.
            let oldEnvelope = try ValidatedNotationDocument(.init(sources:doc.draft.sources,registry:old.identity,
                mode:doc.draft.mode,producer:doc.draft.producer,root:doc.draft.root,nodes:doc.draft.nodes,
                atomContractRevision:FeatureContract.revision))
            let oldRequest = try LayoutRequest(notation:oldEnvelope,profile:.rhoeTeXFeaturesV1,
                nominalSize:DrawingPoints(20),resources:oldProvider.closure)
            guard case .unsupported(let rejected) = try KaTeXLayout(metrics:oldProvider.metrics).layout(oldRequest) else { return XCTFail("Old-registry envelope bypassed the new provenance gate") }
            XCTAssertEqual(rejected.first?.code,.resourceMismatch)
            XCTAssertEqual(rejected.first?.spans,[invocation])
        }
    }
}
