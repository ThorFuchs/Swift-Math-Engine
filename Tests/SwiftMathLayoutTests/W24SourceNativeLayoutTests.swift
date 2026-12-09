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

private enum W24ActualSource {
    struct Pair {
        let input: CompileRequest
        let document: ValidatedNotationDocument
        let projection: OpenTypeSemanticProjection
        let compatibility: NativeOutcome
        let openType: OpenTypeLayoutEvaluation
    }
    struct Record: Encodable {
        let scope = "Actual B compile/projection and same creating-thread C preparation/layout; Core/draw/PDF/browser/comparison notRun"
        let testedSource: String
        let input: CompileRequest
        let compile: CompileOutcome?
        let projection: OpenTypeSemanticProjection?
        let compatibilityRequest, openTypeRequest: LayoutRequest?
        let compatibilityPreparation: ResourcePreparationOutcome?
        let compatibility: NativeOutcome?
        let openTypePreparation: ResourcePreparationOutcome?
        let openType: OpenTypeLayoutEvaluation?
        let compatibilityResources, openTypeResources: FontClosure
        let physicalThread: UInt64
        let actualStackBytes: Int
        let workerIsMain: Bool
        let ownerID: UUID
        let escapedPhase, escapedError: String?
        let token: RequestToken
        let compatibilityProvider, compatibilityMetrics, openTypeProvider, openTypeMetrics, openTypePolicy: String
        let ownerConstructedBeforeCaseCompile = true
        let preparationReceiptIsNotFontLoadingTime = true
        let ownerCloseObservation = "notObservedByThisPreCloseRecord"
    }
    static func thread() throws -> UInt64 {
        var id: UInt64 = 0
        guard pthread_threadid_np(nil,&id) == 0 else { throw ContractError.invalid("Actual test worker ID unavailable") }
        return id
    }
    static func save(_ record: Record, key: String) throws {
        guard let path = ProcessInfo.processInfo.environment["RHOE_C24_EVIDENCE_DIR"] else { return }
        let directory = URL(fileURLWithPath:path,isDirectory:true)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let file = directory.appendingPathComponent(key+".json")
        guard !FileManager.default.fileExists(atPath:file.path) else {
            throw ContractError.invalid("Preserve original C24 observation; use a fresh invocation directory")
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(record).write(to:file,options:.atomic)
    }
    static func owners(_ body: (RegistrySnapshot,KaTeXPreparedTransaction,OpenTypeFontProvider,UInt64) throws -> Void) throws {
        let registry = try RegistrySnapshot.w24EverydaySource(), physical = try thread()
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW24Data(),identity:.stixW24(),
            profile:.openTypeW24,maximumRequests:256) { ot in
            try KaTeXPreparedTransaction.withOwner(context:.w24EverydaySource,registry:registry.identity,
                schemaVersion:W24Contract.notationSchemaVersion,notationProducer:.compatibilityCompiler(revision:W24Contract.compilerProducer),
                maximumRequests:256,selection:registry.fontStyleSelection(),operatorSelection:registry.operatorDelimiterSelection(),
                tableSelection:registry.tableSelection(),authoringSelection:registry.authoringSelection(),featureSelection:registry.featureSelection()) { compatibility in
                XCTAssertEqual(try thread(),physical); XCTAssertEqual(ot.creatingPhysicalThread,physical)
                try body(registry,compatibility,ot,physical)
                XCTAssertEqual(try thread(),physical)
            }
        }
    }
    static func run(_ source: String, mode: MathMode, key: String, size: Double = 20,
                    registry: RegistrySnapshot, compatibility: KaTeXPreparedTransaction,
                    ot: OpenTypeFontProvider, physical: UInt64) throws -> Pair {
        let input = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:key,revision:1),text:source,
            profile:W24Contract.sourceProfile)),registry:registry.identity,mode:mode)
        var compiled: CompileOutcome?
        var phase = "compile"
        var escapedPhase: String? = nil, escapedError: String? = nil
        let token = RequestToken(id:key,generation:1)
        var projection: OpenTypeSemanticProjection?, kp: ResourcePreparationOutcome?, kn: NativeOutcome?
        var op: ResourcePreparationOutcome?, on: OpenTypeLayoutEvaluation?
        var compatibilityRequest: LayoutRequest? = nil, openTypeRequest: LayoutRequest? = nil
        func record() throws {
            try save(.init(testedSource:ProcessInfo.processInfo.environment["RHOE_C24_TESTED_SOURCE"] ?? "notSupplied",
                input:input,compile:compiled,projection:projection,
                compatibilityRequest:compatibilityRequest,openTypeRequest:openTypeRequest,
                compatibilityPreparation:kp,compatibility:kn,
                openTypePreparation:op,openType:on,compatibilityResources:compatibility.closure,openTypeResources:ot.closure,
                physicalThread:physical,actualStackBytes:Int(pthread_get_stacksize_np(pthread_self())),workerIsMain:Thread.isMainThread,
                ownerID:ot.metrics.ownerIdentity,escapedPhase:escapedPhase,escapedError:escapedError,token:token,compatibilityProvider:compatibility.providerRevision,
                compatibilityMetrics:compatibility.metrics.producerRevision,openTypeProvider:ot.providerRevision,
                openTypeMetrics:ot.metrics.metricsRevision,openTypePolicy:ot.metrics.layoutPolicy),key:key)
        }
        do {
            let compilation = try TeXCompiler(registry:registry).compile(input); compiled = compilation
            guard case .compiled(let document) = compilation else { throw ContractError.invalid("Required W24 source did not compile; preserve exact source outcome") }
            XCTAssertEqual(document.draft.sources,input.sources)
            XCTAssertTrue(document.draft.sources.primary.text.utf8.elementsEqual(input.sources.primary.text.utf8))
            XCTAssertEqual(document.draft.registry,try W24Contract.sourceRegistry)
            XCTAssertEqual(document.schemaVersion,W24Contract.notationSchemaVersion)
            XCTAssertEqual(document.draft.producer,.compatibilityCompiler(revision:W24Contract.compilerProducer))
            let before = try InspectionEncoding.encode(document)
            phase = "projection"
            projection = try OpenTypeSemanticProjector().project(document,profile:.openTypeW24)
            let projected = try XCTUnwrap(projection)
            XCTAssertEqual(projected.document,document)
            XCTAssertEqual(projected.semanticMap,try OpenTypeW24Contract.logicalMapIdentity)
            phase = "compatibilityRequest"
            let kr = try LayoutRequest(notation:document,profile:.rhoeTeXW24,nominalSize:DrawingPoints(size),resources:compatibility.closure)
            compatibilityRequest = kr
            XCTAssertEqual(try thread(),physical)
            phase = "compatibilityPerform"
            let kout = try compatibility.perform(token:token,request:kr) { owner -> (ResourcePreparationOutcome,NativeOutcome) in
                phase = "compatibilityPreparation"
                let preparation = try owner.prepare(.init(profile:kr.profile,resources:kr.resources)); kp = preparation
                guard case .prepared = preparation else {
                    throw ContractError.invalid("Actual W24 compatibility preparation unavailable; do not run geometry")
                }
                phase = "compatibilityLayout"
                return (preparation,try KaTeXLayout(metrics:owner.metrics).layout(kr))
            }
            kp = kout.0; kn = kout.1
            phase = "openTypeRequest"
            let or = try LayoutRequest(notation:document,profile:.openTypeW24,nominalSize:DrawingPoints(size),resources:ot.closure)
            openTypeRequest = or
            phase = "openTypeLayoutConstruction"
            let engine = try OpenTypeLayout(metrics:ot.metrics,projection:projected,requestGate:ot.requestGate)
            XCTAssertEqual(try thread(),physical); XCTAssertEqual(ot.creatingPhysicalThread,physical)
            phase = "openTypePerform"
            let oout = try ot.perform(token:token,request:or) { owner -> (ResourcePreparationOutcome,OpenTypeLayoutEvaluation) in
                phase = "openTypePreparation"
                let preparation = try owner.prepare(.init(profile:or.profile,resources:or.resources)); op = preparation
                guard case .prepared = preparation else {
                    throw ContractError.invalid("Actual W24 OpenType preparation unavailable; do not run geometry")
                }
                phase = "openTypeLayout"
                return (preparation,try engine.layoutWithSelections(or))
            }
            op = oout.0; on = oout.1
            XCTAssertEqual(try InspectionEncoding.encode(document),before)
            for outcome in [kout.1,oout.1.outcome] {
                if case .laidOut(let result) = outcome {
                    XCTAssertEqual(result.request.notation,document)
                    XCTAssertEqual(result.displayList.budgets,document.budgets)
                    let ids = Set(document.draft.nodes.map(\.id))
                    XCTAssertEqual(Set(result.displayList.knownNodes),ids)
                    for operation in result.displayList.operations {
                        if case .glyphs(let run) = operation { XCTAssertTrue(run.node.map { ids.contains($0) } == true) }
                    }
                }
            }
            phase = "evidenceRecord"
            try record()
            return .init(input:input,document:document,projection:projected,compatibility:kout.1,openType:oout.1)
        } catch {
            let originalError = error
            escapedPhase = phase; escapedError = String(reflecting:type(of:error))+": "+String(describing:error)
            // Avoid replacing an original failure with a second write attempt.
            if let path = ProcessInfo.processInfo.environment["RHOE_C24_EVIDENCE_DIR"],
               !FileManager.default.fileExists(atPath:URL(fileURLWithPath:path).appendingPathComponent(key+".json").path) {
                do { try record() } catch { XCTFail("Evidence write failed after original boundary error: \(error)") }
            }
            throw originalError
        }
    }
    static func positive(_ pair: Pair) throws -> (LayoutResult,LayoutResult) {
        guard case .laidOut(let k) = pair.compatibility, case .laidOut(let o) = pair.openType.outcome else {
            throw ContractError.invalid("Required real-source native lane unavailable; exact outcomes retained")
        }
        return (k,o)
    }
}

final class W24SourceNativeLayoutTests: XCTestCase {
    func testRealEverydayCompositionUsesOneOriginalBTreeForBothNativeProfiles() throws {
        try W24ActualSource.owners { registry,k,o,thread in
            let sources = ["a\\neq b", "a\\notin A", "a≠b", "a∉A", "𝛼+x",
                "\\int_0^1 f(x)\\,dx", "\\int\\limits_0^1 f(x)\\,dx", "\\oint f(z)\\,dz",
                "\\sin x", "\\sin^2 x", "\\lim_{x=0} f(x)", "\\operatorname{rank}(A)",
                "\\operatorname*{argmax}_x f(x)", "\\operatorname{a-b*}(x)",
                "\\sqrt{\\frac{\\sin^2 x}{1+x_i}}\\,dx", "x{\\scriptstyle a\\,b}y"]
            for mode in [MathMode.inline,.display] { for (i,source) in sources.enumerated() {
                let pair = try W24ActualSource.run(source,mode:mode,key:"C24.everyday.\(mode).\(i)",registry:registry,compatibility:k,ot:o,physical:thread)
                _ = try W24ActualSource.positive(pair)
                for node in pair.document.draft.nodes where node.negatedRelationIntent != nil {
                    let intent = try XCTUnwrap(node.negatedRelationIntent)
                    let atom = try XCTUnwrap(pair.projection.atoms.first { $0.nodeID == node.id })
                    XCTAssertEqual(atom.scalars,intent.kind.logicalText.unicodeScalars.map(\.value))
                    XCTAssertEqual(node.origin.expansions.count,1)
                    XCTAssertEqual(node.origin.expansions.first?.relationDefinition?.kind,intent.kind)
                }
            } }
        }
    }

    func testExplicitThinSpaceAddsSignedStyleScaledAdvanceWithoutChangingGlyphsOrNaturalSpacing() throws {
        try W24ActualSource.owners { registry,k,o,thread in
            let styles: [(String,MathStyle,Double,Double)] = [("\\displaystyle ",.display,1,1),("\\textstyle ",.text,1,1),
                ("\\scriptstyle ",.script,0.7,1.171),("\\scriptscriptstyle ",.scriptScript,0.5,1.472)]
            for mode in [MathMode.inline,.display] { for (i,style) in styles.enumerated() {
                var values: [(LayoutResult,LayoutResult)] = []
                for (j,text) in ["x+y","x\\,+\\,y","x\\!+y"].enumerated() {
                    values.append(try W24ActualSource.positive(W24ActualSource.run(style.0+text,mode:mode,
                        key:"C24.glue.\(mode).\(i).\(j)",registry:registry,compatibility:k,ot:o,physical:thread)))
                }
                let muK = 20 * style.2 * style.3 / 18, muO = try o.metrics.size(for:style.1,nominal:.init(20)).value / 18
                XCTAssertEqual(values[1].0.displayList.metrics.advance.value-values[0].0.displayList.metrics.advance.value,6*muK,accuracy:1e-10)
                XCTAssertEqual(values[1].1.displayList.metrics.advance.value-values[0].1.displayList.metrics.advance.value,6*muO,accuracy:1e-10)
                XCTAssertEqual(values[2].0.displayList.metrics.advance.value-values[0].0.displayList.metrics.advance.value,-3*muK,accuracy:1e-10)
                XCTAssertEqual(values[2].1.displayList.metrics.advance.value-values[0].1.displayList.metrics.advance.value,-3*muO,accuracy:1e-10)
                func glyphs(_ result: LayoutResult) -> [SwiftMathModel.GlyphID] {
                    result.displayList.operations.flatMap { op in if case .glyphs(let run) = op { return run.glyphs.map(\.glyph) }; return [] }
                }
                XCTAssertEqual(glyphs(values[0].0),glyphs(values[1].0)); XCTAssertEqual(glyphs(values[0].0),glyphs(values[2].0))
                XCTAssertEqual(glyphs(values[0].1),glyphs(values[1].1)); XCTAssertEqual(glyphs(values[0].1),glyphs(values[2].1))
            } }
        }
    }

    func testNamedLabelsRetainOriginalLimitPolicyAndNeverUseSymbolDisplayVariants() throws {
        try W24ActualSource.owners { registry,k,o,thread in
            let sources = ["\\sin_i^n x","\\lim_i^n x","\\lim\\nolimits_i^n x","\\lim\\limits_i^n x",
                "\\operatorname{rank}_i^n(A)","\\operatorname{rank}\\limits_i^n(A)",
                "\\operatorname*{argmax}_x^n f(x)","\\operatorname*{argmax}\\nolimits_x^n f(x)"]
            for mode in [MathMode.inline,.display] { for (i,source) in sources.enumerated() {
                let pair = try W24ActualSource.run(source,mode:mode,key:"C24.named.\(mode).\(i)",registry:registry,compatibility:k,ot:o,physical:thread)
                _ = try W24ActualSource.positive(pair)
                let node = try XCTUnwrap(pair.document.draft.nodes.first { $0.operatorIntent != nil })
                let intent = try XCTUnwrap(node.operatorIntent)
                // Pinned Parser.ts/supsub.ts leave starred-name display delegation
                // active after nolimits; plain operatorname consumes controls.
                let expected = i == 3 || ((i == 1 || i == 6 || i == 7) && mode == .display)
                XCTAssertEqual(intent.usesLimits(in:mode == .display ? .display:.text),expected)
                XCTAssertFalse(pair.openType.constructionSelections.contains { $0.kind == .displayOperator })
                XCTAssertNotNil(pair.document.draft.nodes.first { if case .scripts = $0.kind { return true }; return false })
            } }
        }
    }

    func testUnsupportedFixedGeometryThenNormalScaledCallUsesSameCreatingOwner() throws {
        try W24ActualSource.owners { registry,k,o,thread in
            let ownerID = o.metrics.ownerIdentity
            let first = try W24ActualSource.run("\\Bigl(x\\Bigr)",mode:.display,key:"C24.recovery.fixed",registry:registry,compatibility:k,ot:o,physical:thread)
            guard case .unsupported(let diagnostics) = first.openType.outcome else { return XCTFail("Fixed geometry unexpectedly changed its declared scope") }
            XCTAssertTrue(diagnostics.contains { $0.code == .unsupportedFeature })
            let negative = try W24ActualSource.run("\\!",mode:.display,key:"C24.recovery.negative",registry:registry,compatibility:k,ot:o,physical:thread)
            for outcome in [negative.compatibility,negative.openType.outcome] {
                guard case .unsupported(let reasons) = outcome else {
                    throw ContractError.invalid("Negative whole advance must remain an explicit unsupported outcome")
                }
                XCTAssertTrue(reasons.contains { $0.code == .unsupportedFeature })
            }
            let a = try W24ActualSource.positive(W24ActualSource.run("\\sin x+\\sqrt{y}\\,dy",mode:.display,key:"C24.recovery.20",registry:registry,compatibility:k,ot:o,physical:thread))
            let b = try W24ActualSource.positive(W24ActualSource.run("\\sin x+\\sqrt{y}\\,dy",mode:.display,key:"C24.recovery.40",size:40,registry:registry,compatibility:k,ot:o,physical:thread))
            XCTAssertEqual(b.0.displayList.metrics.advance.value,a.0.displayList.metrics.advance.value*2,accuracy:1e-10)
            XCTAssertEqual(b.1.displayList.metrics.advance.value,a.1.displayList.metrics.advance.value*2,accuracy:1e-10)
            XCTAssertEqual(o.metrics.ownerIdentity,ownerID); XCTAssertEqual(try W24ActualSource.thread(),thread)
        }
    }
}

final class W24EmptyFractionValidationTests: XCTestCase {
    func testRealEverydayEmptyFractionsAcrossStylesAndDeepWrappersRemainSeparateFromMain9() throws {
        try W24ActualSource.owners { registry,k,o,thread in
            let sources = ["\\frac{}{}","{\\frac{}{}}","\\frac{}{}\\frac{}{}","\\scriptstyle\\frac{}{}",
                "\\scriptscriptstyle\\frac{}{}"] + [16,32,48].map { String(repeating:"{",count:$0)+"\\frac{}{}"+String(repeating:"}",count:$0) }
            for mode in [MathMode.inline,.display] { for (i,text) in sources.enumerated() {
                let pair = try W24ActualSource.run(text,mode:mode,key:"C24.blank.\(mode).\(i)",registry:registry,compatibility:k,ot:o,physical:thread)
                guard case .laidOut(let result) = pair.compatibility else { throw ContractError.invalid("Required real W24 blank layout unavailable") }
                let before = try InspectionEncoding.encode(result)
                XCTAssertTrue(try KaTeXEmptyFractionValidation.permitsEverydaySource(result,expectedResources:k.closure))
                XCTAssertThrowsError(try KaTeXEmptyFractionValidation.permitsCommonSource(result,expectedResources:k.closure))
                XCTAssertThrowsError(try KaTeXEmptyFractionValidation.permits(result,expectedResources:k.closure))
                XCTAssertEqual(try InspectionEncoding.encode(result),before)
            } }
        }
    }

    func testRealPaintedNullScriptAndGlueCasesCannotBeReclassifiedAsBlank() throws {
        try W24ActualSource.owners { registry,k,o,thread in
            let texts = ["\\frac{x}{}","\\frac{}{x}","\\frac{\\frac{}{}}{}","\\frac{}{}_i^2",
                "\\frac{\\left.\\right.}{}","\\frac{\\,}{}","{}","a\\neq b"]
            for (i,text) in texts.enumerated() {
                let pair = try W24ActualSource.run(text,mode:.display,key:"C24.blank.reject.\(i)",registry:registry,compatibility:k,ot:o,physical:thread)
                guard case .laidOut(let result) = pair.compatibility else { throw ContractError.invalid("Required real W24 negative control layout unavailable") }
                XCTAssertFalse(try KaTeXEmptyFractionValidation.permitsEverydaySource(result,expectedResources:k.closure))
                let list = result.displayList
                let dropped = try LayoutResult(request:result.request,displayList:.init(profile:list.profile,resources:list.resources,
                    metrics:list.metrics,producer:list.producer,operations:[],budgets:list.budgets,knownNodes:Set(list.knownNodes)))
                XCTAssertFalse(try KaTeXEmptyFractionValidation.permitsEverydaySource(dropped,expectedResources:k.closure))
            }
        }
    }

    func testEverydayBlankRefusesCorruptedMetricsAndUnobservedResourceAuthority() throws {
        try W24ActualSource.owners { registry,k,o,thread in
            let pair = try W24ActualSource.run("\\frac{}{}",mode:.display,key:"C24.blank.corruption",registry:registry,compatibility:k,ot:o,physical:thread)
            guard case .laidOut(let result) = pair.compatibility else { throw ContractError.invalid("Required real W24 blank unavailable") }
            let list = result.displayList, m = list.metrics
            let metrics = try FormulaMetrics(advance:DrawingPoints(m.advance.value+1),ascent:m.ascent,descent:m.descent,mathAxis:m.mathAxis,inkBounds:m.inkBounds)
            let corrupted = try LayoutResult(request:result.request,displayList:.init(profile:list.profile,resources:list.resources,
                metrics:metrics,producer:list.producer,operations:list.operations,budgets:list.budgets,knownNodes:Set(list.knownNodes)))
            XCTAssertThrowsError(try KaTeXEmptyFractionValidation.permitsEverydaySource(corrupted,expectedResources:k.closure))
            let declared = try FontClosure(resolution:k.closure.resolution,fonts:k.closure.fonts,stage:.declared)
            XCTAssertThrowsError(try KaTeXEmptyFractionValidation.permitsEverydaySource(result,expectedResources:declared))
        }
    }
}
