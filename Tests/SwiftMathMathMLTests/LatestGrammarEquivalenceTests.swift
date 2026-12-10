import XCTest
import Foundation
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

/// The evolving grammar (F2) starts as sharedV15: on the coverage corpus it
/// accepts, rejects and exports exactly what the frozen selection does, under
/// its own producer and schema. Surfaces added later are tested on their own.
final class LatestGrammarEquivalenceTests: XCTestCase {
    private struct Case: Decodable { let source: String; let modes: [String] }

    func testLatestMatchesSharedV15OnTheCorpus() throws {
        let corpus = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Tools/Coverage/corpus.jsonl").standardized
        let lines = try String(contentsOf: corpus, encoding: .utf8).split(separator: "\n")
        let registry = try RegistrySnapshot.w24EverydaySourceShared()
        let compiler = TeXCompiler(registry: registry)
        let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        var compared = 0, accepted = 0
        // Every seventh corpus line keeps the run short and still spans the corpus.
        for (index, line) in lines.enumerated() where index % 7 == 0 {
            let item = try JSONDecoder().decode(Case.self, from: Data(line.utf8))
            for mode in item.modes {
                let source = SourceDocument(key: .init(documentID: "latest-\(index)", revision: 1), text: item.source,
                                            profile: W24Contract.sourceProfile)
                guard let compile = try? CompileRequest(sources: .init(primary: source), registry: registry.identity,
                                                         mode: mode == "display" ? .display : .inline) else { continue }
                func run(_ selection: MacroSelection) throws -> (AuthenticatedMacroCompilation?, String?) {
                    guard case .compiled(let compilation) = try compiler.compileMacro(MacroCompileRequest(compile: compile, selection: selection))
                    else { return (nil, nil) }
                    guard case .exported(let bundle) = try exporter.exportMacro(compilation) else { return (compilation, nil) }
                    return (compilation, bundle.markup)
                }
                let (latest, latestMarkup) = try run(.latest)
                let (frozen, frozenMarkup) = try run(.sharedV15)
                compared += 1
                XCTAssertEqual(latest == nil, frozen == nil, item.source)
                XCTAssertEqual(latestMarkup, frozenMarkup, item.source)
                if let latest {
                    accepted += 1
                    XCTAssertEqual(latest.notation.schemaVersion, MacroCompilationContract.latestNotationSchemaVersion)
                    XCTAssertEqual(latest.notation.draft.producer, .compatibilityCompiler(revision: MacroCompilationContract.latestCompilerProducer))
                }
            }
        }
        XCTAssertGreaterThan(compared, 5000)
        XCTAssertGreaterThan(accepted, 1000)
    }

    func testFamilyHelpersAdmitOnlySharedV15AndLatest() {
        XCTAssertTrue(MacroSelection.latest.isSharedV15)
        XCTAssertTrue(MacroSelection.sharedV15.isSharedV15)
        XCTAssertFalse(MacroSelection.sharedV14.isSharedV15)
        XCTAssertTrue(MacroCompilationContract.isSharedV15(MacroCompilationContract.latestCompilerProducer))
        XCTAssertFalse(MacroCompilationContract.isSharedV15(MacroCompilationContract.sharedV14CompilerProducer))
        XCTAssertEqual(MacroCompilationContract.v15Normalized(schema: MacroCompilationContract.latestNotationSchemaVersion),
                       MacroCompilationContract.sharedV15NotationSchemaVersion)
        XCTAssertEqual(MacroCompilationContract.v15Normalized(schema: MacroCompilationContract.sharedV14NotationSchemaVersion),
                       MacroCompilationContract.sharedV14NotationSchemaVersion)
        XCTAssertEqual(MacroCompilationContract.v15Normalized(.compatibilityCompiler(revision: MacroCompilationContract.latestCompilerProducer)),
                       .compatibilityCompiler(revision: MacroCompilationContract.sharedV15CompilerProducer))
    }
}
