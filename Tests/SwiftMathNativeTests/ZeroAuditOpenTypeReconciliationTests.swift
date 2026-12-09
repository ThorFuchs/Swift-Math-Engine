import Foundation
import XCTest
import CoreGraphics
import CryptoKit
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources
import SwiftMathLayout
import SwiftMathQuartz

final class ZeroAuditOpenTypeReconciliationTests: XCTestCase {
    struct Previous: Decodable {
        struct Outcome: Codable { let status: String; let stage: String?; let message: String? }
        let caseID, source, rhoeSource: String; let displayMode: Bool; let openTypeNative: Outcome
    }
    struct Start: Encodable { let event: String; let caseID: String }
    struct Row: Encodable {
        let caseID, source: String; let displayMode: Bool; let oldW24: Previous.Outcome
        let newProfile, sourceStatus, projectionStatus, preparationStatus, layoutStatus, drawStatus: String
        let diagnostics: [String]; let pdfPath, pdfSHA256: String?; let pdfBytes: Int?; let pdfPages: Int?
    }
    struct Context: Encodable { let source: String; let registry: RegistryIdentity; let labW24: AdmittedNativeBinding; let newProfile: LayoutProfile; let resource: OpenTypeMathResourceIdentity; let fontClosure: FontClosure }
    func testW24FailuresAgainstV5() throws {
        guard let path = ProcessInfo.processInfo.environment["RHOE_PROFILE_AUDIT_DIR"] else { throw XCTSkip("Explicit output directory required") }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("Specs/RC1/ZeroAudit/LAB_STAGE_MATRIX.jsonl"), encoding: .utf8)
        let previous = try text.split(separator:"\n").map { try JSONDecoder().decode(Previous.self, from: Data($0.utf8)) }
            .filter { $0.rhoeSource == "compiled" && $0.openTypeNative.status == "failed" }
        XCTAssertEqual(previous.count,96); XCTAssertEqual(Set(previous.map(\.caseID)).count,96)
        let dir = URL(fileURLWithPath:path), journal = dir.appendingPathComponent("journal.jsonl")
        XCTAssertTrue(FileManager.default.createFile(atPath:journal.path,contents:nil)); let handle = try FileHandle(forWritingTo:journal); defer { try? handle.close() }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        func write<T: Encodable>(_ value:T) throws { try handle.write(contentsOf:encoder.encode(value)); try handle.write(contentsOf:Data([10])); try handle.synchronize() }
        let registry = try RegistrySnapshot.w24EverydaySource(), compiler = TeXCompiler(registry:registry), lab = try AdmittedNativeBinding(.e24OpenTypeEveryday)
        XCTAssertEqual(lab.profile,.openTypeW24); XCTAssertEqual(lab.registry,registry.identity)
        let newProfile = LayoutProfile.openTypeW25V5, resource = try OpenTypeW26DotlessContract.resources
        try OpenTypeFontProvider.withOwner(data:OpenTypeMathResources.stixW26DotlessData(),identity:resource,profile:newProfile,maximumRequests:128,
            physicalRoleData:OpenTypeMathResources.w26AccentRolesData(),decorationRoleData:OpenTypeMathResources.w26DecorationRolesData()) { owner in
            try encoder.encode(Context(source:"02621c98d7c6195c5f8bf865825d0ff811c88da8",registry:registry.identity,labW24:lab,newProfile:newProfile,resource:resource,fontClosure:owner.closure)).write(to:dir.appendingPathComponent("context.json"),options:.withoutOverwriting)
            for (i,item) in previous.enumerated() {
                try write(Start(event:"CASE_START",caseID:item.caseID))
                var sourceStatus="notRun", projectionStatus="notRun", preparationStatus="notRun", layoutStatus="notRun", drawStatus="notRun", diagnostics:[String]=[]
                var pdfPath:String?=nil, pdfSHA256:String?=nil, pdfBytes:Int?=nil, pdfPages:Int?=nil
                do {
                    let key = SourceKey(documentID:"zero-profile-"+item.caseID,revision:UInt64(i+1))
                    let input = try CompileRequest(sources:.init(primary:.init(key:key,text:item.source,profile:W24Contract.sourceProfile)),registry:registry.identity,mode:item.displayMode ? .display:.inline)
                    let compiled = try compiler.compile(input)
                    switch compiled {
                    case .compiled(let doc):
                        sourceStatus="compiled"
                        do {
                            let projection = try OpenTypeSemanticProjector().project(doc,profile:newProfile); projectionStatus="projected"
                            let request = try LayoutRequest(notation:doc,profile:newProfile,nominalSize:.init(20),resources:owner.closure)
                            let layout = try OpenTypeLayout(metrics:owner.metrics,projection:projection,requestGate:owner.requestGate)
                            try owner.perform(token:.init(id:key.documentID,generation:key.revision),request:request) { active in
                                let prepared = try active.prepare(.init(profile:newProfile,resources:active.closure))
                                guard case .prepared = prepared else { preparationStatus="notPrepared"; diagnostics.append(String(describing:prepared)); return }
                                preparationStatus="prepared"
                                let evaluation = try layout.layoutWithSelections(request)
                                switch evaluation.outcome {
                                case .laidOut(let result):
                                    layoutStatus="laidOut"
                                    do {
                                        let artifact = try QuartzRenderer.pdf(result.displayList,fonts:active,padding:2)
                                        let name = item.caseID+".pdf"; try artifact.data.write(to:dir.appendingPathComponent(name),options:.withoutOverwriting)
                                        pdfPath=name; pdfBytes=artifact.data.count; pdfSHA256=SHA256.hash(data:artifact.data).map{String(format:"%02x",$0)}.joined()
                                        if let provider = CGDataProvider(data:artifact.data as CFData), let pdf=CGPDFDocument(provider) { pdfPages=pdf.numberOfPages }
                                        drawStatus="returned"
                                    } catch { drawStatus="failed"; diagnostics.append(String(describing:error)) }
                                case .unsupported(let d): layoutStatus="unsupported";diagnostics += d.map(\.message)
                                case .failed(let d): layoutStatus="failed";diagnostics += d.map(\.message)
                                case .rejected(let d): layoutStatus="rejected";diagnostics += d.map(\.message)
                                case .unavailable(let d): layoutStatus="unavailable";diagnostics += d.map(\.message)
                                case .notImplemented: layoutStatus="notImplemented"
                                }
                            }
                        } catch { if projectionStatus == "notRun" { projectionStatus="failed" } else if preparationStatus == "notRun" { preparationStatus="failed" } else if layoutStatus == "notRun" { layoutStatus="threw" }; diagnostics.append(String(describing:error)) }
                    case .rejected(let d): sourceStatus="rejected";diagnostics += d.map(\.message)
                    case .notRun: sourceStatus="notRun"
                    }
                } catch { diagnostics.append(String(describing:error)); if sourceStatus == "notRun" { sourceStatus="threw" } }
                try write(Row(caseID:item.caseID,source:item.source,displayMode:item.displayMode,oldW24:item.openTypeNative,newProfile:newProfile.rawValue,sourceStatus:sourceStatus,projectionStatus:projectionStatus,preparationStatus:preparationStatus,layoutStatus:layoutStatus,drawStatus:drawStatus,diagnostics:diagnostics,pdfPath:pdfPath,pdfSHA256:pdfSHA256,pdfBytes:pdfBytes,pdfPages:pdfPages))
            }
        }
    }
}
