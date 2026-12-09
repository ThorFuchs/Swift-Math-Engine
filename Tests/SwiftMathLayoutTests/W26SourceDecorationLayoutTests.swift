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

/// Actual E/B v4 branch required; no hand-built projection or source reparsing.
final class W26SourceDecorationLayoutTests: XCTestCase {
    private func run(_ source: String, key: String, mode: MathMode, sourceKey: SourceKey? = nil, owner: OpenTypeFontProvider,
                     registry: RegistrySnapshot) throws -> (ValidatedNotationDocument,OpenTypeLayoutEvaluation) {
        let input = try CompileRequest(sources:.init(primary:.init(key:sourceKey ?? .init(documentID:key,revision:1),text:source,
            profile:W24Contract.sourceProfile)),registry:registry.identity,mode:mode)
        guard case .compiled(let document) = try TeXCompiler(registry:registry).compile(input) else {
            throw ContractError.invalid("Required actual decoration source did not compile")
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let original = try encoder.encode(document)
        let projection = try OpenTypeSemanticProjector().project(document,profile:.openTypeW25V4)
        XCTAssertEqual(projection.document,document)
        XCTAssertEqual(projection.producer,OpenTypeW26DecorationContract.projectionProducer)
        let request = try LayoutRequest(notation:document,profile:.openTypeW25V4,nominalSize:.init(20),resources:owner.closure)
        let engine = try OpenTypeLayout(metrics:owner.metrics,projection:projection,requestGate:owner.requestGate)
        var physical: UInt64 = 0; XCTAssertEqual(pthread_threadid_np(nil,&physical),0)
        XCTAssertEqual(physical,owner.creatingPhysicalThread)
        let token = RequestToken(id:key,generation:1)
        let evaluation = try owner.perform(token:token,request:request) { active in
            guard case .prepared(let receipt) = try active.prepare(.init(profile:request.profile,resources:request.resources)) else {
                throw ContractError.invalid("Exact v4 preparation refused")
            }
            XCTAssertEqual(receipt.providerRevision,OpenTypeW26DecorationContract.providerProducer)
            return try engine.layoutWithResourceAccounting(request)
        }
        XCTAssertEqual(try encoder.encode(document),original)
        if case .laidOut(let layout) = evaluation.outcome {
            XCTAssertEqual(layout.request,request)
            XCTAssertEqual(layout.displayList.producer,.layoutEngine(revision:OpenTypeW26DecorationContract.layoutProducer))
            XCTAssertEqual(Set(layout.displayList.knownNodes),Set(document.draft.nodes.map(\.id)))
        }
        if let path = ProcessInfo.processInfo.environment["RHOE_C26_DECORATION_EVIDENCE_DIR"] {
            struct Record: Encodable {
                let evidenceKey: String
                let token: RequestToken
                let input: CompileRequest
                let projection: OpenTypeSemanticProjection
                let request: LayoutRequest
                let evaluation: OpenTypeLayoutEvaluation
                let owner: UUID
                let physicalThread: UInt64
                let coreDrawOptical = "notRunByThisFrameworkMethod"
            }
            let directory = URL(fileURLWithPath:path,isDirectory:true)
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            // Exact UTF-8 bytes keep Overrightarrow and overrightarrow distinct
            // on case-insensitive filesystems without changing either source key.
            let encodedKey = key.utf8.map { String(format:"%02x",$0) }.joined()
            let file = directory.appendingPathComponent("key-"+encodedKey+".json")
            guard !FileManager.default.fileExists(atPath:file.path) else { throw ContractError.invalid("Preserve original v4 evidence: "+key) }
            try encoder.encode(Record(evidenceKey:key,token:token,input:input,projection:projection,request:request,evaluation:evaluation,
                owner:owner.metrics.ownerIdentity,physicalThread:physical)).write(to:file,options:.withoutOverwriting)
        }
        return (document,evaluation)
    }

    private func owners(_ body: (OpenTypeFontProvider,RegistrySnapshot) throws -> Void) throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW26DecorationsData(),identity:.stixW26Decorations(),
            profile:.openTypeW25V4,maximumRequests:96,physicalRoleData:OpenTypeMathResources.w26AccentRolesData(),
            decorationRoleData:OpenTypeMathResources.w26DecorationRolesData()) { owner in try body(owner,registry) }
    }

    func testAll15ShortSourcesKeepOriginalOwnersAndActualPreparedHorizontalPlans() throws {
        try owners { owner,registry in
            for mode in [MathMode.inline,.display] {
                for kind in OpenTypeW26DecorationContract.decorationScalars.keys.sorted(by:{ $0.rawValue < $1.rawValue }) {
                    let (document,evaluation) = try run(kind.command+"{x}",key:"C26.v4.short.\(mode.rawValue).\(kind.rawValue)",mode:mode,owner:owner,registry:registry)
                    guard case .laidOut(let layout) = evaluation.outcome else { return XCTFail("Required short original variant unavailable: \(evaluation.outcome)") }
                    let node = try XCTUnwrap(document.draft.nodes.first { $0.decorationIntent?.kind == kind })
                    let selections = evaluation.constructionSelections.filter { $0.kind == .horizontalDecoration && $0.nodeID == node.id }
                    XCTAssertEqual(selections.count,1)
                    let selection = try XCTUnwrap(selections.first)
                    XCTAssertEqual(selection.sourceOrigin,node.origin)
                    XCTAssertEqual(selection.logicalScalar,OpenTypeW26DecorationContract.decorationScalars[kind])
                    XCTAssertEqual(selection.plan.constructionKey.direction,.horizontal)
                    XCTAssertEqual(selection.plan.kind,.variant)
                    for placement in selection.placements {
                        XCTAssertTrue(owner.metrics.preparedPhysicalGlyphs.contains(placement.measurement.glyph))
                    }
                    XCTAssertGreaterThan(layout.displayList.metrics.advance.value,0)
                }
            }
        }
    }

    func testLargeOriginalsRetainGroupCeilingsBadJointsAndSameOwnerRecovery() throws {
        let held: Set<DecorationKind> = [.overgroup,.undergroup,.overrightarrow,.underrightarrow,.overleftrightarrow,.underleftrightarrow]
        try owners { owner,registry in
            for mode in [MathMode.inline,.display] {
                let controlKey = SourceKey(documentID:"C26.v4.large.control."+mode.rawValue,revision:1)
                let (_,baseline) = try run("x_i^2",key:"C26.v4.large.baseline."+mode.rawValue,mode:mode,sourceKey:controlKey,owner:owner,registry:registry)
                for kind in OpenTypeW26DecorationContract.decorationScalars.keys.sorted(by:{ $0.rawValue < $1.rawValue }) {
                    let key = "C26.v4.large.\(mode.rawValue).\(kind.rawValue)"
                    let (_,evaluation) = try run(kind.command+"{abcdefghijklmnop}",key:key,mode:mode,owner:owner,registry:registry)
                    if held.contains(kind) {
                        guard case .unsupported(let diagnostics) = evaluation.outcome else { return XCTFail("Expected original finite/joint hold") }
                        XCTAssertFalse(diagnostics.isEmpty)
                        if kind == .overgroup || kind == .undergroup {
                            XCTAssertTrue(diagnostics.contains { $0.message.contains("finite original horizontal construction") })
                        } else { XCTAssertTrue(diagnostics.contains { $0.message.contains("active joint below minimum overlap") }) }
                    } else {
                        guard case .laidOut = evaluation.outcome else { return XCTFail("Required valid original assembly unavailable") }
                        XCTAssertEqual(evaluation.constructionSelections.first { $0.kind == .horizontalDecoration }?.plan.kind,.assembly)
                    }
                    let (_,recovery) = try run("x_i^2",key:key+".recovery",mode:mode,sourceKey:controlKey,owner:owner,registry:registry)
                    guard case .laidOut = recovery.outcome else { return XCTFail("Same physical owner recovery failed") }
                    XCTAssertEqual(recovery.outcome,baseline.outcome)
                }
            }
        }
    }

    func testLabelsRefuseExplicitlyAndNewFamiliesDoNotAcquireDotlessEligibility() throws {
        try owners { owner,registry in
            for mode in [MathMode.inline,.display] {
                for (index,source) in [#"\overbrace{x}^{n}"#,#"\underbrace{x}_{n}"#,#"\overbracket{x}^{n}"#,#"\underbracket{x}_{n}"#].enumerated() {
                    let (document,evaluation) = try run(source,key:"C26.v4.labels.\(mode.rawValue).\(index)",mode:mode,owner:owner,registry:registry)
                    XCTAssertTrue(document.draft.nodes.contains { if case .scripts(_,_,_,.limits) = $0.kind { return true }; return false })
                    guard case .unsupported(let diagnostics) = evaluation.outcome else { return XCTFail("Unimplemented brace label became side script") }
                    XCTAssertTrue(diagnostics.contains { $0.message.contains("brace/bracket label limits") })
                }
                for (index,source) in [#"\overleftarrow{i}"#,#"\overleftarrow{\hat{i}}"#,#"{\scriptstyle\overleftarrow{}}"#].enumerated() {
                    let (_,evaluation) = try run(source,key:"C26.v4.scope.\(mode.rawValue).\(index)",mode:mode,owner:owner,registry:registry)
                    guard case .laidOut = evaluation.outcome else { return XCTFail("Required decoration scope control unavailable") }
                    XCTAssertEqual(evaluation.physicalAccentSelections.filter { $0.role == .aboveAccentDotlessBase }.count,index == 1 ? 1:0)
                }
                let (_,recovery) = try run("x_i^2",key:"C26.v4.labels.recovery.\(mode.rawValue)",mode:mode,owner:owner,registry:registry)
                guard case .laidOut = recovery.outcome else { return XCTFail("Same-owner label refusal recovery failed") }
            }
        }
    }
}
