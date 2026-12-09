import Darwin
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources
import SwiftMathLayout

/// Requires E's real B v2 implementation to be joined before execution. Never
/// substitute a manually authored projection or relax the production gate.
final class W26SourceTableLayoutTests: XCTestCase {
    private func run(_ source: String, key: String, mode: MathMode,
                     profile: LayoutProfile = .openTypeW25V2) throws -> (ValidatedNotationDocument, OpenTypeLayoutEvaluation) {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let input = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:key,revision:1),
            text:source,profile:W24Contract.sourceProfile)),registry:registry.identity,mode:mode)
        guard case .compiled(let document) = try TeXCompiler(registry:registry).compile(input) else {
            throw ContractError.invalid("Required original table source did not compile")
        }
        let projection = try OpenTypeSemanticProjector().project(document,profile:profile)
        XCTAssertEqual(projection.document,document)
        return try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:OpenTypeW26Contract.resources,
            profile:profile) { owner in
            var physical: UInt64 = 0; XCTAssertEqual(pthread_threadid_np(nil,&physical),0)
            XCTAssertEqual(physical,owner.creatingPhysicalThread)
            let request = try LayoutRequest(notation:document,profile:profile,nominalSize:.init(20),resources:owner.closure)
            let engine = try OpenTypeLayout(metrics:owner.metrics,projection:projection,requestGate:owner.requestGate)
            let value = try owner.perform(token:.init(id:key,generation:1),request:request) { active in
                guard case .prepared(let receipt) = try active.prepare(.init(profile:profile,resources:owner.closure)) else {
                    throw ContractError.invalid("Real table preparation refused")
                }
                XCTAssertEqual(receipt.providerRevision,profile == .openTypeW25V2 ? OpenTypeW26Contract.providerProducer:OpenTypeW25Contract.providerProducer)
                return try engine.layoutWithResourceAccounting(request)
            }
            if case .laidOut(let result) = value.outcome {
                XCTAssertEqual(result.request,request)
                XCTAssertEqual(result.displayList.producer,.layoutEngine(revision:try OpenTypeLayout.revision(for:profile)))
                XCTAssertEqual(Set(result.displayList.knownNodes),Set(document.draft.nodes.map(\.id)))
            }
            return (document,value)
        }
    }

    func testNegativeFinalSourceDistanceTranslatesActualRowsInBothModesAndEnclosingStyles() throws {
        var ordinal = 0
        for mode in [MathMode.inline,.display] {
            for prefix in ["",#"\scriptstyle "#,#"\scriptscriptstyle "#] {
                let normal = "{"+prefix+#"\begin{array}{c}{}\\{}\end{array}"#+"}"
                let trailing = "{"+prefix+#"\begin{array}{c}{}\\{}\\[-1pt]\end{array}"#+"}"
                let (_,a) = try run(normal,key:"C26.table.normal.\(ordinal)",mode:mode)
                let (document,b) = try run(trailing,key:"C26.table.trailing.\(ordinal)",mode:mode)
                ordinal += 1
                guard case .laidOut(let first) = a.outcome, case .laidOut(let last) = b.outcome else {
                    return XCTFail("Real v2 signed-flow table unavailable")
                }
                let table = try XCTUnwrap(document.draft.nodes.first { if case .table = $0.kind { return true }; return false })
                guard case .table(let rows,let intent) = table.kind else { return XCTFail("Lost real table") }
                XCTAssertEqual(rows.count,2)
                let distance = try XCTUnwrap(intent.authoring?.rowDistances.last)
                XCTAssertEqual(distance.row,1); XCTAssertEqual(distance.length.value,-1); XCTAssertEqual(distance.length.unit,.pt)
                XCTAssertFalse(distance.origin.spans.isEmpty)
                XCTAssertTrue(first.displayList.operations.isEmpty && last.displayList.operations.isEmpty)
                XCTAssertEqual(last.displayList.metrics.advance,first.displayList.metrics.advance)
                XCTAssertEqual(last.displayList.metrics.ascent.value,first.displayList.metrics.ascent.value-1,accuracy:1e-10)
                XCTAssertEqual(last.displayList.metrics.descent.value,first.displayList.metrics.descent.value+1,accuracy:1e-10)
            }
        }
    }

    func testSolidRuleOwnersAndRepeatedSeparatorWidthAreRealSourceWhileV1StillRefuses() throws {
        let source = #"\begin{array}{||c||}\hline\hline a\\\hline\hline b\\\hline\hline\end{array}"#
        for mode in [MathMode.inline,.display] {
            let key = "C26.table.rules."+mode.rawValue
            let (document,actual) = try run(source,key:key,mode:mode)
            let (_,control) = try run(#"\begin{array}{c}a\\b\end{array}"#,key:key+".control",mode:mode)
            let (_,old) = try run(source,key:key+".v1",mode:mode,profile:.openTypeW25)
            guard case .laidOut(let layout) = actual.outcome, case .laidOut(let plain) = control.outcome else {
                return XCTFail("Real v2 source rules unavailable")
            }
            guard case .unsupported = old.outcome else { return XCTFail("Historical v1 rule refusal changed") }
            let node = try XCTUnwrap(document.draft.nodes.first { if case .table = $0.kind { return true }; return false })
            guard case .table(_,let intent) = node.kind else { return XCTFail("Lost source table owner") }
            let authoring = try XCTUnwrap(intent.authoring)
            XCTAssertEqual(authoring.horizontalRules.count,6); XCTAssertEqual(authoring.verticalRules.count,4)
            XCTAssertTrue((authoring.horizontalRules+authoring.verticalRules).allSatisfy { !$0.origin.spans.isEmpty })
            let rules = layout.displayList.operations.compactMap { operation -> MathRect? in
                if case .fillRule(let rect,let owner) = operation, owner == node.id { return rect }; return nil
            }
            XCTAssertEqual(rules.count,10)
            XCTAssertTrue(rules.allSatisfy { $0.width.value > 0 && $0.height.value > 0 })
            XCTAssertEqual(layout.displayList.metrics.advance.value,plain.displayList.metrics.advance.value+8,accuracy:1e-10)
            let accounting = try XCTUnwrap(actual.resourceAccounting)
            XCTAssertEqual(accounting.terminalBudgets.chargedTableDecorationOperations,10)
        }
    }
}
