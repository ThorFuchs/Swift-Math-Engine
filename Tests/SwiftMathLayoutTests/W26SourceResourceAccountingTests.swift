import Foundation
import Darwin
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources
import SwiftMathLayout

/// Actual B source and C creating-thread owner; no constructed notation. These
/// tests qualify opt-in inspection independently of the new v2 B dependency.
final class W26SourceResourceAccountingTests: XCTestCase {
    private func encoded<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }

    private func compare(_ text: String, key: String, mode: MathMode, owner: OpenTypeFontProvider,
                         registry: RegistrySnapshot) throws -> (ValidatedNotationDocument, OpenTypeLayoutEvaluation) {
        var physical: UInt64 = 0
        XCTAssertEqual(pthread_threadid_np(nil,&physical),0)
        XCTAssertEqual(owner.creatingPhysicalThread,physical)
        let input = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:key,revision:1),
            text:text,profile:W24Contract.sourceProfile)),registry:registry.identity,mode:mode)
        guard case .compiled(let document) = try TeXCompiler(registry:registry).compile(input) else {
            throw ContractError.invalid("Required actual accounting-control source did not compile")
        }
        let original = try encoded(document)
        let projection = try OpenTypeSemanticProjector().project(document,profile:.openTypeW25)
        let request = try LayoutRequest(notation:document,profile:.openTypeW25,nominalSize:.init(20),resources:owner.closure)
        let engine = try OpenTypeLayout(metrics:owner.metrics,projection:projection,requestGate:owner.requestGate)
        let result = try owner.perform(token:.init(id:key,generation:1),request:request) { active in
            guard case .prepared = try active.prepare(.init(profile:request.profile,resources:request.resources)) else {
                throw ContractError.invalid("Accounting-control preparation refused")
            }
            let ordinary = try engine.layoutWithSelections(request)
            let observed = try engine.layoutWithResourceAccounting(request)
            XCTAssertNil(ordinary.resourceAccounting)
            XCTAssertFalse(String(decoding:try self.encoded(ordinary),as:UTF8.self).contains("resourceAccounting"))
            XCTAssertEqual(try self.encoded(ordinary.outcome),try self.encoded(observed.outcome))
            XCTAssertEqual(try self.encoded(ordinary.delimiterSelections),try self.encoded(observed.delimiterSelections))
            XCTAssertEqual(try self.encoded(ordinary.constructionSelections),try self.encoded(observed.constructionSelections))
            XCTAssertEqual(try self.encoded(ordinary.fixedDelimiterSelections),try self.encoded(observed.fixedDelimiterSelections))
            return observed
        }
        XCTAssertEqual(try encoded(document),original)
        let accounting = try XCTUnwrap(result.resourceAccounting)
        XCTAssertEqual(accounting.profile,request.profile)
        XCTAssertEqual(accounting.resource,owner.metrics.identity)
        XCTAssertEqual(accounting.nominalSize,request.nominalSize)
        let budgets = accounting.terminalBudgets
        XCTAssertEqual(budgets.chargedAdditionalOutputUnits+budgets.remainingAdditionalOutputUnits,
                       budgets.outputLimit-budgets.reservedProjectionScalars)
        XCTAssertGreaterThanOrEqual(budgets.chargedGeometryWork,0)
        XCTAssertGreaterThanOrEqual(budgets.remainingGeometryWork,0)
        if case .laidOut(let layout) = result.outcome {
            XCTAssertEqual(layout.request,request)
            XCTAssertEqual(Set(layout.displayList.knownNodes),Set(document.draft.nodes.map(\.id)))
        } else { XCTFail("Required ordinary control did not lay out: \(result.outcome)") }
        return (document,result)
    }

    func testAutomaticAttemptKeepsOriginalOwnersAndExactPhysicalConstruction() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:.stixW25(),
            profile:.openTypeW25,maximumRequests:4) { owner in
            for (index,text) in [#"\left(\frac{a}{b}\right)"#,#"\left.\frac{a}{b}\right)"#].enumerated() {
                let (document,result) = try compare(text,key:"C26.accounting.\(index)",mode:.display,owner:owner,registry:registry)
                let accounting = try XCTUnwrap(result.resourceAccounting)
                let last = try XCTUnwrap(accounting.lastAutomaticDelimiterAttempt)
                let node = try XCTUnwrap(document.draft.nodes.first { $0.id == last.nodeID })
                XCTAssertEqual(last.sourceOrigin,node.origin)
                let intent = try XCTUnwrap(node.delimiterIntent)
                guard case .automatic(let fence,_) = intent.size else {
                    return XCTFail("Accounting lost original automatic delimiter intent")
                }
                XCTAssertEqual(last.fenceID,fence)
                XCTAssertEqual(last.attempt.constructionKey.font,owner.metrics.identity.font)
                XCTAssertEqual(last.attempt.constructionKey.mathSHA256,owner.metrics.identity.mathSHA256)
                XCTAssertTrue(last.attempt.succeeded)
                XCTAssertEqual(accounting.automaticPlannerAttempts,result.delimiterSelections.filter { $0.logicalScalar != nil }.count)
                XCTAssertEqual(last.budgetsBefore.remainingPlannerWork-last.budgetsAfter.remainingPlannerWork,last.attempt.workEntries)
                XCTAssertEqual(last.budgetsBefore.remainingConstructionParts-last.budgetsAfter.remainingConstructionParts,
                               last.attempt.generatedPartInstances)
            }
            // Same physical owner after both requests, not a new recovery owner.
            _ = try compare("x",key:"C26.accounting.recovery",mode:.inline,owner:owner,registry:registry)
        }
    }

    func testAccentControlsConserveWholeOutcomesAcrossModesStylesAndWrapping() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let controls = [#"x_i^2"#,#"\hat{x}_i^2"#,#"\widehat{x}_i^2"#,#"\widehat{AB}_i^2"#,#"\hat{\hat{x}}^2"#]
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW25Data(),identity:.stixW25(),
            profile:.openTypeW25,maximumRequests:64) { owner in
            var ordinal = 0
            for mode in [MathMode.inline,.display] {
                for prefix in ["",#"\scriptstyle "#,#"\scriptscriptstyle "#] {
                    for control in controls {
                        for wrapped in [false,true] {
                            let body = prefix+control, text = wrapped ? "{"+body+"}":body
                            let (_,result) = try compare(text,key:"C26.accent.accounting.\(ordinal)",mode:mode,owner:owner,registry:registry)
                            ordinal += 1
                            let accounting = try XCTUnwrap(result.resourceAccounting)
                            XCTAssertEqual(accounting.automaticPlannerAttempts,0)
                            XCTAssertNil(accounting.lastAutomaticDelimiterAttempt)
                        }
                    }
                }
            }
        }
    }
}
