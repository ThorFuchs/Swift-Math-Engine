import XCTest
import Foundation
import CryptoKit
import SwiftMathNative
import SwiftMathModel

final class ZeroAuditArtifactTests: XCTestCase {
    struct FixtureFile: Decodable { let fixtures: [Fixture] }
    struct Fixture: Decodable { let id, source: String; let displayMode: Bool }
    struct Row: Encodable {
        let id, source, output, path, sha256, compilerProducer: String
        let displayMode: Bool; let bytes: Int; let sourceProfile: SourceProfile; let registry: RegistryIdentity
        let layoutProfile: LayoutProfile?; let layoutProducer: DisplayProducer?; let rendererRevision: String?
        let fontResources: [FontResource]; let mathMLTarget: CoreTarget?; let mathMLProducer: String?; let stylesheetPath: String?
    }
    func testRetainSelectedActualOutputs() throws {
        guard let path = ProcessInfo.processInfo.environment["RHOE_ZERO_ARTIFACT_DIR"] else { throw XCTSkip("Explicit audit output directory is required") }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let all = try JSONDecoder().decode(FixtureFile.self, from: Data(contentsOf: root.appendingPathComponent("Sources/SwiftMathFixtureKit/Resources/fixtures-w24-canonical.json"))).fixtures
        let ids = ["g00-f01","g00-f02","g00-f03","g00-f04","g00-f05","g00-f06","g01-f01","g02-f02"]
        let engine = HeadlessEngine(), dir = URL(fileURLWithPath: path); var rows: [Row] = []
        for id in ids {
            guard let fixture = all.first(where: { $0.id == id }) else { XCTFail("Missing \(id)"); return }
            for (name, output) in [("katex.pdf",HeadlessOutput.pdf(.kaTeXFonts)),("opentype.pdf",.pdf(.openType)),("presentation.mathml",.presentationMathML)] {
                let result = try engine.render(HeadlessRequest(source: fixture.source, documentID: "zero-artifact-" + id, mode: fixture.displayMode ? .display : .inline, output: output))
                let file = id + "-" + name; try result.data.write(to: dir.appendingPathComponent(file), options: .withoutOverwriting)
                var cssFile: String? = nil
                if let css = result.stylesheet { let f = id + "-presentation.css"; try Data(css.utf8).write(to: dir.appendingPathComponent(f), options: .withoutOverwriting); cssFile = f }
                let hash = SHA256.hash(data: result.data).map { String(format: "%02x", $0) }.joined()
                rows.append(.init(id:id,source:fixture.source,output:name,path:file,sha256:hash,compilerProducer:result.compilerProducer,displayMode:fixture.displayMode,bytes:result.data.count,sourceProfile:result.sourceProfile,registry:result.registry,layoutProfile:result.layoutProfile,layoutProducer:result.layoutProducer,rendererRevision:result.rendererRevision,fontResources:result.fontResources,mathMLTarget:result.mathMLTarget,mathMLProducer:result.mathMLProducer,stylesheetPath:cssFile))
            }
        }
        XCTAssertEqual(rows.count, 24)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(rows).write(to: dir.appendingPathComponent("outputs.json"), options: .withoutOverwriting)
    }
}
