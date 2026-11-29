import XCTest
import Foundation
import CoreGraphics
import CryptoKit
import RhoeMathHeadless
import RhoeMathModel

final class HeadlessStructuralCorpusTests: XCTestCase {
    struct File: Decodable { let rows: [Input] }
    struct Input: Decodable {
        struct Prior: Codable { let projectionStatus, layoutStatus, drawStatus: String }
        let caseID, source: String
        let displayMode: Bool
        let v5: Prior
    }
    struct Start: Encodable { let event, caseID: String }
    struct Row: Encodable {
        let caseID, source: String
        let displayMode: Bool
        let prior: Input.Prior
        let status, stage: String
        let diagnostics: [String]
        let pdfSHA256, pdfPath: String?
        let pdfBytes, pdfPages: Int?
        let layoutProfile: String?
    }
    func testPreviouslyBlockedCorpusViaPublicStructuralPath() throws {
        guard let output = ProcessInfo.processInfo.environment["RHOE_HEADLESS_CORPUS_DIR"] else {
            throw XCTSkip("Explicit evidence directory required")
        }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Specs/RC1/ZeroAudit/PROFILE_RECONCILIATION.json"))
        let inputs = try JSONDecoder().decode(File.self, from: data).rows
        XCTAssertEqual(inputs.count, 96)
        let dir = URL(fileURLWithPath: output), path = dir.appendingPathComponent("journal.jsonl")
        XCTAssertTrue(FileManager.default.createFile(atPath: path.path, contents: nil))
        let file = try FileHandle(forWritingTo: path); defer { try? file.close() }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        func write<T: Encodable>(_ value: T) throws {
            try file.write(contentsOf: encoder.encode(value)); try file.write(contentsOf: Data([10])); try file.synchronize()
        }
        let engine = HeadlessEngine()
        var unexpected: [String] = []
        for item in inputs {
            try write(Start(event: "CASE_START", caseID: item.caseID))
            let prior = item.v5
            do {
                let result = try engine.render(.init(source: item.source, documentID: "structural-" + item.caseID,
                    mode: item.displayMode ? .display : .inline, output: .pdf(.openType), openTypeMathSelection: .structural))
                let provider = try XCTUnwrap(CGDataProvider(data: result.data as CFData))
                let pages = try XCTUnwrap(CGPDFDocument(provider)).numberOfPages
                let name = item.caseID + ".pdf"
                try result.data.write(to: dir.appendingPathComponent(name), options: .withoutOverwriting)
                let hash = SHA256.hash(data: result.data).map { String(format: "%02x", $0) }.joined()
                if prior.drawStatus != "returned" || pages < 1 || result.layoutProfile != .openTypeW25V5 { unexpected.append(item.caseID) }
                try write(Row(caseID: item.caseID, source: item.source, displayMode: item.displayMode, prior: prior,
                    status: "returned", stage: "drawing", diagnostics: [], pdfSHA256: hash, pdfPath: name,
                    pdfBytes: result.data.count, pdfPages: pages, layoutProfile: result.layoutProfile?.rawValue))
            } catch let error as HeadlessFailure {
                let expectedStage: HeadlessStage = prior.projectionStatus == "failed" ? .projection : .layout
                if prior.drawStatus == "returned" || error.stage != expectedStage { unexpected.append(item.caseID) }
                try write(Row(caseID: item.caseID, source: item.source, displayMode: item.displayMode, prior: prior,
                    status: "failed", stage: error.stage.rawValue, diagnostics: [error.message] + error.diagnostics.map(\.message),
                    pdfSHA256: nil, pdfPath: nil, pdfBytes: nil, pdfPages: nil, layoutProfile: nil))
            } catch {
                unexpected.append(item.caseID)
                try write(Row(caseID: item.caseID, source: item.source, displayMode: item.displayMode, prior: prior,
                    status: "unexpectedError", stage: "unknown", diagnostics: [String(describing: error)],
                    pdfSHA256: nil, pdfPath: nil, pdfBytes: nil, pdfPages: nil, layoutProfile: nil))
            }
        }
        XCTAssertEqual(unexpected, [], "Changed or unexpected outcomes: \(unexpected)")
    }
}
