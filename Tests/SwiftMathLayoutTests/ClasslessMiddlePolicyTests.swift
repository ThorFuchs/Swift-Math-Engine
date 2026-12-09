import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

final class ClasslessMiddlePolicyTests: XCTestCase {
    private let registry = try! RegistrySnapshot.operatorsAndDelimiters()
    private var reference:URL { C04Support.repository.appendingPathComponent("Coordination/W01/Outbox/C/C11/MiddlePolicy/Reference") }
    private func document(_ source:String,mode:MathMode) throws -> ValidatedNotationDocument {
        let request=try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"C11.middle-regression",revision:1),text:source,profile:.katex019)),registry:registry.identity,mode:mode)
        guard case .compiled(let doc)=try TeXCompiler(registry:registry).compile(request) else { throw ContractError.invalid("Finite middle source rejected: "+source) }
        for node in doc.draft.nodes { try doc.draft.sources.validate(node.origin) }
        return doc
    }
    private func owner(_ context:KaTeXPreparationContext) throws -> KaTeXFontProvider {
        try KaTeXFontProvider(context:context,operatorSelection:registry.operatorDelimiterSelection())
    }
    private func layout(_ doc:ValidatedNotationDocument,size:Double,owner:KaTeXFontProvider) throws -> LayoutResult {
        let request=try LayoutRequest(notation:doc,profile:owner.context.layoutProfile,nominalSize:DrawingPoints(size),resources:owner.closure)
        guard case .laidOut(let result)=try KaTeXLayout(metrics:owner.metrics).layout(request) else { throw ContractError.invalid("Middle layout unavailable") }
        XCTAssertEqual(result.request,request);XCTAssertEqual(Set(result.displayList.knownNodes),Set(doc.draft.nodes.map(\.id)))
        return result
    }
    private func runs(_ result:LayoutResult) -> [GlyphRun] {
        result.displayList.operations.compactMap { if case .glyphs(let run)=$0 { return run };return nil }
    }
    private func samePhysicalPlanes(_ a:LayoutResult,_ b:LayoutResult) {
        XCTAssertEqual(a.request.notation,b.request.notation);XCTAssertEqual(a.displayList.resources,b.displayList.resources)
        XCTAssertEqual(a.displayList.metrics.ascent,b.displayList.metrics.ascent);XCTAssertEqual(a.displayList.metrics.descent,b.displayList.metrics.descent)
        XCTAssertEqual(runs(a).count,runs(b).count)
        for (x,y) in zip(runs(a),runs(b)) {
            XCTAssertEqual(x.node,y.node);XCTAssertEqual(x.font,y.font);XCTAssertEqual(x.pointSize,y.pointSize)
            XCTAssertEqual(x.glyphs.map(\.glyph),y.glyphs.map(\.glyph));XCTAssertEqual(x.glyphs.map(\.position.y),y.glyphs.map(\.position.y))
        }
    }
    func testOriginalEightPerEdgeCorrectionsPreserveGlyphsOriginsAndFrozenV2() throws {
        let old=try owner(.operatorsAndDelimitersV2),new=try owner(.operatorsAndDelimitersV3);defer { try? old.close();try? new.close() }
        let requests=try JSONDecoder().decode([CompileRequest].self,from:Data(contentsOf:reference.appendingPathComponent("original-requests.json")))
        XCTAssertEqual(requests.count,4)
        for request in requests {
            guard case .compiled(let doc)=try TeXCompiler(registry:registry).compile(request) else { return XCTFail("Exact original source rejected") }
            let middles=doc.draft.nodes.filter { $0.delimiterIntent?.side == .middle };XCTAssertEqual(middles.count,2)
            XCTAssertTrue(middles.allSatisfy { $0.delimiterIntent?.atomClass == .relation })
            for size in [20.0,40.0] {
                let a=try layout(doc,size:size,owner:old),b=try layout(doc,size:size,owner:new);samePhysicalPlanes(a,b)
                XCTAssertEqual(a.displayList.metrics.advance.value/size,3.9460811111111105,accuracy:1e-12)
                XCTAssertEqual(b.displayList.metrics.advance.value/size,2.83497,accuracy:1e-12)
                let shifts=[0.0,0,5.0/18,10.0/18,15.0/18,20.0/18,20.0/18]
                XCTAssertEqual(runs(b).count,shifts.count)
                for ((x,y),delta) in zip(zip(runs(a),runs(b)),shifts) {
                    let px=try XCTUnwrap(x.glyphs.first),py=try XCTUnwrap(y.glyphs.first)
                    XCTAssertEqual((px.position.x.value-py.position.x.value)/size,delta,accuracy:1e-12)
                }
            }
        }
    }
    func testBinaryNeighborsRemainBinaryWithExactlyOne4MuEdgeAndNoScriptGlue() throws {
        let provider=try owner(.operatorsAndDelimitersV3);defer { try? provider.close() }
        for script in [false,true] {for before in [false,true] {for mode in [MathMode.inline,.display] {for size in [20.0,40.0] {
            let body=before ? #"\left(a+\middle|b\right)"# : #"\left(a\middle|+b\right)"#
            let doc=try document(script ? #"{\scriptstyle "#+body+"}":body,mode:mode)
            let result=try layout(doc,size:size,owner:provider),nodes=Dictionary(uniqueKeysWithValues:doc.draft.nodes.map { ($0.id,$0) }),rr=runs(result)
            for (left,right) in zip(rr,rr.dropFirst()) {
                let leftID=try XCTUnwrap(left.node),rightID=try XCTUnwrap(right.node)
                let node=try XCTUnwrap(nodes[leftID]),next=try XCTUnwrap(nodes[rightID])
                guard case .atom(let text,_,_,_)=node.kind,case .atom(let following,_,_,_)=next.kind else { return XCTFail("Unexpected primitive owner") }
                let face=try XCTUnwrap(KaTeXFace(rawValue:String(left.font.rawValue.dropFirst("katex-0.19.0/".count))))
                let scalar=try XCTUnwrap(text.unicodeScalars.first)
                let raw=try XCTUnwrap(KaTeXMetrics.character(scalar.value,face:face))
                let gap=(try XCTUnwrap(right.glyphs.first).position.x.value-XCTUnwrap(left.glyphs.first).position.x.value-(raw.advance+raw.italic)*left.pointSize.value)/size
                let expected = !script && ((before && text == "a" && following == "+") || (!before && text == "+" && following == "b")) ? 4.0/18:0
                XCTAssertEqual(gap,expected,accuracy:1e-12,body)
            }
        }}}}
    }
    func testAuthoredGroupsClassWrappersRealRelationsAndExplicitGlueRemainOwned() throws {
        let old=try owner(.operatorsAndDelimitersV2),new=try owner(.operatorsAndDelimitersV3);defer { try? old.close();try? new.close() }
        for mode in [MathMode.inline,.display] {for size in [20.0,40.0] {
            for source in [#"\left(a{\middle|}b\right)"#,#"\left(a\boldsymbol{\middle|}b\right)"#,#"\left(a\mid b\right)"#,#"{\scriptstyle\left(a\mid b\right)}"#] {
                let doc=try document(source,mode:mode),a=try layout(doc,size:size,owner:old),b=try layout(doc,size:size,owner:new)
                XCTAssertEqual(a.displayList.operations,b.displayList.operations,source);XCTAssertEqual(a.displayList.metrics,b.displayList.metrics,source)
                if source == #"\left(a\boldsymbol{\middle|}b\right)"# {
                    let wrapper=try XCTUnwrap(doc.draft.nodes.first { $0.fontScope == .boldSymbol })
                    XCTAssertEqual(wrapper.atomClassOverride,.relation)
                    let middle=try XCTUnwrap(doc.draft.nodes.first { $0.delimiterIntent?.side == .middle })
                    guard case .automatic(_,let participates)=middle.delimiterIntent?.size else { return XCTFail("Lost owned middle") }
                    XCTAssertFalse(participates)
                }
            }
            let doc=try document(#"\left(a\middle|\,b\right)"#,mode:mode)
            let a=try layout(doc,size:size,owner:old),b=try layout(doc,size:size,owner:new);samePhysicalPlanes(a,b)
            XCTAssertEqual((a.displayList.metrics.advance.value-b.displayList.metrics.advance.value)/size,10.0/18,accuracy:1e-12)
            XCTAssertEqual(doc.draft.nodes.filter { $0.glueIntent == .thin }.count,1)
        }}
    }
    /// This exact failed positive remains a structured source-negative control.
    /// It does not license adding mathrel to the admitted compatibility grammar.
    func testUnadmittedMathrelAndThickSpaceSourcesStayExplicitUnsupportedWithoutNativeSubstitution() throws {
        for source in [#"\left(a\mathrel{\middle|}b\right)"#,#"\left(a\middle|\;b\right)"#] {
        for mode in [MathMode.inline,.display] {
            let request=try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"C11.mathrel-unsupported",revision:1),text:source,profile:.katex019)),registry:registry.identity,mode:mode)
            guard case .rejected(let diagnostics)=try TeXCompiler(registry:registry).compile(request) else { return XCTFail("Unadmitted source unexpectedly compiled") }
            XCTAssertEqual(diagnostics.map(\.code),[.unsupportedFeature])
            for diagnostic in diagnostics {
                XCTAssertEqual(diagnostic.backend,.source)
                for span in diagnostic.spans { XCTAssertEqual(span.source,request.sources.primary.key) }
            }
            XCTAssertEqual(request.sources.primary.text,source)
        }}
    }
    func testNestedInnerBoundaryUsesEApprovedZeroSourcePolicyWithIndependentOwners() throws {
        let provider=try owner(.operatorsAndDelimitersV3);defer { try? provider.close() }
        for mode in [MathMode.inline,.display] {for size in [20.0,40.0] {
            let doc=try document(#"\left(a\middle|\left[b\middle|c\right]\right)"#,mode:mode)
            let nodes=Dictionary(uniqueKeysWithValues:doc.draft.nodes.map { ($0.id,$0) }),fences=doc.draft.nodes.filter { $0.fenceIntent != nil }
            XCTAssertEqual(fences.count,2)
            let middles=doc.draft.nodes.filter { $0.delimiterIntent?.side == .middle }
            let owners=Set(middles.compactMap { n -> NodeID? in if case .automatic(let id,_)=n.delimiterIntent?.size { return id };return nil });XCTAssertEqual(owners.count,2)
            var traversal=[doc.draft.root],rootedOuter:NotationNode?
            while let id=traversal.popLast(),let node=nodes[id] {
                if node.fenceIntent != nil { rootedOuter=node;break }
                traversal.append(contentsOf:node.kind.children.reversed())
            }
            let outer=try XCTUnwrap(rootedOuter)
            // Find nested fence by its actual tree reachability rather than numeric IDs.
            let inner=try XCTUnwrap(fences.first { $0.id != outer.id }),left=try XCTUnwrap(inner.fenceIntent?.left)
            let middle=try XCTUnwrap(middles.first { if case .automatic(let owner,_)=($0.delimiterIntent?.size) { return owner == outer.id };return false })
            XCTAssertNotNil(nodes[left]);let result=try layout(doc,size:size,owner:provider),rr=runs(result)
            let m=try XCTUnwrap(rr.first { $0.node == middle.id }),l=try XCTUnwrap(rr.first { $0.node == left })
            let metric=try XCTUnwrap(KaTeXMetrics.character(0x2223,face:.main))
            XCTAssertEqual(try XCTUnwrap(l.glyphs.first).position.x.value-XCTUnwrap(m.glyphs.first).position.x.value-(metric.advance+metric.italic)*m.pointSize.value,0,accuracy:1e-10)
        }}
    }
    func testV3ClosureProfileIsolationAndAllScopedNameControlsInheritV2() throws {
        struct Corpus:Decodable {let cases:[Case]};struct Case:Decodable {let source:String}
        let path=C04Support.repository.appendingPathComponent("Coordination/W01/Outbox/C/C10/Reference/scoped-name-regressions.json")
        let cases=try JSONDecoder().decode(Corpus.self,from:Data(contentsOf:path)).cases;XCTAssertEqual(cases.count,100)
        let old=try owner(.operatorsAndDelimitersV2),new=try owner(.operatorsAndDelimitersV3);defer { try? old.close();try? new.close() }
        XCTAssertEqual(old.closure,new.closure);XCTAssertEqual(old.producerRevision,new.producerRevision);XCTAssertEqual(old.metrics.producerRevision,new.metrics.producerRevision)
        XCTAssertEqual(new.metrics.faces.reduce(0) { $0+new.metrics.preparationScalars(face:$1).count },1585)
        XCTAssertEqual(KaTeXLayout(metrics:new.metrics).producerRevision,"W12.C.katex-layout.v9")
        for c in cases {for mode in [MathMode.inline,.display] {for size in [20.0,40.0] {
            let doc=try document(c.source,mode:mode),a=try layout(doc,size:size,owner:old),b=try layout(doc,size:size,owner:new)
            XCTAssertEqual(a.displayList.metrics,b.displayList.metrics,c.source);XCTAssertEqual(a.displayList.operations,b.displayList.operations,c.source)
        }}}
        let doc=try document(#"\left(a\middle|b\right)"#,mode:.inline)
        let oldRequest=try LayoutRequest(notation:doc,profile:old.context.layoutProfile,nominalSize:DrawingPoints(20),resources:old.closure)
        let newRequest=try LayoutRequest(notation:doc,profile:new.context.layoutProfile,nominalSize:DrawingPoints(20),resources:new.closure)
        guard case .unsupported=try KaTeXLayout(metrics:new.metrics).layout(oldRequest),case .unsupported=try KaTeXLayout(metrics:old.metrics).layout(newRequest) else { return XCTFail("v2/v3 profile mixing accepted") }
    }
}
