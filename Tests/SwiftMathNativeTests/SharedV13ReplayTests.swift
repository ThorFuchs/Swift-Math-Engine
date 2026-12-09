#if os(macOS)
import CoreGraphics
import CryptoKit
import Foundation
import XCTest
import SwiftMathCatalog
import SwiftMathNative
import SwiftMathModel
import SwiftMathTeX

/// An observational replay, not an assertion that historical failures persist.
/// Each supervised batch writes CASE_START durably before the actual calls.
final class SharedV13ReplayTests: XCTestCase {
    private struct Input: Decodable {
        struct Item: Decodable { let id, family, source, mode, reference: String }
        let schema: String; let cases: [Item]
    }
    private struct Start: Encodable { let event, id: String; let index: Int }
    private struct Stage: Encodable {
        let status: String; let failedStage: String?; let message: String?
        let diagnostics: [Diagnostic]; let bytes: Int?; let sha256: String?
        let validPDF: Bool?; let producer: String?; let layoutProfile: String?
        let resourcesSHA256: String?
    }
    private struct Row: Encodable {
        let event, id, source, mode, reference, sourceStatus: String
        let sourceDiagnostics: [Diagnostic]; let sourceError: String?
        let inspectionSHA256: String?; let katexPDF, openTypePDF, mathML: Stage
    }

    func testSharedV13ReplayBatch() throws {
        let env = ProcessInfo.processInfo.environment
        guard let output = env["RHOE_SHARED_REPLAY_DIR"],
              let rawIndices = env["RHOE_SHARED_REPLAY_INDICES"] else {
            throw XCTSkip("Explicit supervised replay batch required")
        }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let input = try JSONDecoder().decode(Input.self, from: Data(contentsOf: root.appendingPathComponent("Specs/RC1/S2/SHARED_REPLAY_INPUTS.json")))
        XCTAssertEqual(input.schema, "RC1.SharedReplay.Inputs.v1")
        XCTAssertEqual(input.cases.count, 309)
        let pieces = rawIndices.split(separator: ",")
        let indices = pieces.compactMap { Int($0) }
        guard !indices.isEmpty, pieces.count == indices.count, Set(indices).count == indices.count,
              indices.allSatisfy({ $0 >= 0 && $0 < input.cases.count }) else {
            throw ContractError.invalid("Invalid replay indices")
        }
        let directory = URL(fileURLWithPath: output, isDirectory: true)
        let journal = directory.appendingPathComponent("journal.jsonl")
        guard !FileManager.default.fileExists(atPath: journal.path),
              FileManager.default.createFile(atPath: journal.path, contents: nil) else {
            throw ContractError.invalid("Replay journal already exists")
        }
        let handle = try FileHandle(forWritingTo: journal); defer { try? handle.close() }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        func write<T: Encodable>(_ value: T) throws {
            try handle.write(contentsOf: encoder.encode(value)); try handle.write(contentsOf: Data([10])); try handle.synchronize()
        }
        let registry = try RegistrySnapshot.w24EverydaySource()
        let compiler = TeXCompiler(registry: registry), engine = HeadlessEngine()
        let notRun = Stage(status: "notRun", failedStage: nil, message: nil, diagnostics: [], bytes: nil,
                           sha256: nil, validPDF: nil, producer: nil, layoutProfile: nil, resourcesSHA256: nil)
        func render(_ item: Input.Item, index: Int, output: HeadlessOutput, suffix: String) -> Stage {
            do {
                let result = try engine.executeShared(.init(source: item.source, documentID: "replay-\(index)",
                    revision: UInt64(index + 1), input: .sharedV13, mode: item.mode == "display" ? .display : .inline, output: output))
                let value = result.result, data = value.data
                let pdf: Bool? = value.mediaType == "application/pdf"
                    ? CGDataProvider(data: data as CFData).flatMap(CGPDFDocument.init).map { $0.numberOfPages > 0 } ?? false : nil
                let resources = try InspectionEncoding.encode(value.fontResources)
                try data.write(to: directory.appendingPathComponent("\(index)-\(suffix)"), options: .withoutOverwriting)
                return Stage(status: "returned", failedStage: nil, message: nil, diagnostics: [], bytes: data.count,
                    sha256: Self.sha(data), validPDF: pdf, producer: value.compilerProducer,
                    layoutProfile: value.layoutProfile?.rawValue, resourcesSHA256: Self.sha(resources))
            } catch let failure as HeadlessFailure {
                return Stage(status: "failed", failedStage: failure.stage.rawValue, message: failure.message,
                    diagnostics: failure.diagnostics, bytes: nil, sha256: nil, validPDF: nil,
                    producer: nil, layoutProfile: nil, resourcesSHA256: nil)
            } catch {
                return Stage(status: "threw", failedStage: nil, message: String(describing: error), diagnostics: [],
                    bytes: nil, sha256: nil, validPDF: nil, producer: nil, layoutProfile: nil, resourcesSHA256: nil)
            }
        }
        for index in indices {
            let item = input.cases[index]
            try write(Start(event: "CASE_START", id: item.id, index: index))
            let doc = SourceDocument(key: .init(documentID: "replay-\(index)", revision: UInt64(index + 1)),
                                     text: item.source, profile: W24Contract.sourceProfile)
            let request = try MacroCompileRequest(compile: .init(sources: .init(primary: doc), registry: registry.identity,
                mode: item.mode == "display" ? .display : .inline), selection: .sharedV13)
            var status = "notRun", diagnostics: [Diagnostic] = [], sourceError: String?, inspectionSHA: String?
            do {
                switch try compiler.compileMacro(request) {
                case .compiled(let result):
                    status = "compiled"
                    let inspection = try InspectionEncoding.encode(result.inspection)
                    try inspection.write(to: directory.appendingPathComponent("\(index)-inspection.json"), options: .withoutOverwriting)
                    inspectionSHA = Self.sha(inspection)
                case .rejected(let errors): status = "rejected"; diagnostics = errors
                }
            } catch { status = "threw"; sourceError = String(describing: error) }
            let math = status == "compiled" ? render(item, index: index, output: .presentationMathML, suffix: "mathml.xml") : notRun
            let katex = status == "compiled" ? render(item, index: index, output: .pdf(.kaTeXFonts), suffix: "katex.pdf") : notRun
            let openType = status == "compiled" ? render(item, index: index, output: .pdf(.openType), suffix: "opentype.pdf") : notRun
            try write(Row(event: "CASE_END", id: item.id, source: item.source, mode: item.mode, reference: item.reference,
                          sourceStatus: status, sourceDiagnostics: diagnostics, sourceError: sourceError,
                          inspectionSHA256: inspectionSHA, katexPDF: katex, openTypePDF: openType, mathML: math))
        }
    }
    private static func sha(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
}
#endif
