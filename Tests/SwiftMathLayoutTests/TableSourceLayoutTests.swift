import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Live B source -> actual C provider/layout. Drawing/Core remain separate stages.
final class TableSourceLayoutTests: XCTestCase {
    private var sequence = 0
    private struct CompilationRecord: Encodable { let request: CompileRequest; let outcome: CompileOutcome }
    private func emit<T:Encodable>(_ value:T,_ stage:String) throws {
        guard let path=ProcessInfo.processInfo.environment["RHOE_C12_EVIDENCE_DIR"] else {return}
        let folder=URL(fileURLWithPath:path).appendingPathComponent(name.replacingOccurrences(of:"/",with:"_"))
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        sequence+=1
        try InspectionEncoding.encode(value).write(to:folder.appendingPathComponent(String(sequence)+"-"+stage+".json"))
    }
    private func compile(_ source:String,registry:RegistrySnapshot,mode:MathMode) throws -> CompileOutcome {
        let request=try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"C12.live-source",revision:1),
            text:source,profile:.katex019)),registry:registry.identity,mode:mode)
        let result=try TeXCompiler(registry:registry).compile(request)
        try emit(CompilationRecord(request:request,outcome:result),"source")
        return result
    }
    private func document(_ source:String,registry:RegistrySnapshot,mode:MathMode) throws -> ValidatedNotationDocument {
        guard case .compiled(let doc)=try compile(source,registry:registry,mode:mode) else {
            throw ContractError.invalid("Required table source did not compile: "+source)
        }
        XCTAssertEqual(doc.draft.sources.primary.text,source);XCTAssertEqual(doc.draft.registry,registry.identity)
        XCTAssertEqual(doc.draft.mode,mode)
        XCTAssertEqual(doc.draft.producer,.compatibilityCompiler(revision:TeXCompiler(registry:registry).producerRevision))
        for node in doc.draft.nodes {try doc.draft.sources.validate(node.origin)}
        let nodes=Dictionary(uniqueKeysWithValues:doc.draft.nodes.map {($0.id,$0)})
        XCTAssertNotNil(nodes[doc.draft.root])
        XCTAssertTrue(nodes.values.allSatisfy {n in n.kind.children.allSatisfy {nodes[$0] != nil}})
        return doc
    }
    private func owner(_ registry:RegistrySnapshot) throws -> KaTeXFontProvider {
        try .init(context:.tablesPrimary,operatorSelection:registry.operatorDelimiterSelection(),tableSelection:registry.tableSelection())
    }
    private func layout(_ doc:ValidatedNotationDocument,_ size:Double,_ owner:KaTeXFontProvider) throws -> LayoutResult {
        let preparation=try owner.prepare(.init(profile:owner.context.layoutProfile,resources:owner.closure))
        guard case .prepared(let receipt)=preparation else {throw ContractError.invalid("Actual provider preparation failed")}
        XCTAssertEqual(receipt.providerRevision,owner.producerRevision)
        let request=try LayoutRequest(notation:doc,profile:owner.context.layoutProfile,nominalSize:DrawingPoints(size),resources:owner.closure)
        guard case .laidOut(let result)=try KaTeXLayout(metrics:owner.metrics).layout(request) else {
            throw ContractError.invalid("Required actual C table layout unavailable: "+doc.draft.sources.primary.text)
        }
        XCTAssertEqual(result.request,request);XCTAssertEqual(result.displayList.resources,owner.closure)
        XCTAssertEqual(result.displayList.producer,.layoutEngine(revision:KaTeXLayout(metrics:owner.metrics).producerRevision))
        let ids=Set(doc.draft.nodes.map(\.id));XCTAssertEqual(Set(result.displayList.knownNodes),ids)
        XCTAssertTrue(runs(result).allSatisfy {$0.node.map(ids.contains) == true})
        try emit(result,"layout-not-drawn")
        return result
    }
    private func runs(_ result:LayoutResult)->[GlyphRun] {
        result.displayList.operations.compactMap {if case .glyphs(let run)=$0 {return run};return nil}
    }
    private func tables(_ doc:ValidatedNotationDocument)->[(rows:[[NodeID]],intent:TableIntent)] {
        doc.draft.nodes.compactMap {if case .table(let rows,let intent)=$0.kind {return (rows,intent)};return nil}
    }
    private func subtree(_ root:NodeID,_ doc:ValidatedNotationDocument) throws -> Set<NodeID> {
        let nodes=Dictionary(uniqueKeysWithValues:doc.draft.nodes.map {($0.id,$0)})
        var todo=[root],seen=Set<NodeID>()
        while let id=todo.popLast() {guard seen.insert(id).inserted,let node=nodes[id] else {throw ContractError.invalid("Invalid actual cell tree")};todo+=node.kind.children}
        return seen
    }
    private func source(_ environment:TableEnvironment,_ body:String,preamble:String="cr")->String {
        "\\begin{\(environment.rawValue)}"+(environment.isArray ? "{\(preamble)}":"")+body+"\\end{\(environment.rawValue)}"
    }
    func testAllThirteenPrimaryNamesUseRealSourceProviderAndLayoutInBothModesAt20And40() throws {
        let registry=try RegistrySnapshot.tablesPrimary(),provider=try owner(registry);defer {try? provider.close()}
        XCTAssertEqual(Set(try registry.tableSelection().environments),Set(TableEnvironment.primary))
        XCTAssertEqual(provider.producerRevision,KaTeXFontProvider.tableRevision)
        XCTAssertEqual(provider.metrics.producerRevision,KaTeXMetrics.tableRevision)
        for e in TableEnvironment.primary {for mode in [MathMode.inline,.display] {
            let doc=try document(source(e,#"a&b\\c&d"#),registry:registry,mode:mode)
            XCTAssertEqual(doc.schemaVersion,TableContract.schemaVersion);XCTAssertEqual(doc.draft.atomContractRevision,TableContract.revision)
            let table=try XCTUnwrap(tables(doc).first);XCTAssertEqual(table.intent.environment,e)
            XCTAssertEqual(table.rows.count,2);XCTAssertEqual(table.intent.columnAlignments.count,2)
            XCTAssertEqual(Set(table.rows.flatMap {$0}).count,4)
            let a=try layout(doc,20,provider),b=try layout(doc,40,provider)
            XCTAssertEqual(a.displayList.profile,.rhoeTeXTableV1)
            XCTAssertEqual(b.displayList.metrics.advance.value,2*a.displayList.metrics.advance.value,accuracy:1e-8)
            XCTAssertEqual(b.displayList.metrics.ascent.value,2*a.displayList.metrics.ascent.value,accuracy:1e-8)
            XCTAssertEqual(b.displayList.metrics.descent.value,2*a.displayList.metrics.descent.value,accuracy:1e-8)
            XCTAssertEqual(a.displayList.operations.count,b.displayList.operations.count)
            for (x,y) in zip(runs(a),runs(b)) {
                XCTAssertEqual(x.node,y.node);XCTAssertEqual(x.font,y.font);XCTAssertEqual(x.glyphs.map(\.glyph),y.glyphs.map(\.glyph))
                XCTAssertEqual(y.pointSize.value,2*x.pointSize.value,accuracy:1e-10)
                for (p,q) in zip(x.glyphs,y.glyphs) {XCTAssertEqual(q.position.x.value,2*p.position.x.value,accuracy:1e-8);XCTAssertEqual(q.position.y.value,2*p.position.y.value,accuracy:1e-8)}
            }
        }}
    }
    func testMatrixPositionsFollowIndependentMeasuredCellsAndPinnedStrutAxisEquations() throws {
        let registry=try RegistrySnapshot.tablesPrimary(),provider=try owner(registry);defer {try? provider.close()}
        let cells=["a","bb","ccc","d"]
        for mode in [MathMode.inline,.display] {for size in [20.0,40.0] {
            let controls=try cells.map {try layout(document($0,registry:registry,mode:.inline),size,provider)}
            let doc=try document(source(.matrix,#"a&bb\\ccc&d"#),registry:registry,mode:mode)
            let table=try XCTUnwrap(tables(doc).first),result=try layout(doc,size,provider)
            let m=controls.map { $0.displayList.metrics },w=[max(m[0].advance.value,m[2].advance.value),max(m[1].advance.value,m[3].advance.value)]
            let h=[max(0.84*size,m[0].ascent.value,m[1].ascent.value),max(0.84*size,m[2].ascent.value,m[3].ascent.value)]
            let d=[max(0.36*size,m[0].descent.value,m[1].descent.value),max(0.36*size,m[2].descent.value,m[3].descent.value)]
            let total=h[0]+d[0]+h[1]+d[1],offset=total/2+0.25*size
            let y=[offset-h[0],offset-h[0]-d[0]-h[1]]
            XCTAssertEqual(result.displayList.metrics.advance.value,w[0]+size+w[1],accuracy:1e-9)
            XCTAssertEqual(result.displayList.metrics.ascent.value,offset,accuracy:1e-9)
            XCTAssertEqual(result.displayList.metrics.descent.value,total-offset,accuracy:1e-9)
            for r in 0..<2 {for c in 0..<2 {
                let i=r*2+c,ids=try subtree(table.rows[r][c],doc)
                let actual=runs(result).filter {$0.node.map(ids.contains)==true},control=runs(controls[i])
                let x=(c==0 ? 0:w[0]+size)+(w[c]-m[i].advance.value)/2
                XCTAssertEqual(actual.count,control.count)
                for (a,b) in zip(actual,control) {
                    XCTAssertEqual(a.font,b.font);XCTAssertEqual(a.pointSize,b.pointSize);XCTAssertEqual(a.glyphs.map(\.glyph),b.glyphs.map(\.glyph))
                    for (p,q) in zip(a.glyphs,b.glyphs) {XCTAssertEqual(p.position.x.value,q.position.x.value+x,accuracy:1e-9);XCTAssertEqual(p.position.y.value,q.position.y.value+y[r],accuracy:1e-9)}
                }
            }}
        }}
    }
    func testCellFontResetAndAbsoluteStyleDoNotLeakToOtherCells() throws {
        let registry=try RegistrySnapshot.tablesPrimary(),provider=try owner(registry);defer {try? provider.close()}
        let plain=source(.matrix,"AB&AB"),wrapped="\\mathit{"+plain+"}"
        let a=try layout(document(plain,registry:registry,mode:.display),20,provider)
        let b=try layout(document(wrapped,registry:registry,mode:.display),20,provider)
        XCTAssertEqual(a.displayList.metrics,b.displayList.metrics)
        for (x,y) in zip(runs(a),runs(b)) {XCTAssertEqual(x.font,y.font);XCTAssertEqual(x.glyphs.map(\.glyph),y.glyphs.map(\.glyph))}
        let local=try document(source(.matrix,#"\mathit{AB}&AB"#),registry:registry,mode:.inline)
        let t=try XCTUnwrap(tables(local).first),result=try layout(local,20,provider)
        let first=try subtree(t.rows[0][0],local),second=try subtree(t.rows[0][1],local)
        XCTAssertFalse(runs(result).filter {$0.node.map(first.contains)==true}.isEmpty)
        XCTAssertFalse(runs(result).filter {$0.node.map(second.contains)==true}.isEmpty)
        XCTAssertTrue(runs(result).filter {$0.node.map(first.contains)==true}.allSatisfy {$0.font==KaTeXFace.mainItalic.fontID})
        XCTAssertTrue(runs(result).filter {$0.node.map(second.contains)==true}.allSatisfy {$0.font==KaTeXFace.mathItalic.fontID})
        for (input,expectedSize) in [(#"\scriptstyle "#+source(.matrix,"a&b"),20.0),
                                     (#"\scriptscriptstyle "#+source(.smallmatrix,"a&b"),14.0)] {
            let x=try layout(document(input,registry:registry,mode:.display),20,provider)
            XCTAssertFalse(runs(x).isEmpty);XCTAssertTrue(runs(x).allSatisfy {abs($0.pointSize.value-expectedSize)<1e-10})
        }
    }
    func testEmptyPaddingTrailingRowsAndUnusedPreamblePreserveActualCellOrigins() throws {
        let registry=try RegistrySnapshot.tablesPrimary(),provider=try owner(registry);defer {try? provider.close()}
        let controls:[(String,Int,Int)]=[(source(.matrix,""),0,0),(source(.matrix,"{}"),1,1),
            (source(.matrix,"&"),1,2),(source(.matrix,#"a\\"#),1,1),(source(.matrix,#"a\\\\b"#),3,1),
            (source(.array,"a",preamble:"lcr"),1,1)]
        for (input,rows,cols) in controls {
            let doc=try document(input,registry:registry,mode:.inline),table=try XCTUnwrap(tables(doc).first)
            XCTAssertEqual(table.rows.count,rows);XCTAssertEqual(table.intent.columnAlignments.count,cols)
            let result=try layout(doc,20,provider)
            if rows==0 {XCTAssertEqual(result.displayList.metrics.advance.value,0);XCTAssertEqual(result.displayList.metrics.ascent.value,0);XCTAssertTrue(result.displayList.operations.isEmpty)}
        }
        let doc=try document(source(.matrix,#"a&b\\c"#),registry:registry,mode:.display),table=try XCTUnwrap(tables(doc).first)
        XCTAssertEqual(table.rows.map(\.count),[2,2]);XCTAssertEqual(Set(table.rows.flatMap {$0}).count,4)
        let padding=try XCTUnwrap(doc.draft.nodes.first {$0.id==table.rows[1][1]})
        XCTAssertEqual(padding.origin.recipeID,TableContract.paddingRecipeID);XCTAssertTrue(padding.origin.spans.allSatisfy {$0.start==$0.end})
        guard case .row(let children)=padding.kind else {return XCTFail("Padding is not empty row root")};XCTAssertTrue(children.isEmpty)
        let result=try layout(doc,20,provider);XCTAssertFalse(runs(result).contains {$0.node==padding.id})
    }
    func testCellBoundariesKeepUnaryBinarySpacingLocal() throws {
        let registry=try RegistrySnapshot.tablesPrimary(),provider=try owner(registry);defer {try? provider.close()}
        for mode in [MathMode.inline,.display] {for size in [20.0,40.0] {
            let single=try layout(document("+",registry:registry,mode:.inline),size,provider)
            let table=try layout(document(source(.matrix,"+&+"),registry:registry,mode:mode),size,provider)
            XCTAssertEqual(table.displayList.metrics.advance.value,2*single.displayList.metrics.advance.value+size,accuracy:1e-10)
            let spaced=try layout(document("a+b",registry:registry,mode:.inline),size,provider)
            let pair=try layout(document(source(.matrix,"a+b&a+b"),registry:registry,mode:mode),size,provider)
            XCTAssertEqual(pair.displayList.metrics.advance.value,2*spaced.displayList.metrics.advance.value+size,accuracy:1e-10)
        }}
    }
    func testTallNestedTablesAndRealCellFencesKeepNearestOwnership() throws {
        let registry=try RegistrySnapshot.tablesPrimary(),provider=try owner(registry);defer {try? provider.close()}
        let inputs=[#"\begin{pmatrix}\frac{1}{x}&\begin{smallmatrix}a&b\\c&d\end{smallmatrix}\\\left(a\middle|b\right)&\sqrt{x}\end{pmatrix}"#,
                    #"\left(\begin{matrix}a&\left(b\middle|c\right)\end{matrix}\middle|d\right)"#]
        for input in inputs {for mode in [MathMode.inline,.display] {
            let doc=try document(input,registry:registry,mode:mode)
            for size in [20.0,40.0] {
                let result=try layout(doc,size,provider)
                XCTAssertGreaterThan(result.displayList.metrics.ascent.value,0);XCTAssertTrue(result.displayList.metrics.advance.value.isFinite)
                XCTAssertFalse(result.displayList.operations.isEmpty)
            }
            let middles=doc.draft.nodes.filter {$0.delimiterIntent?.side == .middle}
            XCTAssertFalse(middles.isEmpty)
            for middle in middles {
                guard let delimiter=middle.delimiterIntent,case .automatic(let owner,let participates)=delimiter.size else {return XCTFail("Missing actual middle owner")}
                XCTAssertTrue(participates);XCTAssertTrue(doc.draft.nodes.contains {$0.id==owner && $0.fenceIntent != nil})
            }
        }}
    }
    func testPrimarySelectionRejectsOldContextsReservedStretchAndCrossCellMiddles() throws {
        let registry=try RegistrySnapshot.tablesPrimary(),oldRegistry=try RegistrySnapshot.operatorsAndDelimiters()
        for e in TableEnvironment.primary {
            guard case .rejected=try compile(source(e,"a"),registry:oldRegistry,mode:.inline) else {return XCTFail("Old source context activated table")}
        }
        for input in [#"\begin{matrix*}[l]a&b\end{matrix*}"#,#"\begin{subarray}{l}a\end{subarray}"#,
                      #"\left(\begin{matrix}a\middle|b\end{matrix}\right)"#] {
            guard case .rejected=try compile(input,registry:registry,mode:.display) else {return XCTFail("Unselected/cross-boundary source was not explicitly rejected")}
        }
        XCTAssertThrowsError(try KaTeXFontProvider(context:.tablesPrimary,operatorSelection:registry.operatorDelimiterSelection()))
        XCTAssertThrowsError(try KaTeXFontProvider(context:.operatorsAndDelimitersV3,operatorSelection:oldRegistry.operatorDelimiterSelection(),tableSelection:registry.tableSelection()))
        let doc=try document(source(.matrix,"a"),registry:registry,mode:.inline)
        let old=try KaTeXFontProvider(context:.operatorsAndDelimitersV3,operatorSelection:oldRegistry.operatorDelimiterSelection());defer {try? old.close()}
        let request=try LayoutRequest(notation:doc,profile:.rhoeTeXOperatorDelimiterV3,nominalSize:DrawingPoints(20),resources:old.closure)
        guard case .unsupported=try KaTeXLayout(metrics:old.metrics).layout(request) else {return XCTFail("Table crossed old profile guard")}
    }
    func testTableSelectionConservesInheritedV3NonTableGeometry() throws {
        let registry=try RegistrySnapshot.tablesPrimary(),oldRegistry=try RegistrySnapshot.operatorsAndDelimiters()
        let current=try owner(registry),old=try KaTeXFontProvider(context:.operatorsAndDelimitersV3,operatorSelection:oldRegistry.operatorDelimiterSelection())
        defer {try? current.close();try? old.close()}
        let inputs=["a+b=c",#"\frac{a}{b}+\sqrt{x}"#,#"\sum_{i=1}^n i"#,#"\mathit{AB}+\sin x"#,
                    #"\left(a\middle|b\right)"#,#"\left(a\scriptstyle b\middle|c\right)"#]
        for input in inputs {for mode in [MathMode.inline,.display] {
            let a=try document(input,registry:oldRegistry,mode:mode),b=try document(input,registry:registry,mode:mode)
            XCTAssertEqual(a.draft.sources,b.draft.sources)
            for size in [20.0,40.0] {
                let x=try layout(a,size,old),y=try layout(b,size,current)
                XCTAssertEqual(x.displayList.metrics,y.displayList.metrics);XCTAssertEqual(x.displayList.resources,y.displayList.resources)
                let p=runs(x),q=runs(y);XCTAssertEqual(p.count,q.count)
                for (u,v) in zip(p,q) {XCTAssertEqual(u.font,v.font);XCTAssertEqual(u.pointSize,v.pointSize);XCTAssertEqual(u.glyphs,v.glyphs)}
                XCTAssertEqual(x.displayList.operations.count,y.displayList.operations.count)
            }
        }}
    }
}
