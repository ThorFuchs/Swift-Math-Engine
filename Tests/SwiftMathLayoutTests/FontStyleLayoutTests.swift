import Foundation
import CoreText
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Actual E selected schema4 data and real B source; no manual-notation substitute.
final class FontStyleLayoutTests: XCTestCase {
    struct Corpus: Decodable {let rows:[Input]}
    struct Input: Decodable {let id,source,kind:String}
    private func compile(_ source: String, id: String, registry: RegistrySnapshot, mode: MathMode, compiler existing: TeXCompiler? = nil) throws -> ValidatedNotationDocument {
        let request = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:id,revision:1),text:source,profile:.katex019)),
            registry:registry.identity,mode:mode)
        let compiler=existing ?? TeXCompiler(registry:registry)
        guard case .compiled(let result) = try compiler.compile(request) else {
            throw ContractError.invalid("C08 actual B source rejected: " + id)
        }
        XCTAssertEqual(result.schemaVersion,FontStyleContract.schemaVersion)
        XCTAssertEqual(result.draft.sources,request.sources);XCTAssertEqual(result.draft.registry,registry.identity)
        XCTAssertEqual(result.draft.mode,mode);XCTAssertEqual(result.budgets,request.budgets)
        XCTAssertEqual(result.draft.producer,.compatibilityCompiler(revision:compiler.producerRevision))
        let nodes = Dictionary(uniqueKeysWithValues:result.draft.nodes.map { ($0.id,$0) })
        XCTAssertNotNil(nodes[result.draft.root])
        for node in nodes.values {
            try result.draft.sources.validate(node.origin)
            XCTAssertTrue(node.kind.children.allSatisfy { nodes[$0] != nil })
        }
        return result
    }
    private func layout(_ document: ValidatedNotationDocument, owner: KaTeXFontProvider, size:Double) throws -> LayoutResult {
        let request = try LayoutRequest(notation:document,profile:owner.context.layoutProfile,
            nominalSize:DrawingPoints(size),resources:owner.closure)
        guard case .laidOut(let result) = try KaTeXLayout(metrics:owner.metrics).layout(request) else {
            throw ContractError.invalid("C08 actual C layout unavailable")
        }
        XCTAssertEqual(result.request,request)
        XCTAssertEqual(result.displayList.producer,.layoutEngine(revision:KaTeXLayout.fontStylesRevision))
        XCTAssertEqual(result.displayList.resources,owner.closure)
        XCTAssertEqual(Set(result.displayList.knownNodes),Set(document.draft.nodes.map(\.id)))
        return result
    }
    func testCompleteFinitePhysicalRecipePlanesAndActualCmap() throws {
        let registry = try RegistrySnapshot.fontsF2()
        let selection = try registry.fontStyleSelection()
        let owner = try KaTeXFontProvider(context:.fontStyles,selection:selection);defer { try? owner.close() }
        XCTAssertEqual(owner.metrics.selection,selection)
        let preparation=try owner.prepare(.init(profile:.rhoeTeXFontStyleV1,resources:owner.closure))
        guard case .prepared(let receipt)=preparation else { return XCTFail("Selected context preparation receipt missing") }
        XCTAssertEqual(receipt.providerRevision,KaTeXFontProvider.fontStylesRevision)
        XCTAssertEqual(receipt.request.resources,owner.closure)
        XCTAssertEqual(owner.producerRevision,KaTeXFontProvider.fontStylesRevision)
        XCTAssertEqual(owner.metrics.producerRevision,KaTeXMetrics.fontStylesRevision)
        struct Observation: Encodable {
            let recipe: FontAtomRecipe
            let lookup, effective: [Double]?
            let physicalAdvance: Double?
            let preparedGlyph: PreparedObservation?
        }
        struct PreparedObservation: Encodable { let glyph: UInt16; let inkEm:[Double] }
        var observations:[Observation]=[]
        var observed = Set<String>(), gaps = 0
        for recipe in selection.recipes {
            if recipe.nativeGap != nil {
                XCTAssertThrowsError(try KaTeXMetrics.fontStyleCharacter(recipe));gaps += 1
                observations.append(.init(recipe:recipe,lookup:nil,effective:nil,physicalAdvance:nil,preparedGlyph:nil))
                continue
            }
            let effective = try KaTeXMetrics.fontStyleCharacter(recipe)
            let lookup = try XCTUnwrap(KaTeXMetrics.character(recipe.metricScalar,face:KaTeXFace(fontFace:recipe.metricFace)))
            let face = KaTeXFace(fontFace:recipe.physicalFace)
            let key = face.rawValue + "/" + String(recipe.physicalScalar)
            let expected = try XCTUnwrap(KaTeXMetrics.physicalAdvance(recipe.physicalScalar,face:face))
            let prepared = try XCTUnwrap(owner.metrics.glyph(recipe.physicalScalar,face:face))
            observations.append(.init(recipe:recipe,lookup:[lookup.depth,lookup.height,lookup.italic,lookup.skew,lookup.advance],
                effective:[effective.depth,effective.height,effective.italic,effective.skew,effective.advance],physicalAdvance:expected,
                preparedGlyph:.init(glyph:prepared.glyph.rawValue,inkEm:[prepared.inkX,prepared.inkY,prepared.inkWidth,prepared.inkHeight])))
            guard observed.insert(key).inserted else { continue }
            _ = try owner.withVerifiedFont(face.fontID,pointSize:DrawingPoints(20)) { font in
                var character = UniChar(recipe.physicalScalar),glyph = CGGlyph(0),advance = CGSize.zero
                XCTAssertTrue(CTFontGetGlyphsForCharacters(font,&character,&glyph,1))
                XCTAssertEqual(glyph,prepared.glyph.rawValue)
                CTFontGetAdvancesForGlyphs(font,.horizontal,&glyph,&advance,1)
                XCTAssertEqual(advance.width/20,expected,accuracy:0.000001)
            }
        }
        XCTAssertGreaterThan(observed.count,500)
        XCTAssertGreaterThan(gaps,0)
        XCTAssertFalse(owner.metrics.faces.contains(.caligraphicBold))
        if let path=ProcessInfo.processInfo.environment["RHOE_C08_EVIDENCE_DIR"] {
            let url=URL(fileURLWithPath:path);try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true)
            try InspectionEncoding.encode(observations).write(to:url.appendingPathComponent("recipe-planes.json"))
            try InspectionEncoding.encode(owner.closure).write(to:url.appendingPathComponent("recipe-resources.json"))
            try InspectionEncoding.encode(selection).write(to:url.appendingPathComponent("recipe-selection.json"))
            try InspectionEncoding.encode(preparation).write(to:url.appendingPathComponent("recipe-preparation.json"))
        }
    }
    func testAll601PlannedInputsInBothModesAnd20And40ThroughActualBAndC() throws {
        let registry = try RegistrySnapshot.fontsF2()
        let owner = try KaTeXFontProvider(context:.fontStyles,selection:registry.fontStyleSelection());defer { try? owner.close() }
        let corpus = try JSONDecoder().decode(Corpus.self,from:Data(contentsOf:C04Support.repository.appendingPathComponent(
            "Coordination/W01/Outbox/C/C08/Reference/source-corpus.json")))
        let rows = corpus.rows.filter { $0.kind != "C08-owned-composite" }
        XCTAssertEqual(rows.count,601)
        XCTAssertEqual(rows.filter { $0.kind == "wide-ledger" }.count,561)
        let compiler=TeXCompiler(registry:registry)
        for input in rows {for mode in [MathMode.inline,.display] {
            let document = try compile(input.source,id:"C08."+input.id+mode.rawValue,registry:registry,mode:mode,compiler:compiler)
            for size in [20.0,40.0] { _ = try layout(document,owner:owner,size:size) }
        }}
    }
    func testKnown56WrapperGapsAreScopedAndDoNotPoisonUsablePreparation() throws {
        let registry = try RegistrySnapshot.fontsF2()
        let owner = try KaTeXFontProvider(context:.fontStyles,selection:registry.fontStyleSelection());defer { try? owner.close() }
        let corpus = try JSONDecoder().decode(Corpus.self,from:Data(contentsOf:C04Support.repository.appendingPathComponent(
            "Coordination/W01/Outbox/C/C08/Reference/native-gap-controls.json")))
        XCTAssertEqual(corpus.rows.count,56)
        let compiler=TeXCompiler(registry:registry)
        for input in corpus.rows {for mode in [MathMode.inline,.display] {
            let document = try compile(input.source,id:"C08."+input.id+mode.rawValue,registry:registry,mode:mode,compiler:compiler)
            for size in [20.0,40.0] {
                let result = try KaTeXLayout(metrics:owner.metrics).layout(.init(notation:document,profile:owner.context.layoutProfile,
                    nominalSize:DrawingPoints(size),resources:owner.closure))
                guard case .unsupported(let diagnostics) = result else { return XCTFail("Finite missing recipe became native success") }
                XCTAssertTrue(diagnostics[0].message.contains("native gap"));XCTAssertFalse(diagnostics[0].spans.isEmpty)
            }
        }}
        _ = try layout(compile("x",id:"C08.after.gaps",registry:registry,mode:.inline),owner:owner,size:20)
    }
    func testScopedStylesAndFontReplacementUseActualGlyphSizesAndRestore() throws {
        let registry = try RegistrySnapshot.fontsF2()
        let owner = try KaTeXFontProvider(context:.fontStyles,selection:registry.fontStyleSelection());defer { try? owner.close() }
        let source = #"{\scriptstyle a+{\displaystyle b}+c}+d"#
        let document = try compile(source,id:"C08.style.restore",registry:registry,mode:.inline)
        let result = try layout(document,owner:owner,size:20)
        let sizes = result.displayList.operations.compactMap { op -> Double? in if case .glyphs(let run) = op { run.pointSize.value } else { nil } }
        XCTAssertEqual(sizes,[14,14,20,14,14,20,20])
        let nested = try compile(#"\mathsf{A\mathrm{B}C}+x"#,id:"C08.font.restore",registry:registry,mode:.display)
        let fonts = try layout(nested,owner:owner,size:20).displayList.operations.compactMap { op -> FontID? in
            if case .glyphs(let run) = op { run.font } else { nil }
        }
        XCTAssertEqual(fonts,[KaTeXFace.sansSerif.fontID,KaTeXFace.main.fontID,KaTeXFace.sansSerif.fontID,KaTeXFace.main.fontID,KaTeXFace.mathItalic.fontID])
        for source in [#"{\scriptstyle\sqrt{x}}"#, #"x^{\displaystyle a}+x^{\scriptstyle b}"#,
                       #"{\displaystyle\sum_{i=1}^n x_i}+{\textstyle\sum_{i=1}^n x_i}"#] {
            _ = try layout(compile(source,id:"C08.style.composite",registry:registry,mode:.inline),owner:owner,size:20)
        }
    }
    func testSelectionRegistryAndFrozenProfilesCannotBeMixed() throws {
        let registry = try RegistrySnapshot.fontsF2()
        let owner = try KaTeXFontProvider(context:.fontStyles,selection:registry.fontStyleSelection());defer { try? owner.close() }
        let old = try C04Support.compile("x",id:"C08.frozen.reject",registry:RegistrySnapshot.selected()).2
        let request = try LayoutRequest(notation:old,profile:owner.context.layoutProfile,nominalSize:DrawingPoints(20),resources:owner.closure)
        guard case .unsupported = try KaTeXLayout(metrics:owner.metrics).layout(request) else { return XCTFail("Old source/card cannot stamp schema4") }
        let new = try compile("x",id:"C08.new.reject",registry:registry,mode:.inline)
        guard case .unsupported = try KaTeXLayout(metrics:owner.metrics).layout(.init(notation:new,profile:.rhoeTeXQualityV1,
            nominalSize:DrawingPoints(20),resources:owner.closure)) else { return XCTFail("Frozen profile cannot stamp new context") }
    }
}
