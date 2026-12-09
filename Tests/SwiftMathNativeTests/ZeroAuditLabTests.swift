import XCTest
import Foundation
import CoreGraphics
import CryptoKit
import SwiftMathNative
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

final class ZeroAuditLabTests: XCTestCase {
    struct FixtureFile: Decodable { let fixtures: [Fixture] }
    struct Fixture: Decodable { let id: String; let source: String; let displayMode: Bool; let expected: String }
    struct Stage: Encodable {
        let status: String; let stage: String?; let message: String?; let bytes: Int?
        let sha256: String?; let validPDF: Bool?; let producer: String?; let profile: String?
    }
    struct Record: Encodable {
        let id: String; let source: String; let displayMode: Bool; let expected: String
        let sourceStatus: String; let notation: NotationDraft?; let diagnostics: [Diagnostic]
        let katexPDF: Stage; let openTypePDF: Stage; let mathML: Stage
    }
    func testAuditLabInputs() throws {
        guard let out = ProcessInfo.processInfo.environment["RHOE_ZERO_AUDIT_DIR"] else { throw XCTSkip("Explicit audit output directory is required") }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let bytes = try Data(contentsOf: root.appendingPathComponent("Sources/SwiftMathFixtureKit/Resources/fixtures-w24-canonical.json"))
        let fixtures = try JSONDecoder().decode(FixtureFile.self, from: bytes).fixtures
        XCTAssertEqual(fixtures.count, 235); XCTAssertEqual(Set(fixtures.map(\.id)).count, 235)
        let directory = URL(fileURLWithPath: out), journal = directory.appendingPathComponent("journal.jsonl")
        XCTAssertTrue(FileManager.default.createFile(atPath: journal.path, contents: nil))
        let handle = try FileHandle(forWritingTo: journal); defer { try? handle.close() }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        func write<T: Encodable>(_ value: T) throws { try handle.write(contentsOf: encoder.encode(value)); try handle.write(contentsOf: Data([10])); try handle.synchronize() }
        struct Start: Encodable { let event: String; let id: String }
        let registry = try RegistrySnapshot.w24EverydaySource(), compiler = TeXCompiler(registry: registry), engine = HeadlessEngine()
        func render(_ fixture: Fixture, output: HeadlessOutput) -> Stage {
            do {
                let request = HeadlessRequest(source: fixture.source, documentID: "zero-" + fixture.id, mode: fixture.displayMode ? .display : .inline, output: output)
                let result = try engine.render(request)
                let hash = SHA256.hash(data: result.data).map { String(format: "%02x", $0) }.joined()
                var validPDF: Bool? = nil
                if result.mediaType == "application/pdf" {
                    if let provider = CGDataProvider(data: result.data as CFData), let pdf = CGPDFDocument(provider) { validPDF = pdf.numberOfPages > 0 }
                    else { validPDF = false }
                }
                return Stage(status: "returned", stage: nil, message: nil, bytes: result.data.count, sha256: hash, validPDF: validPDF,
                             producer: result.compilerProducer, profile: String(describing: result.sourceProfile))
            } catch let e as HeadlessFailure {
                return Stage(status: "failed", stage: String(describing: e.stage), message: e.message + ": " + e.diagnostics.map(\.message).joined(separator: "; "), bytes: nil, sha256: nil, validPDF: nil, producer: nil, profile: nil)
            } catch { return Stage(status: "threw", stage: nil, message: String(describing: error), bytes: nil, sha256: nil, validPDF: nil, producer: nil, profile: nil) }
        }
        for (index, fixture) in fixtures.enumerated() {
            try write(Start(event: "CASE_START", id: fixture.id))
            let doc = SourceDocument(key: .init(documentID: "zero-" + fixture.id, revision: UInt64(index + 1)), text: fixture.source, profile: W24Contract.sourceProfile)
            let request = try CompileRequest(sources: .init(primary: doc), registry: registry.identity, mode: fixture.displayMode ? .display : .inline)
            let sourceStatus: String, notation: NotationDraft?, diagnostics: [Diagnostic]
            switch try compiler.compile(request) {
            case .compiled(let value): sourceStatus = "compiled"; notation = value.draft; diagnostics = []
            case .rejected(let errors): sourceStatus = "rejected"; notation = nil; diagnostics = errors
            case .notRun: sourceStatus = "notRun"; notation = nil; diagnostics = []
            }
            let row = Record(id: fixture.id, source: fixture.source, displayMode: fixture.displayMode, expected: fixture.expected,
                             sourceStatus: sourceStatus, notation: notation, diagnostics: diagnostics,
                             katexPDF: render(fixture, output: .pdf(.kaTeXFonts)),
                             openTypePDF: render(fixture, output: .pdf(.openType)),
                             mathML: render(fixture, output: .presentationMathML))
            try write(row)
        }
    }
}
