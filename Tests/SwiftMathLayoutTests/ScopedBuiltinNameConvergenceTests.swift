import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Source-driven regression controls; equality here establishes policy isolation,
/// not independent visual quality or admitted native execution.
final class ScopedBuiltinNameConvergenceTests: XCTestCase {
    private func document(_ source:String,mode:MathMode,registry:RegistrySnapshot) throws -> ValidatedNotationDocument {
        let request=try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"C10.regression",revision:1),text:source,profile:.katex019)),registry:registry.identity,mode:mode)
        guard case .compiled(let document)=try TeXCompiler(registry:registry).compile(request) else { throw ContractError.invalid("C10 source rejected") }
        for node in document.draft.nodes { try document.draft.sources.validate(node.origin) }
        return document
    }
    private func result(_ document:ValidatedNotationDocument,size:Double,owner:KaTeXFontProvider) throws -> LayoutResult {
        let request=try LayoutRequest(notation:document,profile:owner.context.layoutProfile,nominalSize:DrawingPoints(size),resources:owner.closure)
        guard case .laidOut(let result)=try KaTeXLayout(metrics:owner.metrics).layout(request) else { throw ContractError.invalid("C10 layout unavailable") }
        XCTAssertEqual(result.request,request)
        XCTAssertEqual(Set(result.displayList.knownNodes),Set(document.draft.nodes.map(\.id)))
        return result
    }
    func testScriptAndFractionCorrectionPreservesActualNodeGlyphAndVerticalPlanes() throws {
        let registry=try RegistrySnapshot.operatorsAndDelimiters()
        let old=try KaTeXFontProvider(context:.operatorsAndDelimiters,operatorSelection:registry.operatorDelimiterSelection())
        let new=try KaTeXFontProvider(context:.operatorsAndDelimitersV2,operatorSelection:registry.operatorDelimiterSelection())
        defer { try? old.close();try? new.close() }
        for (name,rawCorrection) in [(#"\log"#,0.01389),(#"\inf"#,0.07778)] {
            for mode in [MathMode.inline,.display] {for size in [20.0,40.0] {
                for (source,multiplier) in [(#"{\scriptstyle \mathit{"#+name+" x}}",0.7),
                    (#"\frac{\mathit{"#+name+" x}}{y}",mode == .display ? 1.0:0.7)] {
                    let doc=try document(source,mode:mode,registry:registry)
                    let a=try result(doc,size:size,owner:old),b=try result(doc,size:size,owner:new)
                    XCTAssertEqual((a.displayList.metrics.advance.value-b.displayList.metrics.advance.value)/size,rawCorrection*multiplier,accuracy:1e-12,source)
                    XCTAssertEqual(a.displayList.metrics.ascent,b.displayList.metrics.ascent)
                    XCTAssertEqual(a.displayList.metrics.descent,b.displayList.metrics.descent)
                    let runs:(LayoutResult)->[GlyphRun]={ $0.displayList.operations.compactMap { if case .glyphs(let run)=$0 { return run };return nil } }
                    let before=runs(a),after=runs(b)
                    XCTAssertEqual(before.count,after.count)
                    for (x,y) in zip(before,after) {
                        XCTAssertEqual(x.node,y.node);XCTAssertEqual(x.font,y.font);XCTAssertEqual(x.pointSize,y.pointSize)
                        XCTAssertEqual(x.glyphs.map(\.glyph),y.glyphs.map(\.glyph));XCTAssertEqual(x.glyphs.map(\.position.y),y.glyphs.map(\.position.y))
                    }
                    // The denominator is centered within the changed numerator width.
                    // Its x translation is legitimate; its own glyph/size/y is preserved.
                    if source.hasPrefix(#"\frac"#) {
                        let denominator=try XCTUnwrap(doc.draft.nodes.first { if case .atom(let t,_,_,_)=$0.kind { return t == "y" };return false })
                        let x=try XCTUnwrap(before.first { $0.node == denominator.id }?.glyphs.first?.position.x.value)
                        let y=try XCTUnwrap(after.first { $0.node == denominator.id }?.glyphs.first?.position.x.value)
                        XCTAssertEqual((x-y)/size,rawCorrection*multiplier/2,accuracy:1e-12)
                    }
                }
            }}
        }
    }
    func testUnaffectedPublicQualityListsRemainIdenticalAcrossExplicitProfiles() throws {
        struct Corpus:Decodable { let cases:[Case] }
        struct Case:Decodable { let source:String }
        let path=C04Support.repository.appendingPathComponent("Coordination/W01/Outbox/C/C10/Reference/quality-probes.json")
        let inputs=try JSONDecoder().decode(Corpus.self,from:Data(contentsOf:path)).cases
        XCTAssertEqual(inputs.count,24)
        let registry=try RegistrySnapshot.operatorsAndDelimiters()
        let old=try KaTeXFontProvider(context:.operatorsAndDelimiters,operatorSelection:registry.operatorDelimiterSelection())
        let new=try KaTeXFontProvider(context:.operatorsAndDelimitersV2,operatorSelection:registry.operatorDelimiterSelection())
        defer { try? old.close();try? new.close() }
        for input in inputs {for mode in [MathMode.inline,.display] {for size in [20.0,40.0] {
            let doc=try document(input.source,mode:mode,registry:registry)
            let a=try result(doc,size:size,owner:old),b=try result(doc,size:size,owner:new)
            XCTAssertEqual(a.displayList.operations,b.displayList.operations,input.source)
            XCTAssertEqual(a.displayList.metrics,b.displayList.metrics,input.source)
            XCTAssertEqual(a.displayList.resources,b.displayList.resources)
            XCTAssertEqual(a.displayList.knownNodes,b.displayList.knownNodes)
            XCTAssertEqual(a.displayList.producer,.layoutEngine(revision:KaTeXLayout.operatorDelimiterRevision))
            XCTAssertEqual(b.displayList.producer,.layoutEngine(revision:KaTeXLayout.scopedBuiltinNameRevision))
        }}}
    }
}
