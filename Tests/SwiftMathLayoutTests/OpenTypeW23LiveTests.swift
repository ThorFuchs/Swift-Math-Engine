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

/// Requires the actual E/B common-source compiler/projector joined. No manual
/// notation, parser in C, fixture-specific node IDs, Core export or D draw path.
final class OpenTypeW23LiveTests: XCTestCase {
    private struct Record: Encodable {
        let kind = "Actual public B source/projection and creating-thread C preparation/layout; Core/draw/comparison notRun"
        let testedSource: String
        let source: String
        let compile: CompileOutcome
        let projection: OpenTypeSemanticProjection?
        let preparation: ResourcePreparationOutcome?
        let evaluation: OpenTypeLayoutEvaluation?
        let token: RequestToken
        let resources: FontClosure
        let physicalThread: UInt64
        let ownerID: UUID
        let providerRevision, metricsRevision, layoutPolicy: String
    }
    private func save(_ record: Record, key: String) throws {
        guard let path = ProcessInfo.processInfo.environment["RHOE_C22_COMMON_NATIVE_DIR"] else { return }
        let directory = URL(fileURLWithPath:path,isDirectory:true)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let file = directory.appendingPathComponent(key+".json")
        guard !FileManager.default.fileExists(atPath:file.path) else {
            throw ContractError.invalid("Preserve actual common observations; use a fresh invocation directory")
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(record).write(to:file,options:.atomic)
    }
    private func owner() throws -> OpenTypeFontProvider {
        try .init(data:OpenTypeMathResources.stixW23Data(),identity:.stixW23(),profile:.openTypeW23,maximumRequests:256)
    }






}
