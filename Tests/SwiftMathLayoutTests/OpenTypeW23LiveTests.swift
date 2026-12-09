import Foundation
import Darwin
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources
import SwiftMathLayout

/// Requires the actual E/B common-source compiler/projector joined. No manual
/// notation, parser in C, fixture-specific node IDs, Core export or D draw path.
final class OpenTypeW23LiveTests: XCTestCase {
    private struct Record: Encodable {
        let kind = "Actual public B source/projection and creating-thread C preparation/layout; Core/draw/comparison notRun"
        let testedSource: String
        let source: String
        let compile: CompileOutcome
        let projection: OpenTypeSemanticProjection?
        let preparation: ResourcePreparationOutcome?
        let evaluation: OpenTypeLayoutEvaluation?
        let token: RequestToken
        let resources: FontClosure
        let physicalThread: UInt64
        let ownerID: UUID
        let providerRevision, metricsRevision, layoutPolicy: String
    }
    private func save(_ record: Record, key: String) throws {
        guard let path = ProcessInfo.processInfo.environment["RHOE_C22_COMMON_NATIVE_DIR"] else { return }
        let directory = URL(fileURLWithPath:path,isDirectory:true)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let file = directory.appendingPathComponent(key+".json")
        guard !FileManager.default.fileExists(atPath:file.path) else {
            throw ContractError.invalid("Preserve actual common observations; use a fresh invocation directory")
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(record).write(to:file,options:.atomic)
    }
    private func owner() throws -> OpenTypeFontProvider {
        try .init(data:OpenTypeMathResources.stixW23Data(),identity:.stixW23(),profile:.openTypeW23,maximumRequests:256)
    }
    private func lay(_ text: String, mode: MathMode = .inline, size: Double = 20,
                     owner: OpenTypeFontProvider, key: String) throws -> (ValidatedNotationDocument,OpenTypeSemanticProjection,OpenTypeLayoutEvaluation) {
        let registry = try RegistrySnapshot.w23CommonSource()
        let input = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:key,revision:1),text:text,profile:.katex0191)),
            registry:registry.identity,mode:mode)
        let compiled = try TeXCompiler(registry:registry).compile(input)
        var projection: OpenTypeSemanticProjection?, preparation: ResourcePreparationOutcome?, evaluation: OpenTypeLayoutEvaluation?
        let token = RequestToken(id:key,generation:1)
        func record() throws {
            try save(.init(testedSource:ProcessInfo.processInfo.environment["RHOE_C22_TESTED_SOURCE"] ?? "notSupplied",
                source:text,compile:compiled,projection:projection,preparation:preparation,evaluation:evaluation,token:token,
                resources:owner.closure,physicalThread:owner.creatingPhysicalThread,ownerID:owner.metrics.ownerIdentity,
                providerRevision:owner.providerRevision,metricsRevision:owner.metrics.metricsRevision,layoutPolicy:owner.metrics.layoutPolicy),key:key)
        }
        guard case .compiled(let doc) = compiled else {
            try record(); throw ContractError.invalid("Required common-source case did not compile")
        }
        XCTAssertEqual(doc.draft.sources,input.sources)
        XCTAssertEqual(doc.draft.registry,try W23Contract.sourceRegistry)
        XCTAssertEqual(doc.draft.producer,.compatibilityCompiler(revision:W23Contract.compilerProducer))
        let original = try InspectionEncoding.encode(doc)
        do { projection = try OpenTypeSemanticProjector().project(doc,profile:.openTypeW23) }
        catch { try record(); throw error }
        let projected = try XCTUnwrap(projection)
        XCTAssertEqual(projected.document,doc)
        XCTAssertEqual(projected.semanticMap,try OpenTypeW23Contract.logicalMapIdentity)
        let request = try LayoutRequest(notation:doc,profile:.openTypeW23,nominalSize:DrawingPoints(size),resources:owner.closure)
        let engine = try OpenTypeLayout(metrics:owner.metrics,projection:projected,requestGate:owner.requestGate)
        var thread: UInt64 = 0
        XCTAssertEqual(pthread_threadid_np(nil,&thread),0)
        XCTAssertEqual(thread,owner.creatingPhysicalThread)
        let output = try owner.perform(token:token,request:request) { current -> (ResourcePreparationOutcome,OpenTypeLayoutEvaluation) in
            let prepared = try current.prepare(.init(profile:request.profile,resources:request.resources))
            return (prepared,try engine.layoutWithSelections(request))
        }
        preparation = output.0; evaluation = output.1
        try record()
        XCTAssertEqual(try InspectionEncoding.encode(doc),original)
        guard case .prepared = output.0, case .laidOut(let result) = output.1.outcome else {
            throw ContractError.invalid("Required actual common layout unavailable; retained exact stage result")
        }
        XCTAssertEqual(result.request,request)
        XCTAssertEqual(result.displayList.resources,owner.closure)
        XCTAssertEqual(Set(result.displayList.knownNodes),Set(doc.draft.nodes.map(\.id)))
        let physical = Set(owner.metrics.preparedPhysicalGlyphs)
        let nodes = Dictionary(uniqueKeysWithValues:doc.draft.nodes.map { ($0.id,$0) })
        for operation in result.displayList.operations {
            if case .glyphs(let run) = operation {
                XCTAssertTrue(run.glyphs.allSatisfy { physical.contains($0.glyph) })
                XCTAssertNotNil(run.node.flatMap { nodes[$0] })
            }
        }
        for selected in output.1.constructionSelections {
            XCTAssertEqual(selected.sourceOrigin,try XCTUnwrap(nodes[selected.nodeID]).origin)
            XCTAssertEqual(selected.plan.constructionKey.font,owner.metrics.identity.font)
            XCTAssertEqual(selected.plan.constructionKey.mathSHA256,owner.metrics.identity.mathSHA256)
            XCTAssertGreaterThanOrEqual(selected.plan.extent.value,selected.plan.target.value)
        }
        return (doc,projected,output.1)
    }

    func testRealGreekVariantsClassesAlphabetsAndOrdinaryDelimiters() throws {
        let p = try owner(); defer { try? p.close() }
        let cases = ["\\alpha+\\beta=\\vartheta", "\\Gamma\\varGamma\\phi\\varphi", "\\mathbb{R}\\mathfrak{g}\\mathbf{A}",
            "α+ℎ=𝔸", "(x)+[y],z", "|x|\\mid y\\parallel z", "\\langle x\\rangle", "x\\times y\\leq z"]
        for (i,source) in cases.enumerated() {
            _ = try lay(source,owner:p,key:"C22.common.atoms.\(i)")
        }
    }

    func testRealOrdinaryIndexedNestedAndStyledRadicalsPreserveOriginalNodes() throws {
        let p = try owner(); defer { try? p.close() }
        let sources = ["\\sqrt{x}","\\sqrt[3]{x}","\\sqrt{\\sqrt[5]{x+y}}","\\sqrt[\\frac{1}{2}]{\\frac{x}{y}}",
            "\\scriptstyle\\sqrt{x^A}","\\scriptscriptstyle\\sqrt[3]{x}","\\sqrt{}"]
        for mode in [MathMode.inline,.display] { for (i,source) in sources.enumerated() {
            let (doc,_,evaluation) = try lay(source,mode:mode,owner:p,key:"C22.common.root.\(mode.rawValue).\(i)")
            let expected = doc.draft.nodes.filter { if case .radical = $0.kind { return true }; return false }
            XCTAssertEqual(Set(evaluation.constructionSelections.filter { $0.kind == .radical }.map(\.nodeID)),Set(expected.map(\.id)))
            for node in expected {
                guard case .radical(let body,let index) = node.kind else { continue }
                XCTAssertTrue(doc.draft.nodes.contains { $0.id == body })
                if let index { XCTAssertTrue(doc.draft.nodes.contains { $0.id == index }) }
            }
        } }
    }

    func testRealSymbolicOperatorsInlineDisplayLimitsSideScriptsAndMixedConstructions() throws {
        let p = try owner(); defer { try? p.close() }
        let sources = ["\\sum", "\\prod", "\\int", "\\sum_{i=1}^{n}x_i", "\\prod\\nolimits_{i}^{n}x",
            "\\int\\limits_0^1 x", "\\int_0^1 x", "\\sum\\limits_i^n\\sqrt[3]{\\frac{x}{y}}",
            "\\scriptstyle\\sum_i^n x", "\\left(\\sqrt{x}+\\frac{1}{y}\\right)"]
        for mode in [MathMode.inline,.display] { for (i,source) in sources.enumerated() {
            let (_,_,evaluation) = try lay(source,mode:mode,owner:p,key:"C22.common.op.\(mode.rawValue).\(i)")
            if i < 3 {
                XCTAssertEqual(evaluation.constructionSelections.filter { $0.kind == .displayOperator }.count,mode == .display ? 1:0)
                if mode == .display {
                    let selected = try XCTUnwrap(evaluation.constructionSelections.first?.displayOperator)
                    XCTAssertEqual(selected.requestedMinimum.value,1800)
                    // The pinned sum/product have finite ready glyphs below the
                    // minimum; integral reaches it. Do not relabel a shortfall.
                    XCTAssertEqual(selected.meetsMinimum,i == 2)
                    XCTAssertEqual(selected.physicalPlan.glyphs.count,1)
                }
            }
        } }
    }

    func testRealNominalScalingAndBoundedReuseRetainTheSamePhysicalOwner() throws {
        let p = try owner(); defer { try? p.close() }
        let ownerID = p.metrics.ownerIdentity, thread = p.creatingPhysicalThread
        let source = "\\sqrt[3]{x}+\\sum_{i=1}^n x_i"
        let first = try lay(source,mode:.display,size:20,owner:p,key:"C22.common.scale.20").2
        let second = try lay(source,mode:.display,size:40,owner:p,key:"C22.common.scale.40").2
        guard case .laidOut(let a) = first.outcome, case .laidOut(let b) = second.outcome else { return XCTFail("Missing real layouts") }
        XCTAssertEqual(b.displayList.metrics.advance.value,a.displayList.metrics.advance.value*2,accuracy:1e-10)
        XCTAssertEqual(first.constructionSelections.map { $0.plan.glyphs.map(\.glyph) },second.constructionSelections.map { $0.plan.glyphs.map(\.glyph) })
        XCTAssertEqual(p.metrics.ownerIdentity,ownerID)
        XCTAssertEqual(p.creatingPhysicalThread,thread)
    }

    func testUnselectedMathematicalGreekInputRemainsASourceGapBeforeNativePreparation() throws {
        let registry = try RegistrySnapshot.w23CommonSource(), compiler = TeXCompiler(registry:registry)
        // Preserve the original newly authored C literal U+1D6C2 as a source
        // gap, alongside B's U+1D6FC control. Logical output membership does not
        // admit either input spelling. No font owner or hand notation is made.
        for literal in ["𝛂","𝛼"] {
            let source = SourceDocument(key:.init(documentID:"C22.literal-gap.\(literal)",revision:1),text:literal,profile:.katex0191)
            let request = try CompileRequest(sources:.init(primary:source),registry:registry.identity,mode:.inline)
            guard case .rejected(let errors) = try compiler.compile(request) else {
                return XCTFail("Unselected mathematical Greek literal entered source grammar")
            }
            let error = try XCTUnwrap(errors.first), span = try XCTUnwrap(error.spans.first)
            XCTAssertEqual(error.code,.unsupportedFeature)
            XCTAssertEqual(error.backend,.source)
            XCTAssertEqual(try source.slice(span),literal)
        }
        let source = SourceDocument(key:.init(documentID:"C22.literal-gap.selected-alpha",revision:1),text:"α",profile:.katex0191)
        let request = try CompileRequest(sources:.init(primary:source),registry:registry.identity,mode:.inline)
        guard case .compiled(let document) = try compiler.compile(request) else { return XCTFail("Selected ordinary alpha did not compile") }
        let projection = try OpenTypeSemanticProjector().project(document,profile:.openTypeW23)
        XCTAssertEqual(projection.document,document)
        XCTAssertEqual(document.draft.sources,request.sources)
        XCTAssertEqual(projection.atoms.flatMap(\.scalars),[UInt32(0x1D6FC)])
    }

    func testRealTwentyFourNestedRadicalsKeepStrictExtentAcrossModes() throws {
        let p = try owner(); defer { try? p.close() }
        let source = String(repeating:"\\sqrt{",count:24)+"x"+String(repeating:"}",count:24)
        for mode in [MathMode.inline,.display] {
            let (document,_,evaluation) = try lay(source,mode:mode,owner:p,key:"C22.radical-scale.24.\(mode.rawValue)")
            let roots = document.draft.nodes.filter { if case .radical = $0.kind { return true }; return false }
            XCTAssertEqual(roots.count,24)
            XCTAssertEqual(Set(evaluation.constructionSelections.filter { $0.kind == .radical }.map(\.nodeID)),Set(roots.map(\.id)))
        }
    }
}
