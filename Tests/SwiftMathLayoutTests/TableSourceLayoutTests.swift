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
}
