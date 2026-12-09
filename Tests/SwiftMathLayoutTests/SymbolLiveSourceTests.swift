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
    func testAll202ActualBMainInputsInBothModesAt20And40ThroughRealC() throws {
        try audit(context: .symbolsMain, registry: RegistrySnapshot.symbolsMain(), expected: C07Support.reference(), count: 202, name: "main")
    }
    func testAll675ActualBInputsRetain24LogicalPhysicalMappingsThroughRealC() throws {
        try audit(context: .symbolsAll, registry: RegistrySnapshot.symbolsAll(), expected: C07Support.reference("symbols-all"), count: 675, name: "all")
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
    func testIndependentTeXMathitRawVersusEffectiveAndExactGroupScriptRootBoundaries() throws {
        let data = try Data(contentsOf: C04Support.repository.appendingPathComponent(
            "Coordination/W01/Outbox/C/C07/Reference/MainItalicBoundary/results.json"))
        let reference = try JSONDecoder().decode(TeXReference.self, from: data)
        XCTAssertEqual(reference.cases, 256)
        let cases = reference.observations.filter {
            $0.kind == "composition" || $0.kind == "boundary-control"
                || ($0.kind == "individual" && $0.variant == "mathit")
                || ($0.kind == "adjacent" && $0.id.contains("two-aliases"))
        }
        XCTAssertEqual(cases.count, 124)
        var records: [Quality] = []
        for context in [KaTeXPreparationContext.greek123,.symbolsMain] {
            let registry = try context == .greek123 ? RegistrySnapshot.greek123() : RegistrySnapshot.symbolsMain()
            let owner = try KaTeXFontProvider(context: context); defer { try? owner.close() }
            for test in cases {
                let input = test.kind == "individual" ? try XCTUnwrap(test.alias) : test.formula
                let (request, compilation, notation) = try compile(input, registry: registry, mode: test.mode == "display" ? .display : .inline)
                let layoutRequest = try LayoutRequest(notation: notation, profile: context.layoutProfile,
                    nominalSize: DrawingPoints(test.sizeBP), resources: owner.closure)
                guard case .laidOut(let result) = try KaTeXLayout(metrics: owner.metrics).layout(layoutRequest) else {
                    return XCTFail("Actual B quality case unavailable: \(test.id)")
                }
                let runs = result.displayList.operations.compactMap { op -> GlyphRun? in
                    if case .glyphs(let run) = op { run } else { nil }
                }
                let italic = runs.filter { $0.font == KaTeXFace.mainItalic.fontID }
                let epsilon = test.sizeBP * 0.00005 // five-decimal pinned TFM rounding, not a pixel/ink tolerance.
                if test.kind == "individual" {
                    XCTAssertEqual(result.displayList.metrics.advance.value, test.widthBP, accuracy: epsilon)
                    XCTAssertEqual(italic.count, 1)
                } else if test.kind == "adjacent" || test.id.hasPrefix("group-left") || test.id.hasPrefix("group-right") {
                    XCTAssertEqual(italic.count, 2)
                    let firstNode = try XCTUnwrap(notation.draft.nodes.first { $0.id == italic[0].node })
                    guard case .atom(let text, _, _, _) = firstNode.kind else { return XCTFail("Missing actual base") }
                    let metric = try XCTUnwrap(KaTeXMetrics.character(try XCTUnwrap(text.unicodeScalars.first).value, face: .mainItalic))
                    let expectedAdvance = (metric.advance + (context == .greek123 ? metric.italic : 0))*test.sizeBP
                    XCTAssertEqual(italic[1].glyphs[0].position.x.value-italic[0].glyphs[0].position.x.value, expectedAdvance, accuracy: 1e-10)
                    if context.usesSymbolContract {
                        XCTAssertEqual(result.displayList.metrics.advance.value, test.widthBP, accuracy: epsilon)
                    }
                } else if test.id.hasPrefix("capitals-") {
                    XCTAssertEqual(runs.count, test.glyphs.count)
                    for (run, glyph) in zip(runs,test.glyphs) {
                        XCTAssertEqual(run.glyphs[0].position.x.value, glyph.xBP, accuracy: epsilon)
                    }
                    XCTAssertEqual(result.displayList.metrics.advance.value, test.widthBP, accuracy: epsilon)
                } else if test.id.hasPrefix("scripts-") {
                    let script = try XCTUnwrap(notation.draft.nodes.first { node in
                        guard case .scripts(let base, _, _, _) = node.kind else { return false }
                        return notation.draft.nodes.first(where: { $0.id == base })?.compatibilityFace == .mainItalic
                    })
                    guard case .scripts(let base, let lo, let hi, _) = script.kind else { return XCTFail("No actual scripts") }
                    let b = try C04Support.glyph(base,in:result), l = try C04Support.glyph(XCTUnwrap(lo),in:result)
                    let h = try C04Support.glyph(XCTUnwrap(hi),in:result)
                    let rb = try XCTUnwrap(test.glyphs.first { $0.tfm == "cmti10" })
                    let rl = try XCTUnwrap(test.glyphs.first { $0.tfm == "cmmi10" && $0.charCode == 13 })
                    let rh = try XCTUnwrap(test.glyphs.first { $0.tfm == "cmmi10" && $0.charCode == 14 })
                    XCTAssertEqual(l.glyphs[0].position.x.value-b.glyphs[0].position.x.value, rl.xBP-rb.xBP, accuracy: epsilon)
                    XCTAssertEqual(h.glyphs[0].position.x.value-b.glyphs[0].position.x.value, rh.xBP-rb.xBP, accuracy: epsilon)
                } else if test.id.hasPrefix("root-") {
                    // Compare the explicit radicand component origin; no fitted
                    // screenshot/whole-formula offset. Root/degree policy is separate.
                    let normal = try XCTUnwrap(runs.first { $0.font == KaTeXFace.main.fontID })
                    let alias = try XCTUnwrap(italic.first)
                    let rn = try XCTUnwrap(test.glyphs.first { $0.tfm == "cmr10" && $0.charCode == 0 })
                    let ra = try XCTUnwrap(test.glyphs.first { $0.tfm == "cmti10" })
                    XCTAssertEqual(alias.glyphs[0].position.x.value-normal.glyphs[0].position.x.value, ra.xBP-rn.xBP, accuracy: epsilon)
                } else {
                    XCTAssertEqual(italic.count, test.id.hasPrefix("mixed-family") ? 1 : 2)
                    if test.id.hasPrefix("empty-group") || test.id.hasPrefix("mixed-family") {
                        XCTAssertEqual(result.displayList.metrics.advance.value, test.widthBP, accuracy: epsilon)
                    } else if test.id.hasPrefix("script-right"), context.usesSymbolContract {
                        let expected = try XCTUnwrap(test.glyphs.filter { $0.tfm == "cmti10" }.dropFirst().first)
                        XCTAssertEqual(italic[1].glyphs[0].position.x.value, expected.xBP, accuracy: epsilon)
                    }
                }
                records.append(.init(referenceID: test.id, context: context.rawValue,
                    classification: context.usesSymbolContract ? "bounded TeX rule; isolated/script/root raw retained, eligible adjacency corrected" : "frozen historical Greek; adjacency difference preserved",
                    request: request, compilation: compilation, layout: result))
            }
        }
        XCTAssertEqual(records.count, 248)
        try C07Support.write(records, "mathit-quality-248.json")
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
