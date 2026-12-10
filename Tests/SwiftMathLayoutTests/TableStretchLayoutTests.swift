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
}
