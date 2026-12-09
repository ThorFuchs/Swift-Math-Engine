import XCTest
import Foundation
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

final class MacroDifferentialAuditTests: XCTestCase {
    private struct Inputs: Decodable {
        struct Item: Decodable { let id, family, source, requestedMode: String }
        let cases: [Item]
    }
    private struct Row: Encodable {
        let id, family, source, requestedMode, selection, status: String
        let diagnostics: [Diagnostic]
        let inspection: MacroCompilationInspection?
        let recovery: String
    }
    private struct Record: Encodable { let kind, scope: String; let rows: [Row] }
    func testFinitePinnedMacroDifferentialRecordsActualSourceOutcomes() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let input = try JSONDecoder().decode(Inputs.self, from: Data(contentsOf: root.appendingPathComponent("Specs/RC1/S2/MACRO_AUDIT_CASES.json")))
        XCTAssertEqual(input.cases.count, 74)
        XCTAssertEqual(Set(input.cases.map(\.id)).count, input.cases.count)
        let registry = try RegistrySnapshot.w24EverydaySource(), compiler = TeXCompiler(registry: registry)
        func request(_ source: String, id: String, revision: UInt64) throws -> MacroCompileRequest {
            let doc = SourceDocument(key: .init(documentID: "macro-audit-" + id, revision: revision), text: source, profile: W24Contract.sourceProfile)
            return try .init(compile: .init(sources: .init(primary: doc), registry: registry.identity, mode: .inline), selection: .builtinsV1)
        }
        var rows: [Row] = []
        for (index, item) in input.cases.enumerated() {
            let selection = try request(item.source, id: item.id, revision: UInt64(index + 1))
            let status: String, diagnostics: [Diagnostic], inspection: MacroCompilationInspection?, recovery: String
            switch try compiler.compileMacro(selection) {
            case .compiled(let result): status = "compiled"; diagnostics = []; inspection = result.inspection; recovery = "notNeeded"
            case .rejected(let errors):
                status = "rejected"; diagnostics = errors; inspection = nil
                XCTAssertTrue(errors.contains { $0.severity == .error }, item.id)
                if case .compiled = try compiler.compileMacro(request("x+1", id: "recovery-" + item.id, revision: UInt64(10_000 + index))) { recovery = "compiled" }
                else { recovery = "failed"; XCTFail("Same-compiler recovery failed for " + item.id) }
            }
            rows.append(.init(id: item.id, family: item.family, source: item.source, requestedMode: item.requestedMode,
                              selection: selection.selection.rawValue, status: status, diagnostics: diagnostics,
                              inspection: inspection, recovery: recovery))
        }
        if let directory = ProcessInfo.processInfo.environment["RHOE_S2_MACRO_AUDIT_DIR"] {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(Record(kind: "RC1.S2.MacroDifferentialAuditObserved.v1", scope: "Actual finite source results using one compiler instance and fresh requests; no native, visual, browser or whole-language result.", rows: rows))
                .write(to: URL(fileURLWithPath: directory).appendingPathComponent("macro-audit-observed.json"), options: .withoutOverwriting)
        }
    }
}
