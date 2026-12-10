import Foundation
import XCTest
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

final class SymbolLiveSourceTests: XCTestCase {
    struct Live: Encodable {
        let kind = "actual E-adopted B source, no manual notation replacement"
        let request: CompileRequest
        let compilation: CompilationAvailability
        let preparation: ResourcePreparationOutcome
        let layout: LayoutResult
        let creatingPhysicalThread: UInt64
    }
    struct Gap: Encodable {
        let kind = "actual B source/Core-independent layout attempt; explicit pinned resource gap"
        let request: CompileRequest
        let compilation: CompilationAvailability
        let outcome: NativeOutcome
    }
    private func audit(context: KaTeXPreparationContext, registry: RegistrySnapshot, expected: C07Support.Reference, count: Int, name: String) throws {
        let owner = try KaTeXFontProvider(context: context); defer { try? owner.close() }
        let thread = try C04Support.thread()
        let preparation = try owner.prepare(.init(profile: .rhoeTeXQualityV1, resources: owner.closure))
        guard case .prepared = preparation else { return XCTFail("No actual resource receipt") }
        var records: [Live] = []
        var gaps: [Gap] = []
        for entry in expected.records {
            for mode in [MathMode.inline, .display] {
                let (request, compilation, notation) = try compile(entry.input, registry: registry, mode: mode)
                XCTAssertEqual(notation.schemaVersion, 3)
                XCTAssertEqual(notation.draft.atomContractRevision, SymbolAtomContract.revision)
                let atoms = notation.draft.nodes.filter { if case .atom = $0.kind { true } else { false } }
                let atom = try XCTUnwrap(atoms.first); XCTAssertEqual(atoms.count, 1)
                guard case .atom(let text, let role, let cls, let variant) = atom.kind else { return XCTFail("No B atom") }
                XCTAssertTrue(text.utf8.elementsEqual(entry.declaration.text.utf8))
                XCTAssertEqual(role, entry.declaration.role); XCTAssertEqual(cls, entry.declaration.atomClass)
                XCTAssertEqual(variant, entry.declaration.variant); XCTAssertEqual(atom.compatibilityFace, entry.declaration.compatibilityFace)
                XCTAssertEqual(atom.coreText, entry.declaration.coreText)
                for span in atom.origin.spans {
                    XCTAssertEqual(span.source, request.sources.primary.key)
                    XCTAssertTrue(try request.sources.primary.slice(span).utf8.elementsEqual(entry.input.utf8))
                }
                let nodes = Dictionary(uniqueKeysWithValues: notation.draft.nodes.map { ($0.id,$0) })
                XCTAssertNotNil(nodes[notation.draft.root]) // Follow the real root/children, no fixture ID convention.
                for node in nodes.values { for child in node.kind.children { XCTAssertNotNil(nodes[child]) } }
                for size in [20.0,40.0] {
                    let face = KaTeXFace(intent:try XCTUnwrap(atom.compatibilityFace))
                    if let reason = KaTeXMetrics.preparationGap(scalar:entry.scalar,face:face,context:context) {
                        let outcome = try KaTeXLayout(metrics:owner.metrics).layout(.init(notation:notation,profile:context.layoutProfile,
                            nominalSize:DrawingPoints(size),resources:owner.closure))
                        guard case .unsupported(let diagnostics) = outcome else { return XCTFail("Pinned degree mismatch was hidden") }
                        XCTAssertEqual(diagnostics.first?.message,reason)
                        gaps.append(.init(request:request,compilation:compilation,outcome:outcome)); continue
                    }
                    let result = try C07Support.layout(notation, owner: owner, size: size)
                    let glyph = try C04Support.glyph(atom.id, in: result)
                    XCTAssertEqual(glyph.glyphs.map(\.glyph.rawValue), [entry.glyph])
                    XCTAssertEqual(glyph.font, KaTeXFace(intent: try XCTUnwrap(atom.compatibilityFace)).fontID)
                    XCTAssertEqual(glyph.pointSize.value, size)
                    XCTAssertEqual(result.displayList.metrics.advance.value, (entry.tuple[4]+entry.tuple[2])*size, accuracy: 1e-10)
                    XCTAssertEqual(try C04Support.thread(), thread)
                    records.append(.init(request: request, compilation: compilation, preparation: preparation,
                        layout: result, creatingPhysicalThread: thread))
                }
            }
        }
        XCTAssertEqual(expected.records.count,count)
        XCTAssertEqual(records.count+gaps.count, count*4)
        XCTAssertEqual(gaps.count,context == .symbolsAll ? 8 : 0)
        try C07Support.write(records, "actual-B-"+name+"-"+String(count*4)+".json")
        try C07Support.write(gaps,"actual-B-"+name+"-unprepared.json")
    }

    struct TeXReference: Decodable { let cases: Int; let observations: [TeXCase] }
    struct TeXCase: Decodable {
        let id, formula, mode, kind: String
        let alias, variant: String?
        let sizeBP, widthBP: Double
        let glyphs: [TeXGlyph]
    }
    struct TeXGlyph: Decodable {
        let xBP, yBP, fontSizeBP, advanceBP: Double
        let tfm: String
        let charCode: Int
    }
    struct Quality: Encodable {
        let referenceID, context, classification: String
        let request: CompileRequest
        let compilation: CompilationAvailability
        let layout: LayoutResult
    }

    private func compile(_ input: String, registry: RegistrySnapshot, mode: MathMode) throws -> (CompileRequest, CompilationAvailability, ValidatedNotationDocument) {
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "C07.actual-B."+input, revision: 1),
            text: input, profile: .katex019)), registry: registry.identity, mode: mode)
        let compiler = TeXCompiler(registry: registry)
        let compilation = try MathEngine(compiler: compiler).compile(request)
        guard case .completed(.compiled(let notation)) = compilation else {
            throw ContractError.invalid("C07 real source rejected: \(input): \(compilation)")
        }
        XCTAssertEqual(notation.draft.producer, .compatibilityCompiler(revision: compiler.producerRevision))
        XCTAssertEqual(notation.draft.sources,request.sources); XCTAssertEqual(notation.draft.registry,registry.identity)
        XCTAssertEqual(notation.draft.mode,mode); XCTAssertEqual(notation.budgets,request.budgets)
        for node in notation.draft.nodes { try notation.draft.sources.validate(node.origin) }
        return (request,compilation,notation)
    }
}
