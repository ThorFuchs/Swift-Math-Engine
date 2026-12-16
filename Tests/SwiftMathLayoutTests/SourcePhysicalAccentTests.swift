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

/// Real B selected projection is a required E dependency. No manual notation/projection, source
/// reparsing, raw feature activation under v2 or guessed source node IDs.
final class SourcePhysicalAccentTests: XCTestCase {
    private func run(_ source: String, key: String, mode: MathMode, owner: OpenTypeFontProvider,
                     registry: RegistrySnapshot) throws -> (ValidatedNotationDocument, OpenTypeLayoutEvaluation) {
        let profile = owner.profile
        guard profile == .openTypeSharedText else {
            throw ContractError.invalid("Accent test requires the structural dotless owner")
        }
        let providerProducer = OpenTypeDotlessContract.providerProducer
        let layoutProducer = try OpenTypeLayout.revision(for: profile)
        let input = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:key,revision:1),
            text:source,profile:SourceContract.sourceProfile)),registry:registry.identity,mode:mode)
        guard case .compiled(let document) = try TeXCompiler(registry:registry).compile(input) else {
            throw ContractError.invalid("Required real accent source did not compile")
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let original = try encoder.encode(document)
        let projection = try OpenTypeSemanticProjector().project(document,profile:profile)
        XCTAssertEqual(projection.document,document)
        XCTAssertEqual(projection.producer,try OpenTypeMathContract.projectionProducer(for:profile))
        let request = try LayoutRequest(notation:document,profile:profile,nominalSize:.init(20),resources:owner.closure)
        let engine = try OpenTypeLayout(metrics:owner.metrics,projection:projection,requestGate:owner.requestGate)
        var physical: UInt64 = 0; XCTAssertEqual(pthread_threadid_np(nil,&physical),0)
        XCTAssertEqual(physical,owner.creatingPhysicalThread)
        let evaluation = try owner.perform(token:.init(id:key,generation:1),request:request) { active in
            guard case .prepared(let receipt) = try active.prepare(.init(profile:request.profile,resources:request.resources)) else {
                throw ContractError.invalid("Actual "+profile.rawValue+" preparation refused")
            }
            XCTAssertEqual(receipt.providerRevision,providerProducer)
            return try engine.layoutWithSelections(request)
        }
        XCTAssertEqual(try encoder.encode(document),original)
        guard case .laidOut(let layout) = evaluation.outcome else {
            throw ContractError.invalid("Required actual "+profile.rawValue+" layout unavailable: \(evaluation.outcome)")
        }
        XCTAssertEqual(layout.request,request)
        XCTAssertEqual(layout.displayList.producer,.layoutEngine(revision:layoutProducer))
        let nodes = Dictionary(uniqueKeysWithValues:document.draft.nodes.map { ($0.id,$0) })
        XCTAssertEqual(Set(layout.displayList.knownNodes),Set(nodes.keys))
        for atom in projection.atoms {
            for scalar in atom.scalars where [UInt32(0x1D6A4),UInt32(0x1D6A5)].contains(scalar) {
                let direct = try owner.metrics.glyph(for:scalar)
                XCTAssertTrue(layout.displayList.operations.contains {
                    if case .glyphs(let run) = $0, run.node == atom.nodeID {
                        return run.glyphs.contains { $0.glyph == direct.glyph }
                    }
                    return false
                })
            }
        }
    
        for record in evaluation.physicalAccentSelections {
            let node = try XCTUnwrap(nodes[record.nodeID]), accent = try XCTUnwrap(nodes[record.accentOwner])
            let intent = try XCTUnwrap(accent.decorationIntent)
            XCTAssertEqual(record.sourceOrigin,node.origin)
            XCTAssertEqual(intent.kind.placement,.above)
            XCTAssertEqual(record.resource,owner.metrics.identity)
            XCTAssertTrue(owner.metrics.preparedPhysicalGlyphs.contains(record.substitute.glyph))
            let actual = try owner.metrics.physicalSubstitution(for:record.original.glyph,role:record.role)
            XCTAssertEqual(actual?.glyph,record.substitute.glyph)
            XCTAssertTrue(layout.displayList.operations.contains {
                if case .glyphs(let run) = $0, run.node == record.nodeID {
                    return run.glyphs.contains { $0.glyph == record.substitute.glyph && $0.position == record.origin }
                }
                return false
            })
            if record.role == .aboveAccentDotlessBase {
                XCTAssertEqual(intent.nucleus,.character)
                XCTAssertNil(record.originalConstruction)
            } else {
                XCTAssertGreaterThan(try XCTUnwrap(record.baseInkTop).value,656)
            }
        }
        if let path = ProcessInfo.processInfo.environment["SWIFT_MATH_TEST_OUTPUT"].map({ $0 + "/physical-accents" }) {
            struct Record: Encodable {
                let input: CompileRequest
                let projection: OpenTypeSemanticProjection
                let request: LayoutRequest
                let evaluation: OpenTypeLayoutEvaluation
                let owner: UUID
                let physicalThread: UInt64
            }
            let directory = URL(fileURLWithPath:path,isDirectory:true)
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            let file = directory.appendingPathComponent(key+".json")
            guard !FileManager.default.fileExists(atPath:file.path) else { throw ContractError.invalid("Preserve original accent evidence") }
            try encoder.encode(Record(input:input,projection:projection,request:request,evaluation:evaluation,
                owner:owner.metrics.ownerIdentity,physicalThread:physical)).write(to:file,options:.atomic)
        }
        return (document,evaluation)
    }

    func testDotlessEligibilityIsLocalToActualCharacterOwnerAndRetainsStyledScripts() throws {
        let registry = try RegistrySnapshot.everydaySource()
        let controls: [(String,Int?)] = [("i",0),(#"\utilde{i}"#,0),(#"\hat{\imath}"#,0),(#"\hat{ij}"#,0),
            (#"\hat{i}"#,1),(#"\hat{\mathbf{j}}"#,1),(#"\hat{i}_k^2"#,1),(#"\hat{\hat{i}}"#,1),(#"\hat{{i}}"#,nil)]
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.mathData(.stixTwo),identity:OpenTypeDotlessContract.resources,
            profile:.openTypeSharedText,maximumRequests:40,physicalRoleData:OpenTypeMathResources.accentRolesData(.stixTwo),
            decorationRoleData:OpenTypeMathResources.decorationRolesData(.stixTwo)) { owner in
            for (scalar,expected) in [(UInt32(0x1D6A4),UInt16(3929)),(UInt32(0x1D6A5),UInt16(3930))] {
                let glyph = try owner.metrics.glyph(for:scalar).glyph
                XCTAssertEqual(glyph.rawValue,expected)
                XCTAssertTrue(owner.metrics.preparedPhysicalGlyphs.contains(glyph))
                XCTAssertNil(try owner.metrics.physicalSubstitution(for:glyph,role:.aboveAccentDotlessBase))
            }
            var ordinal = 0
            for mode in [MathMode.inline,.display] {
                for prefix in ["",#"\scriptstyle "#] {
                    for (source,count) in controls {
                        let (document,result) = try run("{"+prefix+source+"}",key:"C26.v5.eligible.\(ordinal)",mode:mode,owner:owner,registry:registry)
                        ordinal += 1
                        let bases = result.physicalAccentSelections.filter { $0.role == .aboveAccentDotlessBase }
                        let declaredCharacterOwners = document.draft.nodes.filter {
                            $0.decorationIntent?.nucleus == .character && $0.decorationIntent?.kind.placement == .above
                        }.count
                        XCTAssertEqual(bases.count,count ?? declaredCharacterOwners)
                        for base in bases {
                            XCTAssertEqual(base.pointSize.value,prefix.isEmpty ? 20:14)
                            XCTAssertEqual(base.nucleusPointSize,base.pointSize)
                        }
                    }
                }
            }
            _ = try run("x_i^2",key:"C26.v5.same-owner-recovery",mode:.inline,owner:owner,registry:registry)
        }
    }

    func testFlatteningPreservesOriginalWidthPlanAndLeavesLargeUncoveredVariantAndEmptyInkControl() throws {
        let registry = try RegistrySnapshot.everydaySource()
        let sources = [#"\widehat{\hat{i}}"#,#"\widehat{\hat{AB}}"#,#"\widehat{\frac{}{}}"#,#"\widehat{}"#]
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.mathData(.stixTwo),identity:OpenTypeDotlessContract.resources,
            profile:.openTypeSharedText,maximumRequests:8,physicalRoleData:OpenTypeMathResources.accentRolesData(.stixTwo),
            decorationRoleData:OpenTypeMathResources.decorationRolesData(.stixTwo)) { owner in
            for mode in [MathMode.inline,.display] {
                for (ordinal,source) in sources.enumerated() {
                    let (document,result) = try run(source,key:"C26.v5.flatten.\(mode.rawValue).\(ordinal)",mode:mode,owner:owner,registry:registry)
                    let outer = try XCTUnwrap(document.draft.nodes.first { $0.decorationIntent?.kind == .widehat })
                    let changes = result.physicalAccentSelections.filter { $0.accentOwner == outer.id && $0.role == .flattenedAboveAccentChosenMark }
                    if ordinal == 0 {
                        XCTAssertEqual(changes.count,1)
                        let change = try XCTUnwrap(changes.first), plan = try XCTUnwrap(change.originalConstruction)
                        XCTAssertEqual(plan.kind,.variant)
                        XCTAssertEqual(plan.glyphs.first?.glyph,change.original.glyph)
                        XCTAssertNotEqual(change.substitute.glyph,change.original.glyph)
                        XCTAssertEqual(plan.constructionKey.baseGlyph,try owner.metrics.glyph(for:0x302).glyph)
                        XCTAssertNil(try owner.metrics.data.construction(of:change.substitute.glyph,direction:.horizontal))
                    } else { XCTAssertTrue(changes.isEmpty) }
                }
            }
        }
    }
}
