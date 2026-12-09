import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Real font preparation and public layout, manual shared DTO input only.
/// B source/Core and D drawing are explicitly outside these controls.
final class FeatureTypedLayoutTests: XCTestCase {
    private func owner() throws -> KaTeXFontProvider {
        let r = try RegistrySnapshot.featuresPrimary()
        return try .init(context:.featuresPrimary, operatorSelection:r.operatorDelimiterSelection(),
            tableSelection:r.tableSelection(),authoringSelection:r.authoringSelection(),featureSelection:r.featureSelection())
    }
    private func document(_ kind: DecorationKind, count: Int? = nil, label: Bool = false,
                          opposite: Bool = false, accentScript: Bool = false, labelCount: Int = 1, style: MathStyle = .text,
                          emptyBody: Bool = false, mode: MathMode = .inline,
                          budget: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let source = SourceDocument(key:.init(documentID:"C15.typed."+kind.rawValue,revision:1),
            text:"C15 manual typed contract input; not parsed TeX",profile:.katex019)
        let origin = NotationOrigin(spans:[try source.span(0..<source.text.utf8.count)])
        let body = NotationNode(id:.init(rawValue:109),kind:emptyBody ? .row([]) : .atom(text:"x",role:.identifier,atomClass:.ordinary,variant:.italic),origin:origin)
        let decor = NotationNode(id:.init(rawValue:47),kind:.group(body.id),
            origin:.init(spans:origin.spans,recipeID:FeatureContract.decorationRecipeID(kind)),
            decorationIntent:.init(kind:kind,nucleus:emptyBody ? .composite : .character,wideSourceItems:count))
        var nodes = [body,decor], root = decor.id
        if accentScript {
            let script = NotationNode(id:.init(rawValue:223),kind:.atom(text:"A",role:.identifier,atomClass:.ordinary,variant:.normal),origin:origin)
            let wrapper = NotationNode(id:.init(rawValue:89),kind:.scripts(base:decor.id,lower:nil,upper:script.id,placement:.side),origin:origin)
            nodes += [script,wrapper]; root = wrapper.id
        }
        if label {
            let text: NotationNode
            if labelCount == 1 {
                text = .init(id:.init(rawValue:211),kind:.atom(text:"A",role:.identifier,atomClass:.ordinary,variant:.normal),origin:origin)
            } else {
                let letters = (0..<labelCount).map { i in
                    NotationNode(id:.init(rawValue:UInt32(700+i)),kind:.atom(text:"A",role:.identifier,atomClass:.ordinary,variant:.normal),origin:origin)
                }
                nodes += letters
                text = .init(id:.init(rawValue:211),kind:.row(letters.map(\.id)),origin:origin)
            }
            let wrapper = NotationNode(id:.init(rawValue:83),kind:.scripts(base:decor.id,
                lower:kind == .underbrace ? text.id : nil,upper:kind == .overbrace ? text.id : nil,placement:.limits),origin:origin)
            nodes += [text,wrapper]; root = wrapper.id
            if opposite {
                let side = NotationNode(id:.init(rawValue:303),kind:.atom(text:"b",role:.identifier,atomClass:.ordinary,variant:.italic),origin:origin)
                let outer = NotationNode(id:.init(rawValue:17),kind:.scripts(base:wrapper.id,
                    lower:kind == .overbrace ? side.id : nil,upper:kind == .underbrace ? side.id : nil,placement:.side),origin:origin)
                nodes += [side,outer]; root = outer.id
            }
        }
        let styled = NotationNode(id:.init(rawValue:521),kind:.row([root]),origin:origin,mathStyle:style)
        nodes.append(styled)
        return try .init(.init(sources:.init(primary:source),registry:RegistrySnapshot.featuresPrimaryIdentity,
            mode:mode,producer:.manualContractFixture(id:"C15.feature-typed-not-B"),root:styled.id,nodes:nodes,
            atomContractRevision:FeatureContract.revision),budgets:budget)
    }
    private func laid(_ doc: ValidatedNotationDocument, owner: KaTeXFontProvider) throws -> LayoutResult {
        let request = try LayoutRequest(notation:doc,profile:.rhoeTeXFeaturesV1,nominalSize:DrawingPoints(20),resources:owner.closure)
        guard case .laidOut(let result) = try KaTeXLayout(metrics:owner.metrics).layout(request) else {
            throw ContractError.invalid("Typed primary layout unavailable")
        }
        return result
    }
    private func fractionDocument(_ command: FeatureFractionCommand, outer: MathStyle) throws -> ValidatedNotationDocument {
        let source = SourceDocument(key:.init(documentID:"C15.typed-fraction."+command.rawValue,revision:1),text:"manual shared fraction DTO; not TeX",profile:.katex019)
        let origin = NotationOrigin(spans:[try source.span(0..<source.text.utf8.count)])
        let n = NotationNode(id:.init(rawValue:19),kind:.atom(text:"x",role:.identifier,atomClass:.ordinary,variant:.italic),origin:origin)
        let d = NotationNode(id:.init(rawValue:73),kind:.atom(text:"y",role:.identifier,atomClass:.ordinary,variant:.italic),origin:origin)
        let binomial = [.binom,.dbinom,.tbinom].contains(command)
        let forced: FeatureFractionStyle = [.dfrac,.dbinom].contains(command) ? .display : [.tfrac,.tbinom].contains(command) ? .text : .inherited
        let intent = GeneralizedFractionIntent(command:command,style:forced,thickness:binomial ? .none : .defaultRule,
                                               leftDelimiterID:binomial ? "(" : nil,rightDelimiterID:binomial ? ")" : nil)
        let fraction = NotationNode(id:.init(rawValue:31),kind:.fraction(numerator:n.id,denominator:d.id,style:forced.legacyStyle,bar:!binomial),
            origin:.init(spans:origin.spans,recipeID:FeatureContract.fractionRecipeID(command)),generalizedFractionIntent:intent)
        let root = NotationNode(id:.init(rawValue:401),kind:.row([fraction.id]),origin:origin,mathStyle:outer)
        return try .init(.init(sources:.init(primary:source),registry:RegistrySnapshot.featuresPrimaryIdentity,mode:.inline,
            producer:.manualContractFixture(id:"C15.feature-typed-not-B"),root:root.id,nodes:[d,root,n,fraction],atomContractRevision:FeatureContract.revision))
    }
    func testAllFivePrimaryFractionsRetainForcedStyleAndRealDelimiterGlyphs() throws {
        let p = try owner(); defer { try? p.close() }
        for command in FeatureFractionCommand.allCases where command.isPrimary {
            for outer in [MathStyle.display,.text,.script,.scriptScript] {
                let result = try laid(fractionDocument(command,outer:outer),owner:p)
                let binomial = [.binom,.dbinom,.tbinom].contains(command)
                let runs = result.displayList.operations.compactMap { op -> GlyphRun? in if case .glyphs(let run) = op { return run }; return nil }
                XCTAssertEqual(runs.count,binomial ? 4 : 2)
                XCTAssertEqual(result.displayList.operations.filter { if case .fillRule = $0 { return true }; return false }.count,binomial ? 0 : 1)
                if [.dfrac,.dbinom].contains(command) {
                    XCTAssertEqual(runs.first(where:{$0.node?.rawValue == 19})?.pointSize.value,20)
                }
                if [.tfrac,.tbinom].contains(command) {
                    XCTAssertEqual(runs.first(where:{$0.node?.rawValue == 19})?.pointSize.value,14)
                }
            }
        }
    }
    func testAllEighteenPrimaryDecorationsUseExactPreparedFontsOrFinitePaths() throws {
        let p = try owner(); defer { try? p.close() }
        for kind in DecorationKind.allCases where kind.isPrimary {
            let count: Int? = [.widehat,.widecheck,.widetilde].contains(kind) ? 1 : nil
            let doc = try document(kind,count:count), result = try laid(doc,owner:p)
            XCTAssertEqual(result.request.notation,doc)
            XCTAssertEqual(result.displayList.producer,.layoutEngine(revision:KaTeXLayout.featuresRevision))
            XCTAssertGreaterThan(result.displayList.metrics.ascent.value,0)
            XCTAssertTrue(result.displayList.operations.contains { if case .glyphs = $0 { return true }; return false })
            if [.vec,.widehat,.widecheck,.widetilde,.overbrace,.underbrace].contains(kind) {
                XCTAssertTrue(result.displayList.operations.contains { if case .fillPath = $0 { return true }; return false })
            }
        }
    }
    func testAllWideVariantsUseSourceCardinalityAndDoNotLeakClipState() throws {
        let p = try owner(); defer { try? p.close() }
        let expected = [0.24,0.30,0.30,0.42]
        for (i,count) in [1,2,4,6].enumerated() {
            let result = try laid(document(.widehat,count:count),owner:p)
            let clip = try XCTUnwrap(result.displayList.operations.compactMap { op -> MathRect? in if case .clip(let r) = op { return r }; return nil }.first)
            XCTAssertEqual(clip.height.value,expected[i]*20,accuracy:1e-12)
            let pushes = result.displayList.operations.filter { if case .pushState = $0 { return true }; return false }.count
            let pops = result.displayList.operations.filter { if case .popState = $0 { return true }; return false }.count
            XCTAssertEqual(pushes,1); XCTAssertEqual(pops,1)
        }
    }
    func testEmptyWideAccentsKeepLogicalHeightWithoutInventingPaintOrAdvance() throws {
        let p = try owner(); defer { try? p.close() }
        for kind in [DecorationKind.widecheck,.widehat,.widetilde] {
            let localHeight = kind == .widetilde ? 0.26 : 0.24
            for (style,multiplier) in [(MathStyle.display,1.0),(.text,1.0),(.script,0.7),(.scriptScript,0.5)] {
                for mode in [MathMode.inline,.display] {
                    // Deliberately uses the helper's nonsequential IDs and an actual empty
                    // row. A zero source cardinality selects shape 1; it is not a draw command.
                    let doc = try document(kind,count:0,style:style,emptyBody:true,mode:mode)
                    let result = try laid(doc,owner:p), list = result.displayList
                    XCTAssertEqual(result.request.notation,doc)
                    XCTAssertEqual(Set(list.knownNodes),Set(doc.draft.nodes.map(\.id)))
                    XCTAssertEqual(list.resources,p.closure)
                    XCTAssertEqual(list.metrics.advance.value,0)
                    XCTAssertEqual(list.metrics.ascent.value,localHeight * 20 * multiplier,accuracy:1e-12)
                    XCTAssertEqual(list.metrics.descent.value,0)
                    XCTAssertEqual(list.metrics.inkBounds.width.value,0)
                    XCTAssertEqual(list.metrics.inkBounds.height.value,0)
                    XCTAssertTrue(list.operations.isEmpty)
                }
            }
            // The boundary is the actual empty geometry, not a blanket exemption for
            // wide decorations: a nonempty nucleus must still generate its finite path.
            let nonempty = try laid(document(kind,count:1),owner:p)
            XCTAssertGreaterThan(nonempty.displayList.metrics.advance.value,0)
            XCTAssertTrue(nonempty.displayList.operations.contains { if case .fillPath = $0 { return true }; return false })
        }
    }
    func testBraceLabelAndOppositeScriptPreserveEachActualChildExactlyOnce() throws {
        let p = try owner(); defer { try? p.close() }
        for kind in [DecorationKind.overbrace,.underbrace] {
            let doc = try document(kind,label:true,opposite:true,style:.script), result = try laid(doc,owner:p)
            let glyphs = result.displayList.operations.compactMap { op -> GlyphRun? in if case .glyphs(let run) = op { return run }; return nil }
            XCTAssertEqual(glyphs.count,3)
            XCTAssertEqual(Set(glyphs.compactMap(\.node)).count,3)
            XCTAssertEqual(glyphs.first(where:{$0.node?.rawValue == 109})?.pointSize.value,20)
            XCTAssertEqual(glyphs.first(where:{$0.node?.rawValue == 211})?.pointSize.value,10)
            XCTAssertEqual(glyphs.first(where:{$0.node?.rawValue == 303})?.pointSize.value,10)
            XCTAssertEqual(result.displayList.operations.filter { if case .fillPath = $0 { return true }; return false }.count,3)
        }
    }
    func testCharacterAccentScriptsUseUndecoratedAttachmentRatherThanAccentHeight() throws {
        let p = try owner(); defer { try? p.close() }
        for kind in [DecorationKind.hat,.vec,.widehat] {
            let result = try laid(document(kind,count:kind == .widehat ? 6 : nil,accentScript:true),owner:p)
            let script = try XCTUnwrap(result.displayList.operations.compactMap { op -> GlyphRun? in
                if case .glyphs(let run) = op, run.node?.rawValue == 223 { return run }; return nil
            }.first)
            XCTAssertEqual(script.glyphs.first?.position.y.value ?? 0,7.26,accuracy:1e-12)
            XCTAssertEqual(script.pointSize.value,14)
        }
    }
    func testWiderBraceLabelsExpandAdvanceWithoutStretchingTheOriginalThreePaths() throws {
        let p = try owner(); defer { try? p.close() }
        func clips(_ result: LayoutResult) -> [MathRect] {
            result.displayList.operations.compactMap { if case .clip(let rect) = $0 { return rect }; return nil }
        }
        func paths(_ result: LayoutResult) -> [[PathElement]] {
            result.displayList.operations.compactMap { if case .fillPath(let path, _) = $0 { return path }; return nil }
        }
        func horizontalSpan(_ path: [PathElement]) throws -> Double {
            let values = path.flatMap { element -> [Double] in
                switch element {
                case .move(let p), .line(let p): [p.x.value]
                case .cubic(let a, let b, let p): [a.x.value,b.x.value,p.x.value]
                case .close: []
                }
            }
            let maximum = try XCTUnwrap(values.max()), minimum = try XCTUnwrap(values.min())
            return maximum - minimum
        }
        for kind in [DecorationKind.overbrace,.underbrace] {
            let bare = try laid(document(kind),owner:p)
            let wide = try laid(document(kind,label:true,labelCount:6),owner:p)
            XCTAssertGreaterThan(wide.displayList.metrics.advance.value,bare.displayList.metrics.advance.value)
            let bareClips = clips(bare), wideClips = clips(wide)
            let barePaths = paths(bare), widePaths = paths(wide)
            XCTAssertEqual(bareClips.count,3); XCTAssertEqual(wideClips.count,3)
            XCTAssertEqual(barePaths.count,3); XCTAssertEqual(widePaths.count,3)
            for (a,b) in zip(bareClips,wideClips) {
                XCTAssertEqual(b.width.value,a.width.value,accuracy:1e-12)
                XCTAssertEqual(b.height.value,a.height.value,accuracy:1e-12)
            }
            for (a,b) in zip(barePaths,widePaths) {
                XCTAssertEqual(try horizontalSpan(b),try horizontalSpan(a),accuracy:1e-9)
            }
            let labelGlyphs = wide.displayList.operations.compactMap { op -> GlyphRun? in
                if case .glyphs(let run) = op, let id = run.node, (700..<706).contains(id.rawValue) { return run }; return nil
            }
            XCTAssertEqual(labelGlyphs.count,6)
            XCTAssertEqual(Set(labelGlyphs.compactMap(\.node)).count,6)
        }
    }
    func testFeaturePathBudgetFailsClosedInsteadOfPublishingPartialList() throws {
        let p = try owner(); defer { try? p.close() }
        let budgets = EngineBudgets(drawOperations:8)
        let doc = try document(.overbrace,budget:budgets)
        let request = try LayoutRequest(notation:doc,profile:.rhoeTeXFeaturesV1,nominalSize:DrawingPoints(20),resources:p.closure)
        guard case .failed(let diagnostics) = try KaTeXLayout(metrics:p.metrics).layout(request) else { return XCTFail("Unbounded feature output") }
        XCTAssertEqual(diagnostics.first?.code,.resourceExhausted)
    }
}
