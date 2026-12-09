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

/// Actual public B source/projection and same creating-thread C owner. These
/// authored tests require B's released W25 route; no manual notation substitute.
final class W25SourceDelimiterLayoutTests: XCTestCase {
    private struct Record: Encodable {
        let testedSource: String?
        let input: CompileRequest
        let compile: CompileOutcome?
        let projection: OpenTypeSemanticProjection?
        let request: LayoutRequest?
        let preparation: ResourcePreparationOutcome?
        let evaluation: OpenTypeLayoutEvaluation?
        let ownerID: UUID
        let physicalThread: UInt64
        let actualStackBytes: Int
        let mainThread: Bool
        let phase, escapedError: String?
        let preparationReceiptIsNotFontLoadingTime = true
        let coreDrawOptical = "notRunByThisTest"
    }

    private func thread() throws -> UInt64 {
        var value: UInt64 = 0
        guard pthread_threadid_np(nil,&value) == 0 else { throw ContractError.invalid("Missing physical test thread") }
        return value
    }

    private func glyphs(within root: NodeID, document: ValidatedNotationDocument,
                        result: OpenTypeLayoutEvaluation) throws -> [PositionedGlyph] {
        let nodes = Dictionary(uniqueKeysWithValues:document.draft.nodes.map { ($0.id,$0) })
        var todo = [root], ids = Set<NodeID>()
        while let id = todo.popLast() {
            guard ids.count < document.budgets.nodes, ids.insert(id).inserted, let node = nodes[id] else {
                throw ContractError.invalid("Missing/shared actual source subtree")
            }
            todo.append(contentsOf:node.kind.children)
        }
        guard case .laidOut(let layout) = result.outcome else { throw ContractError.invalid("No actual source layout for readback") }
        return layout.displayList.operations.flatMap { operation in
            if case .glyphs(let run) = operation, let owner = run.node, ids.contains(owner) { return run.glyphs }
            return []
        }
    }

    private func scripts(_ document: ValidatedNotationDocument) throws -> (base: NodeID,lower: NodeID,upper: NodeID) {
        let node = try XCTUnwrap(document.draft.nodes.first { if case .scripts = $0.kind { return true }; return false })
        guard case .scripts(let base,let lower?,let upper?,_) = node.kind else { throw ContractError.invalid("Required original two-sided script owner") }
        return (base,lower,upper)
    }

    private func run(_ source: String, key: String, owner: OpenTypeFontProvider,
                     registry: RegistrySnapshot) throws -> (ValidatedNotationDocument,OpenTypeLayoutEvaluation) {
        let physical = try thread()
        XCTAssertEqual(owner.creatingPhysicalThread,physical)
        let input = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:key,revision:1),
            text:source,profile:W24Contract.sourceProfile)),registry:registry.identity,mode:.display)
        var compile: CompileOutcome?, projection: OpenTypeSemanticProjection?, request: LayoutRequest?
        var preparation: ResourcePreparationOutcome?, evaluation: OpenTypeLayoutEvaluation?
        var phase = "compile"
        func save(_ error: Error?) throws {
            guard let path = ProcessInfo.processInfo.environment["RHOE_C25_EVIDENCE_DIR"] else { return }
            let directory = URL(fileURLWithPath:path,isDirectory:true)
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            let file = directory.appendingPathComponent(key+".json")
            guard !FileManager.default.fileExists(atPath:file.path) else { throw ContractError.invalid("Preserve original C25 evidence; use fresh path") }
            let value = Record(testedSource:ProcessInfo.processInfo.environment["RHOE_C25_TESTED_SOURCE"],input:input,
                compile:compile,projection:projection,request:request,preparation:preparation,evaluation:evaluation,
                ownerID:owner.metrics.ownerIdentity,physicalThread:physical,
                actualStackBytes:Int(pthread_get_stacksize_np(pthread_self())),mainThread:Thread.isMainThread,
                phase:error == nil ? nil:phase,escapedError:error.map { String(reflecting:type(of:$0))+": "+String(describing:$0) })
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
            try encoder.encode(value).write(to:file,options:.atomic)
        }
        do {
            let compiled = try TeXCompiler(registry:registry).compile(input); compile = compiled
            guard case .compiled(let document) = compiled else { throw ContractError.invalid("Required actual D1 source failed compile") }
            XCTAssertEqual(document.draft.sources,input.sources)
            let before = try InspectionEncoding.encode(document)
            phase = "projection"
            let projected = try OpenTypeSemanticProjector().project(document,profile:.openTypeW25); projection = projected
            XCTAssertEqual(projected.document,document)
            XCTAssertEqual(projected.semanticMap,try OpenTypeW25Contract.logicalMapIdentity)
            phase = "request"
            let req = try LayoutRequest(notation:document,profile:.openTypeW25,nominalSize:.init(20),resources:owner.closure)
            request = req
            let engine = try OpenTypeLayout(metrics:owner.metrics,projection:projected,requestGate:owner.requestGate)
            phase = "perform"
            let result = try owner.perform(token:.init(id:key,generation:1),request:req) { active -> OpenTypeLayoutEvaluation in
                phase = "preparation"
                let prepared = try active.prepare(.init(profile:req.profile,resources:req.resources)); preparation = prepared
                guard case .prepared = prepared else { throw ContractError.invalid("D1 actual preparation refused") }
                phase = "layout"
                return try engine.layoutWithSelections(req)
            }
            evaluation = result
            XCTAssertEqual(try thread(),physical)
            XCTAssertEqual(try InspectionEncoding.encode(document),before)
            if case .laidOut(let layout) = result.outcome {
                XCTAssertEqual(layout.request,req)
                XCTAssertEqual(layout.displayList.producer,.layoutEngine(revision:OpenTypeW25Contract.layoutProducer))
                let actualIDs = Set(document.draft.nodes.map(\.id))
                XCTAssertEqual(Set(layout.displayList.knownNodes),actualIDs)
                for operation in layout.displayList.operations {
                    if case .glyphs(let run) = operation { XCTAssertTrue(run.node.map { actualIDs.contains($0) } == true) }
                }
            } else { XCTFail("D1 actual source did not lay out: \(result.outcome)") }
            phase = "record"; try save(nil)
            return (document,result)
        } catch {
            let original = error
            if phase != "record" { do { try save(original) } catch { XCTFail("Evidence write after original error: \(error)") } }
            throw original
        }
    }

    func testActualFixedCommandsRetainOriginalIDsClassesOrdinalsAndStyles() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:.stixW25(),
            profile:.openTypeW25,maximumRequests:16) { owner in
            for (ordinal,command) in ["big","Big","bigg","Bigg"].enumerated() {
                for (style,prefix) in ["","\\scriptstyle ","\\scriptscriptstyle "].enumerated() {
                    let source = "{"+prefix+"\\"+command+"l(\\frac{a}{b}\\"+command+"r)}"
                    let (document,result) = try run(source,key:"c25-fixed-\(ordinal)-\(style)",owner:owner,registry:registry)
                    let nodes = Dictionary(uniqueKeysWithValues:document.draft.nodes.map { ($0.id,$0) })
                    XCTAssertEqual(result.fixedDelimiterSelections.count,2)
                    for selection in result.fixedDelimiterSelections {
                        let node = try XCTUnwrap(nodes[selection.nodeID])
                        XCTAssertEqual(selection.sourceOrigin,node.origin)
                        XCTAssertEqual(selection.intent,node.delimiterIntent)
                        guard case .fixed(_,let index) = selection.intent.size else { return XCTFail("Lost actual fixed intent") }
                        XCTAssertEqual(index,ordinal+1)
                        XCTAssertEqual(selection.pointSize.value,20)
                        XCTAssertEqual(selection.target.value,Double([1200,1800,2400,3000][ordinal]))
                        XCTAssertEqual(selection.style,[MathStyle.display,.script,.scriptScript][style])
                        let plan = try XCTUnwrap(selection.plan)
                        XCTAssertEqual(plan.constructionKey.font,owner.metrics.identity.font)
                        XCTAssertEqual(plan.constructionKey.mathSHA256,owner.metrics.identity.mathSHA256)
                        if plan.kind == .variant { XCTAssertTrue(selection.placements.allSatisfy { $0.baseline.value == 0 }) }
                    }
                }
            }
        }
    }

    func testActualMiddleOwnersNullsHiddenAndNestedFencesUseOriginalRecords() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let sources = [#"\left\{x\middle|x>0\right\}"#,
            #"\left.\frac{x}{y}\middle|z\right)"#,
            #"\left(a{\middle|}b\right)"#,
            #"\left(a\middle|\left[b\middle|c\right]\right)"#]
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:.stixW25(),
            profile:.openTypeW25,maximumRequests:8) { owner in
            for (index,source) in sources.enumerated() {
                let (document,result) = try run(source,key:"c25-middle-\(index)",owner:owner,registry:registry)
                let originals = document.draft.nodes.filter { $0.delimiterIntent != nil }
                XCTAssertTrue(result.fixedDelimiterSelections.isEmpty)
                XCTAssertEqual(Set(result.delimiterSelections.map(\.nodeID)),Set(originals.map(\.id)))
                let nodes = Dictionary(uniqueKeysWithValues:originals.map { ($0.id,$0) })
                for selection in result.delimiterSelections {
                    let node = try XCTUnwrap(nodes[selection.nodeID])
                    XCTAssertEqual(selection.sourceOrigin,node.origin)
                    XCTAssertEqual(selection.intent,node.delimiterIntent)
                    guard case .automatic(let actualOwner,let participates) = selection.intent.size else { return XCTFail("Lost actual middle/endpoint intent") }
                    XCTAssertEqual(selection.fenceID,actualOwner)
                    if selection.intent.side == .middle && !participates { XCTAssertEqual(selection.target.value,1200) }
                    if selection.logicalScalar == nil { XCTAssertNil(selection.plan); XCTAssertTrue(selection.placements.isEmpty) }
                }
            }
        }
    }

    func testActualBinomialStylesAndEmptyFractionsKeepLogicalWidthAndRealOwners() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let sources = [#"\binom{n}{k}"#,#"\dbinom{n}{k}"#,#"\tbinom{n}{k}"#,
            #"\frac{}{}"#,#"\binom{}{}"#,#"\binom{\frac{a}{b}}{k}"#]
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:.stixW25(),
            profile:.openTypeW25,maximumRequests:8) { owner in
            for (index,source) in sources.enumerated() {
                let (document,result) = try run(source,key:"c25-fraction-\(index)",owner:owner,registry:registry)
                let nodes = Dictionary(uniqueKeysWithValues:document.draft.nodes.map { ($0.id,$0) })
                let signs = result.constructionSelections.filter { $0.kind == .fractionLeftDelimiter || $0.kind == .fractionRightDelimiter }
                XCTAssertEqual(signs.count,index == 3 ? 0:2)
                for sign in signs {
                    let node = try XCTUnwrap(nodes[sign.nodeID])
                    XCTAssertEqual(sign.sourceOrigin,node.origin)
                    guard case .fraction = node.kind else { return XCTFail("Implicit sign lost actual fraction owner") }
                    let intent = try XCTUnwrap(node.generalizedFractionIntent)
                    let definitionID = try XCTUnwrap(sign.kind == .fractionLeftDelimiter ? intent.leftDelimiterID:intent.rightDelimiterID)
                    let definition = try XCTUnwrap(OperatorDelimiterContract.delimiterDefinition(id:definitionID))
                    XCTAssertEqual(sign.logicalScalar,definition.logicalText.unicodeScalars.first?.value)
                    XCTAssertEqual(sign.plan.constructionKey.font,owner.metrics.identity.font)
                    XCTAssertEqual(sign.style,index == 2 ? .text:.display)
                }
                if case .laidOut(let layout) = result.outcome {
                    XCTAssertGreaterThan(layout.displayList.metrics.advance.value,0)
                    for node in document.draft.nodes {
                        if case .fraction(_,_,_,false) = node.kind {
                            XCTAssertFalse(layout.displayList.operations.contains {
                                if case .fillRule(_,let owner) = $0 { return owner == node.id }; return false
                            })
                        }
                    }
                    if index == 3 {
                        XCTAssertEqual(layout.displayList.metrics.advance.value,4.8)
                        XCTAssertTrue(layout.displayList.operations.isEmpty)
                        XCTAssertGreaterThan(layout.displayList.metrics.ascent.value,0)
                        XCTAssertGreaterThan(layout.displayList.metrics.descent.value,0)
                    }
                }
            }
        }
    }

    func testActualRulesRetainDecorationOwnerAndEmptyUnderlineLogicalExtent() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let sources = [#"\overline{AB}"#,#"\underline{AB}"#,
            #"\overline{\frac{a}{b}}"#,#"\underline{}"#]
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:.stixW25(),
            profile:.openTypeW25,maximumRequests:8) { owner in
            for (index,source) in sources.enumerated() {
                let (document,result) = try run(source,key:"c25-rule-\(index)",owner:owner,registry:registry)
                let decorations = document.draft.nodes.filter { $0.decorationIntent != nil }
                XCTAssertEqual(decorations.count,1)
                let node = try XCTUnwrap(decorations.first)
                if case .laidOut(let layout) = result.outcome {
                    let rules = layout.displayList.operations.filter {
                        if case .fillRule(_,let owner) = $0 { return owner == node.id }; return false
                    }
                    XCTAssertEqual(rules.count,index == 3 ? 0:1)
                    if index == 3 {
                        XCTAssertTrue(layout.displayList.operations.isEmpty)
                        XCTAssertGreaterThan(layout.displayList.metrics.descent.value,0)
                    }
                }
            }
        }
    }

    func testActualFixedWideNestedAndScriptedAccentsKeepRealNativeGlyphOwners() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let sources = [#"\grave{x}"#,#"\acute{x}"#,#"\hat{x}"#,#"\tilde{x}"#,#"\bar{x}"#,
            #"\breve{x}"#,#"\dot{x}"#,#"\ddot{x}"#,#"\mathring{x}"#,#"\check{x}"#,#"\vec{AB}"#,
            #"\widehat{ABC}"#,#"\widecheck{ABC}"#,#"\widetilde{ABC}"#,#"\utilde{AB}"#,
            #"{\scriptstyle\hat{x}}"#,#"\hat{\widehat{ABC}}"#,#"\widehat{\frac{a}{b}}"#]
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:.stixW25(),
            profile:.openTypeW25,maximumRequests:32) { owner in
            for (index,source) in sources.enumerated() {
                let (document,result) = try run(source,key:"c25-accent-\(index)",owner:owner,registry:registry)
                let decorations = document.draft.nodes.filter { $0.decorationIntent != nil }
                XCTAssertFalse(decorations.isEmpty)
                if case .laidOut(let layout) = result.outcome {
                    for node in decorations {
                        let actual = layout.displayList.operations.filter {
                            if case .glyphs(let run) = $0 { return run.node == node.id }; return false
                        }
                        XCTAssertFalse(actual.isEmpty)
                        for operation in actual {
                            if case .glyphs(let run) = operation {
                                XCTAssertEqual(run.font,owner.metrics.identity.font.id)
                                XCTAssertTrue(run.glyphs.allSatisfy { owner.metrics.preparedPhysicalGlyphs.contains($0.glyph) })
                            }
                        }
                    }
                }
            }
        }
    }

    func testActualAuthoredFractionUnitsAndContinuedStrutsKeepOriginalIntent() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:.stixW25(),
            profile:.openTypeW25,maximumRequests:32) { owner in
            for unit in FeatureLengthUnit.allCases {
                let source = "\\genfrac{}{}{0.1"+unit.rawValue+"}{}{a}{b}"
                let (document,result) = try run(source,key:"c25-unit-"+unit.rawValue,owner:owner,registry:registry)
                let node = try XCTUnwrap(document.draft.nodes.first { $0.generalizedFractionIntent != nil })
                let intent = try XCTUnwrap(node.generalizedFractionIntent)
                guard case .explicit(let length) = intent.thickness else { return XCTFail("Lost authored thickness") }
                XCTAssertEqual(length.value,0.1); XCTAssertEqual(length.unit,unit)
                XCTAssertNotNil(intent.thicknessOrigin)
                if case .laidOut(let layout) = result.outcome {
                    let bars = layout.displayList.operations.compactMap { op -> MathRect? in
                        if case .fillRule(let rect,let id) = op, id == node.id { return rect }; return nil
                    }
                    let bar = try XCTUnwrap(bars.first)
                    XCTAssertEqual(bars.count,1); XCTAssertGreaterThan(bar.height.value,0)
                    if unit == .pt { XCTAssertEqual(bar.height.value,0.2) }
                    if unit == .em { XCTAssertEqual(bar.height.value,2) }
                    if unit == .ex { XCTAssertEqual(bar.height.value,0.946,accuracy:1e-12) }
                }
            }
            for (index,source) in [#"\cfrac{1}{2}"#,#"\cfrac{1}{1+\cfrac{1}{2}}"#].enumerated() {
                let (document,result) = try run(source,key:"c25-continued-\(index)",owner:owner,registry:registry)
                XCTAssertTrue(document.draft.nodes.contains { $0.generalizedFractionIntent?.isContinued == true })
                if case .laidOut(let layout) = result.outcome { XCTAssertGreaterThan(layout.displayList.metrics.ascent.value,17) }
            }
        }
    }

    func testActualTableCellsAndAuthoredGapPreserveDisplayProvenanceAndDepthMinimum() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let sources = [#"\begin{pmatrix}a&b\\c&d\end{pmatrix}"#,
            #"\begin{bmatrix}a&b\\c&d\end{bmatrix}"#,
            #"\begin{matrix*}[r]a&b\\c&d\end{matrix*}"#,
            #"\begin{smallmatrix}a&b\\c&d\end{smallmatrix}"#,
            #"\begin{aligned}a&=b\\[1pt]c&=d\end{aligned}"#,
            #"\begin{align*}a&=b\\[1pt]c&=d\end{align*}"#,
            #"\begin{align*}a&=b\\c&=d\end{align*}"#,
            #"\begin{pmatrix}\frac{a}{b}&c\\d&e\end{pmatrix}"#,
            #"\begin{align*}\frac{1}{2}&=b\\[1pt]c&=d\end{align*}"#,
            #"\begin{align*}\frac{1}{2}&=b\\c&=d\end{align*}"#]
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:.stixW25(),
            profile:.openTypeW25,maximumRequests:16) { owner in
            var separations: [Int:Double] = [:]
            for (index,source) in sources.enumerated() {
                let (document,result) = try run(source,key:"c25-table-\(index)",owner:owner,registry:registry)
                let node = try XCTUnwrap(document.draft.nodes.first { if case .table = $0.kind { return true }; return false })
                guard case .table(let rows,let intent) = node.kind else { return XCTFail("Lost structured table") }
                XCTAssertEqual(rows.count,2)
                for row in rows { for cell in row { XCTAssertFalse(try glyphs(within:cell,document:document,result:result).isEmpty) } }
                if [5,6,8,9].contains(index) {
                    XCTAssertEqual(intent.environment,.alignStar); XCTAssertNotNil(intent.displayProvenance)
                    XCTAssertTrue(intent.ignoredDisplayBreaks.isEmpty)
                    let first = try XCTUnwrap(glyphs(within:rows[0][1],document:document,result:result).first)
                    let second = try XCTUnwrap(glyphs(within:rows[1][1],document:document,result:result).first)
                    separations[index] = first.position.y.value-second.position.y.value
                    if [5,8].contains(index) {
                        let authored = try XCTUnwrap(intent.authoring?.rowDistances.first)
                        XCTAssertEqual(authored.length.value,1); XCTAssertEqual(authored.length.unit,.pt)
                    }
                }
            }
            XCTAssertEqual(try XCTUnwrap(separations[5])-XCTUnwrap(separations[6]),2,accuracy:1e-12)
            XCTAssertEqual(try XCTUnwrap(separations[8]),try XCTUnwrap(separations[9]),accuracy:1e-12)
        }
    }

    func testCharacterAccentScriptsKeepInnerBaseICAndMathKernWithoutCrossingOuterGroup() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let sources = [#"f_i^2"#,#"\hat{f}_i^2"#,#"\widehat{f}_i^2"#,#"\vec{f}_i^2"#,
            #"{\hat{f}}_i^2"#,#"{\scriptstyle f_i^2}"#,#"{\scriptstyle\hat{f}_i^2}"#,#"\overlinesegment{f}_i^2"#]
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:.stixW25(),
            profile:.openTypeW25,maximumRequests:16) { owner in
            var upper: [[PositionedGlyph]] = [], lower: [[PositionedGlyph]] = []
            var baseX: [Double] = []
            for (index,source) in sources.enumerated() {
                let (document,result) = try run(source,key:"c25-accent-script-\(index)",owner:owner,registry:registry)
                let original = try scripts(document)
                upper.append(try glyphs(within:original.upper,document:document,result:result))
                lower.append(try glyphs(within:original.lower,document:document,result:result))
                let baseNode = try XCTUnwrap(document.draft.nodes.first { $0.id == original.base })
                let bodyRoot: NodeID
                if baseNode.decorationIntent != nil, case .group(let child) = baseNode.kind { bodyRoot = child }
                else { bodyRoot = original.base }
                baseX.append(try XCTUnwrap(glyphs(within:bodyRoot,document:document,result:result).first).position.x.value)
                XCTAssertFalse(upper[index].isEmpty); XCTAssertFalse(lower[index].isEmpty)
            }
            for index in [1,2,3] { XCTAssertEqual(upper[index],upper[0]); XCTAssertEqual(lower[index],lower[0]) }
            for pair in [(upper[7],upper[0]),(lower[7],lower[0])] {
                XCTAssertEqual(pair.0.count,pair.1.count)
                for (actual,control) in zip(pair.0,pair.1) {
                    XCTAssertEqual(actual.glyph,control.glyph)
                    XCTAssertEqual(actual.position.x.value-baseX[7],control.position.x.value-baseX[0],accuracy:1e-12)
                    XCTAssertEqual(actual.position.y,control.position.y)
                }
            }
            XCTAssertNotEqual(upper[4],upper[1]) // real enclosing ordgroup prevents direct accent delegation
            XCTAssertEqual(upper[6],upper[5]); XCTAssertEqual(lower[6],lower[5])
        }
    }

    func testImplicitFractionBarsUseDirectLogicalConstructionInBothStyles() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:.stixW25(),
            profile:.openTypeW25,maximumRequests:16) { owner in
            let bars = [(#"\lvert"#,#"\rvert"#,#"\vert"#),(#"\lVert"#,#"\rVert"#,#"\Vert"#)]
            for (index,bar) in bars.enumerated() {
                for style in [0,1] {
                    let source = "\\genfrac{"+bar.0+"}{"+bar.1+"}{0pt}{\(style)}{a}{b}"
                    let (document,result) = try run(source,key:"c25-fraction-classed-bar-\(index)-\(style)",owner:owner,registry:registry)
                    let signs = result.constructionSelections.filter { $0.kind == .fractionLeftDelimiter || $0.kind == .fractionRightDelimiter }
                    XCTAssertEqual(signs.count,2)
                    for sign in signs {
                        let node = try XCTUnwrap(document.draft.nodes.first { $0.id == sign.nodeID })
                        XCTAssertNotNil(node.generalizedFractionIntent)
                        XCTAssertEqual(sign.sourceOrigin,node.origin)
                        XCTAssertEqual(sign.style,style == 0 ? .display:.text)
                        let direct = try owner.metrics.verticalConstruction(for:sign.logicalScalar)
                        XCTAssertEqual(sign.plan.constructionKey,direct.key)
                    }
                    // Ordinary textord bars are accepted metadata arguments but
                    // do not supply the required opening/closing endpoint class.
                    let absentSource = "\\genfrac{"+bar.2+"}{"+bar.2+"}{0pt}{\(style)}{a}{b}"
                    let (absentDocument,absent) = try run(absentSource,key:"c25-fraction-ordinary-bar-\(index)-\(style)",owner:owner,registry:registry)
                    let fraction = try XCTUnwrap(absentDocument.draft.nodes.first { $0.generalizedFractionIntent != nil })
                    let intent = try XCTUnwrap(fraction.generalizedFractionIntent)
                    XCTAssertNil(intent.leftDelimiterID); XCTAssertNil(intent.rightDelimiterID)
                    XCTAssertFalse(absent.constructionSelections.contains {
                        $0.kind == .fractionLeftDelimiter || $0.kind == .fractionRightDelimiter
                    })
                    let (_,empty) = try run("\\genfrac{}{}{0pt}{\(style)}{a}{b}",
                        key:"c25-fraction-empty-endpoints-\(index)-\(style)",owner:owner,registry:registry)
                    guard case .laidOut(let actual) = absent.outcome, case .laidOut(let control) = empty.outcome else {
                        return XCTFail("Ordinary-bar and empty-endpoint controls require actual layouts")
                    }
                    XCTAssertEqual(actual.displayList.metrics,control.displayList.metrics)
                }
            }
        }
    }

    func testTableImplicitSpacingUsesEnclosingStyleAndAuthoredDistancesKeepNominalUnits() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let styles: [(MathStyle,String)] = [(.display,#"\displaystyle "#),(.script,#"\scriptstyle "#),(.scriptScript,#"\scriptscriptstyle "#)]
        let tables: [(TableEnvironment,String,String,String,Double,Double)] = [
            (.matrix,#"\begin{matrix}"#,"&",#"\end{matrix}"#,1,2.4),
            (.aligned,#"\begin{aligned}"#,"&&&",#"\end{aligned}"#,1,2.7),
            (.smallmatrix,#"\begin{smallmatrix}"#,"&",#"\end{smallmatrix}"#,0,1.2),
            (.array,#"\begin{array}{cc}"#,"&",#"\end{array}"#,2,2.4)]
        let distances: [(String,Double)] = [("",0),("[1pt]",2),("[1em]",20)]
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:.stixW25(),
            profile:.openTypeW25,maximumRequests:64) { owner in
            let nominal = try DrawingPoints(20)
            let scriptSize = try owner.metrics.size(for:.script,nominal:nominal)
            for (styleIndex,style) in styles.enumerated() {
                let enclosingSize = try owner.metrics.size(for:style.0,nominal:nominal)
                let axis = try owner.metrics.data.points(owner.metrics.data.length(.axisHeight),at:enclosingSize)
                for (tableIndex,table) in tables.enumerated() {
                    for (distanceIndex,distance) in distances.enumerated() {
                        let source = "{"+style.1+table.1+table.2+#"\\"#+distance.0+table.2+table.3+"}"
                        let (document,result) = try run(source,key:"c25-table-frame-\(styleIndex)-\(tableIndex)-\(distanceIndex)",owner:owner,registry:registry)
                        let node = try XCTUnwrap(document.draft.nodes.first { if case .table = $0.kind { return true }; return false })
                        guard case .table(let rows,let intent) = node.kind, case .laidOut(let layout) = result.outcome else {
                            return XCTFail("Required real empty-cell table layout")
                        }
                        XCTAssertEqual(intent.environment,table.0); XCTAssertEqual(rows.count,2)
                        XCTAssertEqual(rows.map(\.count),[tableIndex == 1 ? 4:2,tableIndex == 1 ? 4:2])
                        XCTAssertTrue(document.draft.nodes.contains { $0.mathStyle == style.0 })
                        XCTAssertTrue(layout.displayList.operations.isEmpty)
                        let expectedWidth = table.0 == .smallmatrix ? 2*0.2778*scriptSize.value : table.4*enclosingSize.value
                        let height = table.5*enclosingSize.value+distance.1
                        XCTAssertEqual(layout.displayList.metrics.advance.value,expectedWidth,accuracy:1e-12)
                        XCTAssertEqual(layout.displayList.metrics.ascent.value,height/2+axis.value,accuracy:1e-12)
                        XCTAssertEqual(layout.displayList.metrics.descent.value,height/2-axis.value,accuracy:1e-12)
                        if distanceIndex > 0 {
                            let authored = try XCTUnwrap(intent.authoring?.rowDistances.first)
                            XCTAssertEqual(authored.length.value,1)
                            XCTAssertEqual(authored.length.unit,distanceIndex == 1 ? .pt:.em)
                            XCTAssertFalse(authored.origin.spans.isEmpty)
                        }
                    }
                }
            }
        }
    }

    func testTableCellStyleResetsKeepActualGlyphSizesInsideEnclosingScripts() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let styles = [#"\displaystyle "#,#"\scriptstyle "#,#"\scriptscriptstyle "#]
        let environments = ["matrix","aligned","smallmatrix","array"]
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:.stixW25(),
            profile:.openTypeW25,maximumRequests:16) { owner in
            for (styleIndex,prefix) in styles.enumerated() {
                for (tableIndex,environment) in environments.enumerated() {
                    let source = "{"+prefix+"\\begin{"+environment+"}"+(environment == "array" ? "{cc}":"")+#"a&b\\c&d\end{"#+environment+"}}"
                    let (document,result) = try run(source,key:"c25-table-cell-reset-\(styleIndex)-\(tableIndex)",owner:owner,registry:registry)
                    let table = try XCTUnwrap(document.draft.nodes.first { if case .table = $0.kind { return true }; return false })
                    guard case .table(let rows,let intent) = table.kind, case .laidOut(let layout) = result.outcome else {
                        return XCTFail("Required actual cell-style reset layout")
                    }
                    let expected = try owner.metrics.size(for:intent.cellStyle,nominal:.init(20))
                    var glyphCount = 0
                    for row in rows { for cell in row {
                        XCTAssertFalse(try glyphs(within:cell,document:document,result:result).isEmpty)
                    } }
                    for operation in layout.displayList.operations {
                        if case .glyphs(let run) = operation {
                            XCTAssertEqual(run.pointSize,expected)
                            XCTAssertEqual(run.font,owner.metrics.identity.font.id)
                            glyphCount += run.glyphs.count
                        }
                    }
                    XCTAssertEqual(glyphCount,4)
                }
            }
        }
    }

    func testRealSourceSegmentsRemainEndCappedPathsAndKeepTheirActualOwners() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let sources = [#"\overlinesegment{AB}"#,#"\underlinesegment{AB}"#,
            #"\overlinesegment{}"#,#"\underlinesegment{}"#,
            #"\overlinesegment{\frac{a}{b}}"#,#"{\scriptstyle\underlinesegment{AB}}"#]
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:.stixW25(),
            profile:.openTypeW25,maximumRequests:8) { owner in
            for (index,source) in sources.enumerated() {
                let (document,result) = try run(source,key:"c25-segment-\(index)",owner:owner,registry:registry)
                let segment = try XCTUnwrap(document.draft.nodes.first { $0.decorationIntent?.kind == .overlinesegment || $0.decorationIntent?.kind == .underlinesegment })
                if case .laidOut(let layout) = result.outcome {
                    let paths = layout.displayList.operations.compactMap { op -> [PathElement]? in
                        if case .fillPath(let elements,let id) = op, id == segment.id { return elements }; return nil
                    }
                    XCTAssertEqual(paths.count,1); XCTAssertEqual(paths.first?.count,13)
                    XCTAssertFalse(layout.displayList.operations.contains {
                        if case .fillRule(_,let id) = $0 { return id == segment.id }; return false
                    })
                    XCTAssertGreaterThan(layout.displayList.metrics.advance.value,0)
                }
            }
        }
    }
}
