import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Separate fixed typed controls. These establish C geometry, never B source acceptance.
final class FontStyleFixedNotationTests: XCTestCase {
    private func setup() throws -> (RegistrySnapshot,KaTeXFontProvider,NotationOrigin,SourceArchive) {
        let registry = try RegistrySnapshot.fontsF2()
        let owner = try KaTeXFontProvider(context:.fontStyles,selection:registry.fontStyleSelection())
        let source = SourceDocument(key:.init(documentID:"C08.fixed.style.geometry",revision:1),text:"x+a+b",profile:.katex019)
        return (registry,owner,.init(spans:[try source.span(0..<source.text.utf8.count)]),.init(primary:source))
    }
    func testFixedTypedStyleScopeRestoresAndTransparentRowsPreserveOuterSpacing() throws {
        let (registry,owner,origin,sources) = try setup();defer {try? owner.close()}
        let ids=(1...7).map { NodeID(rawValue:UInt32($0*907)) }
        let nodes:[NotationNode] = [
            .init(id:ids[0],kind:.atom(text:"x",role:.identifier,atomClass:.ordinary,variant:.italic),origin:origin),
            .init(id:ids[1],kind:.atom(text:"+",role:.symbol,atomClass:.binary,variant:.normal),origin:origin),
            .init(id:ids[2],kind:.atom(text:"a",role:.identifier,atomClass:.ordinary,variant:.italic),origin:origin),
            .init(id:ids[3],kind:.row([ids[1],ids[2]]),origin:origin,mathStyle:.script),
            .init(id:ids[4],kind:.atom(text:"+",role:.symbol,atomClass:.binary,variant:.normal),origin:origin),
            .init(id:ids[5],kind:.atom(text:"b",role:.identifier,atomClass:.ordinary,variant:.italic),origin:origin),
            .init(id:ids[6],kind:.row([ids[0],ids[3],ids[4],ids[5]]),origin:origin)]
        let document = try ValidatedNotationDocument(.init(sources:sources,registry:registry.identity,mode:.inline,
            producer:.manualContractFixture(id:"C08.fixed.style-not-source"),root:ids[6],nodes:nodes,atomContractRevision:FontStyleContract.revision))
        let request = try LayoutRequest(notation:document,profile:owner.context.layoutProfile,nominalSize:DrawingPoints(20),resources:owner.closure)
        guard case .laidOut(let result) = try KaTeXLayout(metrics:owner.metrics).layout(request) else { return XCTFail("Fixed style unavailable") }
        let runs = result.displayList.operations.compactMap { op -> GlyphRun? in if case .glyphs(let run)=op { run } else { nil } }
        XCTAssertEqual(runs.map(\.pointSize.value),[20,14,14,20,20])
        // Script-local binary spacing is tight, then outer text style restores 4mu on both sides of +.
        let x=try XCTUnwrap(KaTeXMetrics.character(120,face:.mathItalic)),a=try XCTUnwrap(KaTeXMetrics.character(97,face:.mathItalic))
        let b=try XCTUnwrap(KaTeXMetrics.character(98,face:.mathItalic)),plus=try XCTUnwrap(KaTeXMetrics.character(43,face:.main))
        let expected=(x.advance+x.italic+b.advance+b.italic+plus.advance)*20+(a.advance+a.italic+plus.advance)*14+2*4.0/18*20
        XCTAssertEqual(result.displayList.metrics.advance.value,expected,accuracy:0.0000001)
    }
    func testFixedNestedScriptStylesAndNewBoundedScriptRoot() throws {
        let (registry,owner,origin,sources) = try setup();defer {try? owner.close()}
        let x=NodeID(rawValue:4001),upper=NodeID(rawValue:29),scripts=NodeID(rawValue:8001),root=NodeID(rawValue:6)
        let nodes:[NotationNode] = [
            .init(id:x,kind:.atom(text:"x",role:.identifier,atomClass:.ordinary,variant:.italic),origin:origin),
            .init(id:upper,kind:.atom(text:"a",role:.identifier,atomClass:.ordinary,variant:.italic),origin:origin),
            .init(id:scripts,kind:.scripts(base:x,lower:nil,upper:upper,placement:.side),origin:origin),
            .init(id:root,kind:.radical(radicand:scripts,index:nil),origin:origin,mathStyle:.script)]
        let document = try ValidatedNotationDocument(.init(sources:sources,registry:registry.identity,mode:.display,
            producer:.manualContractFixture(id:"C08.fixed.script-root-not-source"),root:root,nodes:nodes,atomContractRevision:FontStyleContract.revision))
        guard case .laidOut(let result) = try KaTeXLayout(metrics:owner.metrics).layout(.init(notation:document,profile:owner.context.layoutProfile,
            nominalSize:DrawingPoints(20),resources:owner.closure)) else { return XCTFail("Script root unavailable") }
        let sizes=result.displayList.operations.compactMap { op -> Double? in if case .glyphs(let run)=op {run.pointSize.value}else{nil} }
        XCTAssertEqual(sizes,[14,10])
        XCTAssertGreaterThan(result.displayList.metrics.ascent.value,0)
        XCTAssertEqual(result.displayList.metrics.mathAxis.value,3.5,accuracy:0.0000001)
    }
}
