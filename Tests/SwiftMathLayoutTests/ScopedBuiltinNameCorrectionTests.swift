import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
@testable import SwiftMathLayout

final class ScopedBuiltinNameCorrectionTests: XCTestCase {
    private func document(_ source: String, registry: RegistrySnapshot, mode: MathMode) throws -> ValidatedNotationDocument {
        let request = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"C09.scoped-name-followup",revision:1),text:source,profile:.katex019)),
            registry:registry.identity,mode:mode)
        guard case .compiled(let document) = try TeXCompiler(registry:registry).compile(request) else {
            throw ContractError.invalid("Scoped builtin source rejected: "+source)
        }
        XCTAssertEqual(document.draft.sources,request.sources)
        for node in document.draft.nodes { try document.draft.sources.validate(node.origin) }
        return document
    }
    /// Read actual rooted typed scopes; no command scanning or assumed node IDs.
    private func scopes(_ document: ValidatedNotationDocument) -> [NodeID:BuiltinNameScope] {
        let nodes=Dictionary(uniqueKeysWithValues:document.draft.nodes.map { ($0.id,$0) })
        var result:[NodeID:BuiltinNameScope]=[:],stack:[(NodeID,MathAlphabet?)]=[(document.draft.root,nil)]
        while let (id,inherited)=stack.popLast(),let node=nodes[id] {
            let active=node.fontScope ?? inherited
            result[id] = .init(alphabet:active)
            for child in node.kind.children { stack.append((child,active)) }
        }
        return result
    }

    func testAdmittedV7ReproducesAllEightOriginalAListsExactly() throws {
        struct Row: Decodable { let request:CompileRequest;let executions:[Execution] }
        struct Execution: Decodable {let layout:NativeOutcome}
        let path=C04Support.repository.appendingPathComponent("Coordination/W01/Outbox/C/C09/Reference/ScopedNameFix/A-scoped-records.json")
        let originals=try JSONDecoder().decode([Row].self,from:Data(contentsOf:path))
        XCTAssertEqual(originals.count,4)
        let registry=try RegistrySnapshot.operatorsAndDelimiters()
        let owner=try KaTeXFontProvider(context:.operatorsAndDelimiters,operatorSelection:registry.operatorDelimiterSelection())
        defer { try? owner.close() }
        var attempts=0
        for original in originals {
            XCTAssertEqual(original.request.registry,registry.identity)
            guard case .compiled(let document)=try TeXCompiler(registry:registry).compile(original.request) else { return XCTFail("Actual A source rejected") }
            for execution in original.executions {
                guard case .laidOut(let before)=execution.layout else { return XCTFail("A original lacked actual native layout") }
                XCTAssertEqual(document,before.request.notation)
                let request=try LayoutRequest(notation:document,profile:.rhoeTeXOperatorDelimiterV1,nominalSize:before.request.nominalSize,resources:owner.closure)
                guard case .laidOut(let after)=try KaTeXLayout(metrics:owner.metrics).layout(request) else { return XCTFail("Frozen admitted v7 failed") }
                XCTAssertEqual(after,before)
                XCTAssertEqual(after.displayList.producer,.layoutEngine(revision:KaTeXLayout.operatorDelimiterRevision))
                attempts += 1
            }
        }
        XCTAssertEqual(attempts,8)
    }

    /// Candidate Box measurements only: no changed list/card emitted as v7.
    func testCandidateSuppressesExactlyMeasuredLogInfCorrectionWithoutChangingRawOrPhysicalPlanes() throws {
        let registry=try RegistrySnapshot.operatorsAndDelimiters()
        let owner=try KaTeXFontProvider(context:.operatorsAndDelimiters,operatorSelection:registry.operatorDelimiterSelection())
        defer { try? owner.close() }
        for (input,expectedDifference,expectedBodyX) in [(#"\log"#,0.01389,1.4444466666666667),(#"\inf"#,0.07778,1.3055666666666667)] {
            for mode in [MathMode.inline,.display] {
                let document=try document(#"\mathit{"#+input+" x}",registry:registry,mode:mode)
                let node=try XCTUnwrap(document.draft.nodes.first { $0.operatorIntent?.definitionID == input })
                let intent=try XCTUnwrap(node.operatorIntent),scope=try XCTUnwrap(scopes(document)[node.id])
                XCTAssertEqual(scope.alphabet,.textItalic);XCTAssertEqual(scope.face,.mainRegular)
                for size in [20.0,40.0] {
                    let request=try LayoutRequest(notation:document,profile:.rhoeTeXOperatorDelimiterV1,nominalSize:DrawingPoints(size),resources:owner.closure)
                    let worker=Worker(request:request,metrics:owner.metrics),style=Style.explicit(mode == .display ? .display:.text)
                    let before=try worker.builtinName(intent,style:style,node:node,scope:scope,correction:.frozenV7)
                    let candidate=try worker.builtinName(intent,style:style,node:node,scope:scope,correction:.explicitTextItalic)
                    XCTAssertEqual((before.width-candidate.width)/size,expectedDifference,accuracy:1e-12)
                    XCTAssertEqual(candidate.width/size+1.0/6.0,expectedBodyX,accuracy:1e-12)
                    XCTAssertEqual(before.ink?.minX,candidate.ink?.minX)
                    XCTAssertEqual(before.height,candidate.height);XCTAssertEqual(before.depth,candidate.depth)
                    XCTAssertEqual(before.primitives.count,candidate.primitives.count)
                    for (a,b) in zip(before.primitives,candidate.primitives) {
                        guard case .glyph(let face1,let gid1,let size1,_,let y1,let id1)=a,
                              case .glyph(let face2,let gid2,let size2,_,let y2,let id2)=b else { return XCTFail("Name primitive changed kind") }
                        XCTAssertEqual(face1,face2);XCTAssertEqual(gid1,gid2);XCTAssertEqual(size1,size2)
                        XCTAssertEqual(y1,y2);XCTAssertEqual(id1,id2)
                    }
                }
            }
        }
        XCTAssertEqual(try XCTUnwrap(KaTeXMetrics.character(103,face:.main)).italic,0.01389)
        XCTAssertEqual(try XCTUnwrap(KaTeXMetrics.character(102,face:.main)).italic,0.07778)
    }

    func testCandidateAll40LabelsAndTypedScopeReplacementRestorationKeepPlainAndBoldPolicies() throws {
        let registry=try RegistrySnapshot.operatorsAndDelimiters()
        let owner=try KaTeXFontProvider(context:.operatorsAndDelimiters,operatorSelection:registry.operatorDelimiterSelection())
        defer { try? owner.close() }
        let definitions=OperatorDelimiterContract.operators.filter { $0.kind == .builtInName }
        XCTAssertEqual(definitions.count,40)
        for definition in definitions {
            for (source,expectedScope) in [(definition.input+" x",Optional<MathAlphabet>.none),
                (#"\mathit{"#+definition.input+" x}",.textItalic),
                (#"\mathit{\mathrm{"#+definition.input+"}x}",.roman),
                (#"\mathit{\boldsymbol{"#+definition.input+"}x}",.boldSymbol),
                (#"\boldsymbol{\mathit{"#+definition.input+"}x}",.textItalic)] {
                let document=try document(source,registry:registry,mode:.inline)
                let node=try XCTUnwrap(document.draft.nodes.first { $0.operatorIntent?.definitionID == definition.id })
                let scope=try XCTUnwrap(scopes(document)[node.id]);XCTAssertEqual(scope.alphabet,expectedScope)
                let request=try LayoutRequest(notation:document,profile:.rhoeTeXOperatorDelimiterV1,nominalSize:DrawingPoints(20),resources:owner.closure)
                let worker=Worker(request:request,metrics:owner.metrics),intent=try XCTUnwrap(node.operatorIntent)
                let before=try worker.builtinName(intent,style:.explicit(.text),node:node,scope:scope,correction:.frozenV7)
                let after=try worker.builtinName(intent,style:.explicit(.text),node:node,scope:scope,correction:.explicitTextItalic)
                let raw=try definition.logicalText.unicodeScalars.map { try XCTUnwrap(KaTeXMetrics.character($0.value,face:KaTeXFace(fontFace:scope.face))) }
                let expected=raw.reduce(0) { $0+$1.advance+(expectedScope == .textItalic ? 0:$1.italic) }*20
                XCTAssertEqual(after.width,expected,accuracy:1e-10)
                if expectedScope != .textItalic { XCTAssertEqual(before.width,after.width) }
            }
        }
        let restored=try document(#"\mathit{\log}\log x"#,registry:registry,mode:.inline)
        let operators=restored.draft.nodes.filter { $0.operatorIntent?.definition?.kind == .builtInName }
        XCTAssertEqual(operators.count,2)
        let scoped=scopes(restored)
        XCTAssertEqual(operators.compactMap { scoped[$0.id]?.alphabet }.count,1)
        XCTAssertEqual(scoped[operators[0].id]?.alphabet,.textItalic)
        XCTAssertNil(scoped[operators[1].id]?.alphabet)
    }

    func testOptInV2CorrectsActualAOriginsAndRejectsAdmittedV1ProfileMixing() throws {
        struct Row: Decodable { let request:CompileRequest;let executions:[Execution] }
        struct Execution: Decodable {let layout:NativeOutcome}
        struct Observation: Encodable {
            let source,mode:String;let size,expectedXEm,actualXEm,oldXEm:Double
            let result:LayoutResult
        }
        let registry=try RegistrySnapshot.operatorsAndDelimiters()
        let owner=try KaTeXFontProvider(context:.operatorsAndDelimitersV2,operatorSelection:registry.operatorDelimiterSelection())
        let frozen=try KaTeXFontProvider(context:.operatorsAndDelimiters,operatorSelection:registry.operatorDelimiterSelection())
        defer { try? owner.close();try? frozen.close() }
        XCTAssertEqual(owner.closure,frozen.closure)
        XCTAssertEqual(owner.producerRevision,KaTeXFontProvider.operatorDelimiterRevision)
        XCTAssertEqual(owner.metrics.producerRevision,KaTeXMetrics.operatorDelimiterRevision)
        XCTAssertEqual(KaTeXLayout(metrics:owner.metrics).producerRevision,KaTeXLayout.scopedBuiltinNameRevision)
        XCTAssertEqual(owner.metrics.faces.reduce(0) { $0+owner.metrics.preparationScalars(face:$1).count },1585)
        let data=try Data(contentsOf:C04Support.repository.appendingPathComponent("Coordination/W01/Outbox/C/C09/Reference/ScopedNameFix/A-scoped-records.json"))
        let originals=try JSONDecoder().decode([Row].self,from:data)
        var observations:[Observation]=[]
        for original in originals {
            guard case .compiled(let document)=try TeXCompiler(registry:registry).compile(original.request) else { return XCTFail("Actual A source rejected") }
            let builtin=try XCTUnwrap(document.draft.nodes.first { $0.operatorIntent != nil })
            let expected=builtin.operatorIntent?.definitionID == #"\log"# ? 1.4444466666666667:1.3055666666666667
            let x=try XCTUnwrap(document.draft.nodes.first { node in
                if case .atom(let text,_,_,_)=node.kind { return text == "x" };return false
            })
            for execution in original.executions {
                guard case .laidOut(let before)=execution.layout else { return XCTFail("No original native list") }
                let size=before.request.nominalSize
                let request=try LayoutRequest(notation:document,profile:.rhoeTeXOperatorDelimiterV2,nominalSize:size,resources:owner.closure)
                guard case .laidOut(let after)=try KaTeXLayout(metrics:owner.metrics).layout(request) else { return XCTFail("Opt-in v2 unavailable") }
                func xOrigin(_ result:LayoutResult) throws -> Double {
                    let run=try XCTUnwrap(result.displayList.operations.compactMap { operation -> GlyphRun? in
                        if case .glyphs(let run)=operation,run.node == x.id { return run };return nil
                    }.first)
                    return try XCTUnwrap(run.glyphs.first).position.x.value/size.value
                }
                XCTAssertEqual(try xOrigin(after),expected,accuracy:1e-12)
                XCTAssertEqual(after.request,request)
                XCTAssertEqual(after.displayList.producer,.layoutEngine(revision:KaTeXLayout.scopedBuiltinNameRevision))
                XCTAssertEqual(after.displayList.resources,before.displayList.resources)
                XCTAssertEqual(after.displayList.knownNodes,before.displayList.knownNodes)
                XCTAssertEqual(after.displayList.metrics.ascent,before.displayList.metrics.ascent)
                XCTAssertEqual(after.displayList.metrics.descent,before.displayList.metrics.descent)
                let oldRuns=before.displayList.operations.compactMap { if case .glyphs(let run)=$0 { return run };return nil }
                let newRuns=after.displayList.operations.compactMap { if case .glyphs(let run)=$0 { return run };return nil }
                XCTAssertEqual(oldRuns.count,newRuns.count)
                for (old,new) in zip(oldRuns,newRuns) {
                    XCTAssertEqual(old.font,new.font);XCTAssertEqual(old.pointSize,new.pointSize);XCTAssertEqual(old.node,new.node)
                    XCTAssertEqual(old.glyphs.map(\.glyph),new.glyphs.map(\.glyph))
                    XCTAssertEqual(old.glyphs.map(\.position.y),new.glyphs.map(\.position.y))
                }
                guard case .unsupported=try KaTeXLayout(metrics:frozen.metrics).layout(request) else { return XCTFail("v7 consumed v2 request") }
                guard case .unsupported=try KaTeXLayout(metrics:owner.metrics).layout(before.request) else { return XCTFail("v8 consumed old card profile") }
                observations.append(.init(source:document.draft.sources.primary.text,mode:document.draft.mode.rawValue,size:size.value,
                    expectedXEm:expected,actualXEm:try xOrigin(after),oldXEm:try xOrigin(before),result:after))
            }
        }
        XCTAssertEqual(observations.count,8)
        if let path=ProcessInfo.processInfo.environment["RHOE_C09_EVIDENCE_DIR"] {
            let url=URL(fileURLWithPath:path);try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true)
            try InspectionEncoding.encode(observations).write(to:url.appendingPathComponent("scoped-name-v2-layout.json"))
        }
    }

    func testV2PublicLayoutHonorsNestedReplacementRestorationAndLeavesOtherMathitAtomsUnchanged() throws {
        let registry=try RegistrySnapshot.operatorsAndDelimiters()
        let frozen=try KaTeXFontProvider(context:.operatorsAndDelimiters,operatorSelection:registry.operatorDelimiterSelection())
        let corrected=try KaTeXFontProvider(context:.operatorsAndDelimitersV2,operatorSelection:registry.operatorDelimiterSelection())
        defer { try? frozen.close();try? corrected.close() }
        let cases:[(String,Double)]=[(#"\log x"#,0),(#"\inf x"#,0),(#"\boldsymbol{\log x}"#,0),
            (#"\mathit{\log x}"#,0.01389),(#"\mathit{\inf x}"#,0.07778),
            (#"\mathit{\mathrm{\inf}x}"#,0),(#"\mathit{\mathbf{\inf}x}"#,0),
            (#"\mathit{\boldsymbol{\inf}x}"#,0),(#"\boldsymbol{\mathit{\inf}x}"#,0.07778),
            (#"\mathit{\log}\log x"#,0.01389),(#"\mathit{\inf}\inf x"#,0.07778),
            (#"\mathit{gf}"#,0),(#"\mathit{\operatorname{log}}x"#,0)]
        for (source,delta) in cases {for mode in [MathMode.inline,.display] {for size in [20.0,40.0] {
            let document=try document(source,registry:registry,mode:mode)
            func layout(_ owner:KaTeXFontProvider) throws -> LayoutResult {
                let request=try LayoutRequest(notation:document,profile:owner.context.layoutProfile,nominalSize:DrawingPoints(size),resources:owner.closure)
                guard case .laidOut(let result)=try KaTeXLayout(metrics:owner.metrics).layout(request) else { throw ContractError.invalid("Scoped native layout unavailable") }
                return result
            }
            let old=try layout(frozen),new=try layout(corrected)
            XCTAssertEqual((old.displayList.metrics.advance.value-new.displayList.metrics.advance.value)/size,delta,accuracy:1e-12,source)
            if delta == 0 {
                XCTAssertEqual(old.displayList.operations,new.displayList.operations,source)
                XCTAssertEqual(old.displayList.metrics,new.displayList.metrics,source)
            }
        }}}
    }
}
