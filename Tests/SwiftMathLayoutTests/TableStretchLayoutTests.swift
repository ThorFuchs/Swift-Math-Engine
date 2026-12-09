import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Actual selected B v2 source -> C v2; Core/D drawing are separate operations.
final class TableStretchLayoutTests: XCTestCase {
    private var sequence=0
    private let additions:[TableEnvironment]=[.matrixStar,.pmatrixStar,.bmatrixStar,.BmatrixStar,.vmatrixStar,.VmatrixStar,.subarray,.aligned,.gathered,.alignedat]
    private struct SourceRecord:Encodable {let request:CompileRequest;let outcome:CompileOutcome}
    private func emit<T:Encodable>(_ value:T,_ stage:String)throws {
        guard let path=ProcessInfo.processInfo.environment["RHOE_C12_T2_EVIDENCE_DIR"] else {return}
        let dir=URL(fileURLWithPath:path).appendingPathComponent(name.replacingOccurrences(of:"/",with:"_"))
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true);sequence+=1
        try InspectionEncoding.encode(value).write(to:dir.appendingPathComponent("\(sequence)-\(stage).json"))
    }
    private func compile(_ text:String,_ registry:RegistrySnapshot,_ mode:MathMode)throws->CompileOutcome {
        let request=try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"C12.T2.live",revision:1),text:text,profile:.katex019)),registry:registry.identity,mode:mode)
        let result=try TeXCompiler(registry:registry).compile(request);try emit(SourceRecord(request:request,outcome:result),"source");return result
    }
    private func doc(_ text:String,_ registry:RegistrySnapshot,_ mode:MathMode)throws->ValidatedNotationDocument {
        guard case .compiled(let value)=try compile(text,registry,mode) else {throw ContractError.invalid("Required T2 source rejected: "+text)}
        XCTAssertEqual(value.schemaVersion,TableContract.schemaVersion);XCTAssertEqual(value.draft.sources.primary.text,text)
        XCTAssertEqual(value.draft.registry,registry.identity);XCTAssertEqual(value.draft.mode,mode)
        XCTAssertEqual(value.draft.producer,.compatibilityCompiler(revision:TeXCompiler(registry:registry).producerRevision))
        for n in value.draft.nodes {try value.draft.sources.validate(n.origin)}
        return value
    }
    private func owner(_ registry:RegistrySnapshot,_ context:KaTeXPreparationContext = .tablesStretch)throws->KaTeXFontProvider {
        try .init(context:context,operatorSelection:registry.operatorDelimiterSelection(),tableSelection:registry.tableSelection())
    }
    private func layout(_ document:ValidatedNotationDocument,_ size:Double,_ p:KaTeXFontProvider)throws->LayoutResult {
        guard case .prepared(let receipt)=try p.prepare(.init(profile:p.context.layoutProfile,resources:p.closure)),receipt.providerRevision==p.producerRevision else {throw ContractError.invalid("T2 preparation unavailable")}
        let request=try LayoutRequest(notation:document,profile:p.context.layoutProfile,nominalSize:DrawingPoints(size),resources:p.closure)
        guard case .laidOut(let value)=try KaTeXLayout(metrics:p.metrics).layout(request) else {throw ContractError.invalid("T2 layout unavailable: "+document.draft.sources.primary.text)}
        XCTAssertEqual(value.request,request);XCTAssertEqual(value.displayList.resources,p.closure)
        XCTAssertEqual(value.displayList.producer,.layoutEngine(revision:KaTeXLayout(metrics:p.metrics).producerRevision))
        XCTAssertEqual(Set(value.displayList.knownNodes),Set(document.draft.nodes.map(\.id)));try emit(value,"layout-not-drawn");return value
    }
    private func source(_ e:TableEnvironment,_ body:String,option:String="",pairs:Int=1)->String {
        let argument=e == .subarray ? "{c}":(e == .alignedat ? "{\(pairs)}":option)
        return "\\begin{\(e.rawValue)}"+argument+body+"\\end{\(e.rawValue)}"
    }
    private func table(_ document:ValidatedNotationDocument)throws->(rows:[[NodeID]],intent:TableIntent) {
        try XCTUnwrap(document.draft.nodes.compactMap {if case .table(let r,let i)=$0.kind {return (rows:r,intent:i)};return nil}.first)
    }
    private func runs(_ value:LayoutResult)->[GlyphRun] {value.displayList.operations.compactMap {if case .glyphs(let r)=$0 {return r};return nil}}
    private func subtree(_ id:NodeID,_ document:ValidatedNotationDocument)throws->Set<NodeID> {
        let nodes=Dictionary(uniqueKeysWithValues:document.draft.nodes.map {($0.id,$0)});var todo=[id],seen=Set<NodeID>()
        while let id=todo.popLast() {guard seen.insert(id).inserted,let n=nodes[id] else {throw ContractError.invalid("Invalid actual T2 cell tree")};todo+=n.kind.children};return seen
    }
    private func physical(_ a:LayoutResult,_ b:LayoutResult) {
        XCTAssertEqual(a.displayList.metrics,b.displayList.metrics);XCTAssertEqual(a.displayList.resources,b.displayList.resources)
        let x=runs(a),y=runs(b);XCTAssertEqual(x.count,y.count);XCTAssertEqual(a.displayList.operations.count,b.displayList.operations.count)
        for (p,q) in zip(x,y) {XCTAssertEqual(p.font,q.font);XCTAssertEqual(p.pointSize,q.pointSize);XCTAssertEqual(p.glyphs,q.glyphs)}
    }
    func testAllTenActivatedNamesUseRealBAndNewCContextBothModesAt20And40() throws {
        let r=try RegistrySnapshot.tablesStretch(),p=try owner(r);defer {try? p.close()}
        XCTAssertEqual(Set(try r.tableSelection().environments),Set(TableEnvironment.primary+additions))
        XCTAssertEqual(p.producerRevision,KaTeXFontProvider.tableStretchRevision);XCTAssertEqual(p.metrics.producerRevision,KaTeXMetrics.tableStretchRevision)
        for e in additions {for mode in [MathMode.inline,.display] {
            let body=(e == .subarray || e == .gathered) ? #"a\\b"#:#"a&b\\c&d"#
            let d=try doc(source(e,body),r,mode),t=try table(d);XCTAssertEqual(t.intent.environment,e)
            XCTAssertEqual(d.draft.producer,.compatibilityCompiler(revision:"W13.B.TeX.tables.v2"))
            let a=try layout(d,20,p),b=try layout(d,40,p);XCTAssertEqual(a.displayList.profile,.rhoeTeXTableV2)
            XCTAssertEqual(a.displayList.producer,.layoutEngine(revision:KaTeXLayout.tableStretchRevision))
            XCTAssertEqual(b.displayList.metrics.advance.value,2*a.displayList.metrics.advance.value,accuracy:1e-8)
            XCTAssertEqual(b.displayList.metrics.ascent.value,2*a.displayList.metrics.ascent.value,accuracy:1e-8)
            XCTAssertEqual(b.displayList.metrics.descent.value,2*a.displayList.metrics.descent.value,accuracy:1e-8)
            XCTAssertEqual(a.displayList.operations.count,b.displayList.operations.count)
        }}
    }
    func testEveryStarredLCROptionUsesActualColumnMaximaAndDefaultCenter() throws {
        let r=try RegistrySnapshot.tablesStretch(),p=try owner(r);defer {try? p.close()}
        let cells=["a","bb","ccc","d"]
        for size in [20.0,40.0] {
            let controls=try cells.map {try layout(doc($0,r,.inline),size,p)}
            let widths=controls.map {$0.displayList.metrics.advance.value},columns=[max(widths[0],widths[2]),max(widths[1],widths[3])]
            for e in additions.filter(\.isStarred) {for (option,fraction,alignment) in [("l",0.0,TableColumnAlignment.left),("c",0.5,.center),("r",1.0,.right)] {
                let d=try doc(source(e,#"a&bb\\ccc&d"#,option:"[\(option)]"),r,.inline),t=try table(d),x=try layout(d,size,p)
                XCTAssertEqual(t.intent.columnAlignments,[alignment,alignment])
                for row in 0..<2 {for col in 0..<2 {
                    let i=row*2+col,ids=try subtree(t.rows[row][col],d)
                    let actual=runs(x).filter {$0.node.map(ids.contains)==true},control=runs(controls[i])
                    let first=try XCTUnwrap(actual.first?.glyphs.first),base=try XCTUnwrap(control.first?.glyphs.first)
                    // Fences contribute a shared left offset, measured from the
                    // actual first column's widest row rather than a guessed GID.
                    let widestRow=widths[0] >= widths[2] ? 0:1
                    let widestIDs=try subtree(t.rows[widestRow][0],d)
                    let left=try XCTUnwrap(runs(x).first {$0.node.map(widestIDs.contains)==true}?.glyphs.first).position.x.value
                    let x0=left+(col==0 ? 0:columns[0]+size)+fraction*(columns[col]-widths[i])
                    XCTAssertEqual(first.position.x.value-base.position.x.value,x0,accuracy:1e-8)
                }}
            }
                let a=try layout(doc(source(e,"a&b"),r,.inline),size,p)
                let b=try layout(doc(source(e,"a&b",option:"[c]"),r,.inline),size,p);physical(a,b)
            }
        }
    }
    func testAlignedOrdinaryPrefixesSupplyGlueAndOnlyAlignedHasInterpairQuad() throws {
        let r=try RegistrySnapshot.tablesStretch(),p=try owner(r);defer {try? p.close()}
        for mode in [MathMode.inline,.display] {for size in [20.0,40.0] {
            let controls=try ["a","{}=b","c","{}+d"].map {try layout(doc("\\displaystyle "+$0,r,mode),size,p)}
            let sum=controls.reduce(0.0) {$0+$1.displayList.metrics.advance.value}
            for e in [TableEnvironment.aligned,.alignedat] {
                let d=try doc(source(e,"a&=b&c&+d",pairs:2),r,mode),t=try table(d),x=try layout(d,size,p)
                XCTAssertEqual(t.intent.columnAlignments,[.right,.left,.right,.left])
                XCTAssertEqual(x.displayList.metrics.advance.value,sum+(e == .aligned ? size:0),accuracy:1e-8)
                let prefixes=d.draft.nodes.filter {n in if case .group=n.kind {return n.origin.recipeID==TableContract.alignmentPrefixRecipeID};return false}
                XCTAssertEqual(prefixes.count,2);XCTAssertEqual(Set(prefixes.map(\.id)).count,2)
                for n in prefixes {
                    XCTAssertTrue(n.origin.spans.allSatisfy {$0.start==$0.end})
                    guard case .group(let id)=n.kind,let child=d.draft.nodes.first(where:{$0.id==id}),case .row(let children)=child.kind else {return XCTFail("Prefix must be actual ordinary empty group")};XCTAssertTrue(children.isEmpty)
                }
                for column in [1,3] {
                    let ids=try subtree(t.rows[0][column],d);XCTAssertEqual(prefixes.filter {ids.contains($0.id)}.count,1)
                    let actual=try XCTUnwrap(runs(x).first {$0.node.map(ids.contains)==true}?.glyphs.first)
                    let control=try XCTUnwrap(runs(controls[column]).first?.glyphs.first)
                    let preceding=controls.prefix(column).reduce(0.0) {$0+$1.displayList.metrics.advance.value}
                    XCTAssertEqual(actual.position.x.value,preceding+control.position.x.value+(e == .aligned && column==3 ? size:0),accuracy:1e-8)
                }
            }
        }}
    }
    func testAlignmentJotEmptyRowAndTrailingBreakPoliciesAreDistinctFromMatrices() throws {
        let r=try RegistrySnapshot.tablesStretch(),p=try owner(r);defer {try? p.close()}
        for e in [TableEnvironment.aligned,.alignedat,.gathered] {for mode in [MathMode.inline,.display] {
            let d=try doc(source(e,#"a\\b"#),r,mode)
            for size in [20.0,40.0] {
                let x=try layout(d,size,p);XCTAssertEqual(x.displayList.metrics.ascent.value,1.6*size,accuracy:1e-8);XCTAssertEqual(x.displayList.metrics.descent.value,1.1*size,accuracy:1e-8)
                let y=runs(x).compactMap {$0.glyphs.first?.position.y.value};XCTAssertEqual(y.count,2)
                XCTAssertEqual(y[0],0.76*size,accuracy:1e-8);XCTAssertEqual(y[1],-0.74*size,accuracy:1e-8)
            }
            let empty=try doc(source(e,""),r,mode),t=try table(empty);XCTAssertEqual(t.rows.count,1);XCTAssertEqual(t.intent.columnAlignments.count,1)
            let x=try layout(empty,20,p);XCTAssertTrue(x.displayList.operations.isEmpty);XCTAssertEqual(x.displayList.metrics.ascent.value,17,accuracy:1e-8);XCTAssertEqual(x.displayList.metrics.descent.value,7,accuracy:1e-8)
            let trailing=try doc(source(e,#"a\\"#),r,mode);XCTAssertEqual(try table(trailing).rows.count,1)
        }}
    }
    func testSubarrayUsesAbsoluteScriptCellsInLimitsAndBothAlignments() throws {
        let r=try RegistrySnapshot.tablesStretch(),p=try owner(r);defer {try? p.close()}
        for mode in [MathMode.inline,.display] {for input in [#"\begin{subarray}{l}a\\bb\end{subarray}"#,#"\begin{subarray}{c}a\\bb\end{subarray}"#,#"\scriptscriptstyle\begin{subarray}{c}a\\b\end{subarray}"#] {
            let d=try doc(input,r,mode),t=try table(d);XCTAssertEqual(t.intent.cellStyle,.script);XCTAssertEqual(t.intent.columnAlignments.count,1)
            let x=try layout(d,20,p);XCTAssertFalse(runs(x).isEmpty);XCTAssertTrue(runs(x).allSatisfy {abs($0.pointSize.value-14)<1e-10})
        }}
        let d=try doc(#"\sum_{\begin{subarray}{c}i=1\\j=2\end{subarray}}"#,r,.display)
        let t=try table(d),ids=try subtree(t.rows[0][0],d).union(subtree(t.rows[1][0],d)),x=try layout(d,20,p)
        XCTAssertTrue(runs(x).filter {$0.node.map(ids.contains)==true}.allSatisfy {abs($0.pointSize.value-14)<1e-10})
        XCTAssertTrue(runs(x).contains {$0.font==KaTeXFace.size2.fontID})
    }
    func testNestedAndLocalScopesKeepDisplayCellsAndDoNotLeakOuterFont() throws {
        let r=try RegistrySnapshot.tablesStretch(),p=try owner(r);defer {try? p.close()}
        let plain=source(.aligned,"AB&AB"),a=try layout(doc(plain,r,.inline),20,p)
        let b=try layout(doc("\\mathit{"+plain+"}",r,.inline),20,p);physical(a,b)
        let scoped=try doc(source(.aligned,#"\scriptstyle a&b"#),r,.inline),t=try table(scoped),x=try layout(scoped,20,p)
        for (column,expected) in [(0,14.0),(1,20.0)] {
            let ids=try subtree(t.rows[0][column],scoped),rr=runs(x).filter {$0.node.map(ids.contains)==true}
            XCTAssertFalse(rr.isEmpty);XCTAssertTrue(rr.allSatisfy {abs($0.pointSize.value-expected)<1e-10})
        }
        let nested=try doc(#"\begin{aligned}a&\begin{pmatrix*}[r]a&bb\\c&d\end{pmatrix*}\\b&\left(c\middle|d\right)\end{aligned}"#,r,.display)
        for size in [20.0,40.0] {let n=try layout(nested,size,p);XCTAssertTrue(n.displayList.metrics.advance.value.isFinite);XCTAssertFalse(n.displayList.operations.isEmpty)}
    }
    func testFinitePairCountsOddWidthsAndRejectedSourceRemainBounded() throws {
        let r=try RegistrySnapshot.tablesStretch(),p=try owner(r);defer {try? p.close()}
        let d=try doc(source(.alignedat,"a&b&c",pairs:2),r,.display),t=try table(d)
        XCTAssertEqual(t.intent.alignmentPairs,2);XCTAssertEqual(t.intent.columnAlignments.count,3);_ = try layout(d,20,p)
        for input in [#"\begin{subarray}{r}a\end{subarray}"#,#"\begin{subarray}{l}a&b\end{subarray}"#,#"\begin{gathered}a&b\end{gathered}"#,#"\begin{alignedat}{0}a&b\end{alignedat}"#,#"\begin{alignedat}{1}a&b&c\end{alignedat}"#] {
            guard case .rejected=try compile(input,r,.inline) else {return XCTFail("Invalid finite source was not explicitly rejected")}
        }
        let primary=try RegistrySnapshot.tablesPrimary()
        for e in additions {let input=source(e,(e == .subarray || e == .gathered) ? "a":"a&b");guard case .rejected=try compile(input,primary,.inline) else {return XCTFail("Primary selection activated T2")}}
        XCTAssertThrowsError(try owner(r,.tablesPrimary))
    }
    func testEveryPrimaryFamilyConservesGeometryAcrossTheDistinctNewSelection() throws {
        let r=try RegistrySnapshot.tablesStretch(),old=try RegistrySnapshot.tablesPrimary(),p=try owner(r),q=try owner(old,.tablesPrimary)
        defer {try? p.close();try? q.close()}
        XCTAssertEqual(q.producerRevision,KaTeXFontProvider.tableRevision);XCTAssertEqual(q.context.layoutProfile,.rhoeTeXTableV1)
        for e in TableEnvironment.primary {for mode in [MathMode.inline,.display] {
            let preamble=e.isArray ? "{cr}":"",input="\\begin{\(e.rawValue)}"+preamble+#"a&b\\c&d"#+"\\end{\(e.rawValue)}"
            let a=try doc(input,old,mode),b=try doc(input,r,mode)
            for size in [20.0,40.0] {physical(try layout(a,size,q),try layout(b,size,p))}
        }}
    }
}
