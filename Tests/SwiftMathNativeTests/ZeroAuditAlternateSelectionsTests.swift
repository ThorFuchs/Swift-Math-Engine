import Foundation
import XCTest
import CryptoKit
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNative

final class ZeroAuditAlternateSelectionsTests: XCTestCase {
    struct Previous: Decodable { let caseID, source, rhoeSource, katexReferenceParse: String; let displayMode: Bool }
    struct Start: Encodable { let event, caseID: String }
    struct Stage: Encodable { let sourceStatus: String; let sourceError: String?; let diagnostics: [Diagnostic]; let mathMLStatus: String; let mathMLError: String?; let mathMLSHA256: String? }
    struct Row: Encodable { let caseID, source: String; let originalDisplay: Bool; let selection, runMode: String; let result: Stage }
    func testOriginalFailuresAcrossExplicitSelections() throws {
        guard let dir=ProcessInfo.processInfo.environment["RHOE_ALTERNATE_AUDIT_DIR"] else { throw XCTSkip("Explicit output directory required") }
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let raw=try String(contentsOf:root.appendingPathComponent("Specs/RC1/ZeroAudit/LAB_STAGE_MATRIX.jsonl"),encoding:.utf8)
        let prior=try raw.split(separator:"\n").map{try JSONDecoder().decode(Previous.self,from:Data($0.utf8))}.filter{$0.rhoeSource == "rejected" && $0.katexReferenceParse == "accepted"}
        XCTAssertEqual(prior.count,30); let url=URL(fileURLWithPath:dir).appendingPathComponent("journal.jsonl")
        XCTAssertTrue(FileManager.default.createFile(atPath:url.path,contents:nil));let handle=try FileHandle(forWritingTo:url);defer{try? handle.close()}
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        func write<T:Encodable>(_ x:T) throws { try handle.write(contentsOf:encoder.encode(x));try handle.write(contentsOf:Data([10]));try handle.synchronize() }
        let registry=try RegistrySnapshot.w24EverydaySource(),compiler=TeXCompiler(registry:registry),engine=HeadlessEngine()
        for (i,item) in prior.enumerated() {
            try write(Start(event:"CASE_START",caseID:item.caseID))
            let modes:[MathMode] = item.displayMode ? [.display,.inline]:[.inline]
            for mode in modes {
                for selection in ["macroBuiltinsV1","mixedTextUnicodeComposition"] {
                    let sourceProfile:SourceProfile = selection == "macroBuiltinsV1" ? .katex0191:.katex0191TextV4
                    let source=SourceDocument(key:.init(documentID:"zero-alt-\(item.caseID)-\(selection)-\(mode.rawValue)",revision:UInt64(i+1)),text:item.source,profile:sourceProfile)
                    let compile=try CompileRequest(sources:.init(primary:source),registry:registry.identity,mode:mode)
                    let sourceStatus:String,diagnostics:[Diagnostic]; var sourceError:String?=nil
                    do {
                        if selection == "macroBuiltinsV1" {
                            switch try compiler.compileMacro(.init(compile:compile,selection:.builtinsV1)) {
                            case .compiled: sourceStatus="compiled";diagnostics=[]
                            case .rejected(let d): sourceStatus="rejected";diagnostics=d
                            }
                        } else {
                            switch try compiler.compileText(.init(compile:compile,selection:.inlineTextV4)) {
                            case .compiled: sourceStatus="compiled";diagnostics=[]
                            case .rejected(let d): sourceStatus="rejected";diagnostics=d
                            }
                        }
                    } catch { sourceStatus="threw";diagnostics=[];sourceError=String(describing:error) }
                    let request=HeadlessRequest(source:item.source,documentID:source.key.documentID,revision:source.key.revision,input:selection == "macroBuiltinsV1" ? .macroBuiltinsV1:.mixedTextUnicodeComposition,mode:mode == .display ? .display:.inline,output:.presentationMathML)
                    var mathStatus="notRun",mathError:String?=nil,mathSHA:String?=nil
                    do { let value=try engine.render(request);mathStatus="returned";mathSHA=SHA256.hash(data:value.data).map{String(format:"%02x",$0)}.joined() }
                    catch let failure as HeadlessFailure { mathStatus="failed."+String(describing:failure.stage);mathError=failure.message+": "+failure.diagnostics.map(\.message).joined(separator:"; ") }
                    catch { mathStatus="threw";mathError=String(describing:error) }
                    try write(Row(caseID:item.caseID,source:item.source,originalDisplay:item.displayMode,selection:selection,runMode:mode.rawValue,result:.init(sourceStatus:sourceStatus,sourceError:sourceError,diagnostics:diagnostics,mathMLStatus:mathStatus,mathMLError:mathError,mathMLSHA256:mathSHA)))
                }
            }
        }
    }
}
