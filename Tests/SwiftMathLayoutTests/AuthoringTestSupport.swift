import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

struct C13AuthoringEvidence {
    private var sequence = 0
    mutating func emit<T: Encodable>(_ value: T, test: String, stage: String) throws {
        guard let path = ProcessInfo.processInfo.environment["SWIFT_MATH_TEST_OUTPUT"].map({ $0 + "/authoring" }) else { return }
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
