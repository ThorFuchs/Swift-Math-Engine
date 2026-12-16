import Foundation
import Darwin
import CryptoKit
import XCTest
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFixtureKit
import SwiftMathTeX
import SwiftMathAppleFonts
import SwiftMathLayout

private func sha256Hex(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

enum C04Support {
    static var repository: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
    static func candidate() throws -> RegistrySnapshot {
        let data = try Data(contentsOf: repository.appendingPathComponent("Tests/Fixtures/Registry/A03.registry.json"))
        let hash = "26f33092b9ff90c9465c32b0fbbe7cb7a5a945ce0c35772047ba1926c554bcbf"
        guard sha256Hex(data) == hash else { throw ContractError.invalid("Exact candidate bytes changed") }
        return try .init(identity: .init(revision: "A03.six-symbols.candidate.v1", digest: SHA256Digest(hash)),
                         manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    static func fixture(_ id: String) throws -> Fixture {
        let catalog = try FixtureCatalog.load()
        try FixtureCatalogAdmission.current().validate(catalog)
        return try XCTUnwrap(catalog.groups.flatMap(\.fixtures).first { $0.id == id })
    }
    static func compile(_ text: String, id: String, registry: RegistrySnapshot, mode: MathMode = .display,
                        budgets: EngineBudgets = .init()) throws -> (CompileRequest, CompilationAvailability, ValidatedNotationDocument) {
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: id, revision: 1),
            text: text, profile: .katex019)), registry: registry.identity, mode: mode, budgets: budgets)
        let compilation = try MathEngine(compiler: TeXCompiler(registry: registry)).compile(request)
        guard case .completed(.compiled(let notation)) = compilation else { throw ContractError.invalid("C04 compile failed: \(compilation)") }
        XCTAssertEqual(notation.draft.producer, .compatibilityCompiler(revision: "W01.B.TeX.v2"))
        XCTAssertEqual(notation.draft.sources, request.sources)
        XCTAssertEqual(notation.draft.registry, registry.identity)
        XCTAssertEqual(notation.draft.mode, mode)
        XCTAssertEqual(notation.budgets, budgets)
        for node in notation.draft.nodes { try notation.draft.sources.validate(node.origin) }
        return (request, compilation, notation)
    }
    static func layout(_ notation: ValidatedNotationDocument, owner: KaTeXFontProvider, size: Double = 20) throws -> LayoutResult {
        let engine = MathEngine(preparer: owner, layouter: KaTeXLayout(metrics: owner.metrics))
        let preparation = try engine.prepare(.init(profile: .katex019, resources: owner.closure))
        guard case .prepared(let receipt) = preparation else { throw ContractError.invalid("C04 resource preparation failed") }
        XCTAssertEqual(receipt.request.resources, owner.closure)
        let request = try LayoutRequest(notation: notation, profile: .katex019,
            nominalSize: DrawingPoints(size), resources: owner.closure)
        guard case .laidOut(let result) = try engine.layout(request) else { throw ContractError.invalid("C04 layout unavailable") }
        XCTAssertEqual(result.request, request)
        XCTAssertEqual(result.displayList.resources, owner.closure)
        XCTAssertEqual(Set(result.displayList.knownNodes), Set(notation.draft.nodes.map(\.id)))
        XCTAssertEqual(result.displayList.producer, .layoutEngine(revision: KaTeXLayout.revision))
        return result
    }
    static func glyph(_ node: NodeID, in result: LayoutResult) throws -> GlyphRun {
        try XCTUnwrap(result.displayList.operations.compactMap { op -> GlyphRun? in
            if case .glyphs(let run) = op, run.node == node { run } else { nil }
        }.first)
    }
    static func atom(_ text: String, in notation: ValidatedNotationDocument) throws -> NodeID {
        try XCTUnwrap(notation.draft.nodes.first { node in
            if case .atom(let value, _, _, _) = node.kind { value == text } else { false }
        }?.id)
    }
    static func thread() throws -> UInt64 {
        var id: UInt64 = 0
        guard pthread_threadid_np(nil, &id) == 0 else { throw ContractError.invalid("Cannot observe physical thread") }
        return id
    }
    static func record(_ name: String, request: CompileRequest, compilation: CompilationAvailability,
                       result: LayoutResult, thread: UInt64, input: String) throws {
        guard let path = ProcessInfo.processInfo.environment["SWIFT_MATH_TEST_OUTPUT"].map({ $0 + "/authoring-layout" }) else { return }
        let directory = URL(fileURLWithPath: path).appendingPathComponent(name)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (name, data) in [("request.json", try InspectionEncoding.encode(request)),
                             ("compilation.json", try InspectionEncoding.encode(compilation)),
                             ("layout.json", try InspectionEncoding.encode(result))] {
            try data.write(to: directory.appendingPathComponent(name))
        }
        let scope: [String: Any] = ["input": input, "creatingThreadID": thread, "samePhysicalThreadChecked": true,
            "sourceSHA256": sha256Hex(Data(request.sources.primary.text.utf8)),
            "layoutProducer": KaTeXLayout.revision, "drawingExecutedInPackageCTest": false, "comparison": "notRun"]
        try JSONSerialization.data(withJSONObject: scope, options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("scope.json"))
    }
}
