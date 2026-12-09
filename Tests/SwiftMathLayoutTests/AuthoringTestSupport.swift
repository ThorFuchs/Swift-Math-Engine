import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

enum C13AuthoringSupport {
    static func owner(_ registry: RegistrySnapshot, authoring: Bool = true) throws -> KaTeXFontProvider {
        try .init(context: authoring ? .authoringPrimary : .tablesStretch,
                  operatorSelection: registry.operatorDelimiterSelection(),
                  tableSelection: registry.tableSelection(),
                  authoringSelection: authoring ? registry.authoringSelection() : nil)
    }
    static func runs(_ result: LayoutResult) -> [GlyphRun] {
        result.displayList.operations.compactMap { if case .glyphs(let run) = $0 { return run }; return nil }
    }
    static func physicallyEqual(_ a: LayoutResult, _ b: LayoutResult,
                                file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.displayList.metrics, b.displayList.metrics, file: file, line: line)
        XCTAssertEqual(a.displayList.resources, b.displayList.resources, file: file, line: line)
        XCTAssertEqual(a.displayList.operations.count, b.displayList.operations.count, file: file, line: line)
        for (x, y) in zip(a.displayList.operations, b.displayList.operations) {
            switch (x, y) {
            case (.glyphs(let p), .glyphs(let q)):
                XCTAssertEqual(p.font, q.font, file: file, line: line)
                XCTAssertEqual(p.pointSize, q.pointSize, file: file, line: line)
                XCTAssertEqual(p.glyphs, q.glyphs, file: file, line: line)
            case (.fillRule(let p, _), .fillRule(let q, _)): XCTAssertEqual(p, q, file: file, line: line)
            case (.fillPath(let p, _), .fillPath(let q, _)): XCTAssertEqual(p, q, file: file, line: line)
            default: XCTAssertEqual(x, y, file: file, line: line)
            }
        }
    }
}

struct C13AuthoringEvidence {
    private var sequence = 0
    mutating func emit<T: Encodable>(_ value: T, test: String, stage: String) throws {
        guard let path = ProcessInfo.processInfo.environment["RHOE_C13_EVIDENCE_DIR"] else { return }
        let dir = URL(fileURLWithPath: path).appendingPathComponent(test.replacingOccurrences(of: "/", with: "_"))
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        sequence += 1
        try InspectionEncoding.encode(value).write(to: dir.appendingPathComponent("\(sequence)-\(stage).json"))
    }
    struct Source: Encodable { let request: CompileRequest; let outcome: CompileOutcome }
    struct Layout: Encodable { let request: LayoutRequest; let outcome: NativeOutcome }
    struct Perform: Encodable {
        let token: RequestToken
        let creatingThread, performingThread: UInt64
        let context: KaTeXPreparationContext
        let providerRevision, metricsRevision: String
        let request: LayoutRequest
        let outcome: NativeOutcome
    }
    struct PerformRequest: Encodable {
        let token: RequestToken
        let creatingThread: UInt64
        let context: KaTeXPreparationContext
        let request: LayoutRequest
    }
}
