import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Actual B source documents -> real C provider/layout. Never substitutes manual
/// notation, Core output, reconstructed node IDs or renderer geometry.
final class AuthoringSourceLayoutTests: XCTestCase {
    private var evidence = C13AuthoringEvidence()
    private func compile(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode) throws -> CompileOutcome {
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "C13.live-source", revision: 1), text: source, profile: .katex019)),
                                         registry: registry.identity, mode: mode)
        try evidence.emit(request, test: name, stage: "source-request")
        let value = try TeXCompiler(registry: registry).compile(request)
        try evidence.emit(C13AuthoringEvidence.Source(request: request, outcome: value), test: name, stage: "source")
        return value
    }
    private func doc(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode) throws -> ValidatedNotationDocument {
        guard case .compiled(let value) = try compile(source, registry, mode) else {
            throw ContractError.invalid("Required live authoring source rejected: " + source)
        }
        XCTAssertEqual(value.schemaVersion, registry.manifest.schemaVersion)
        XCTAssertEqual(value.draft.atomContractRevision, registry.manifest.atomContractRevision)
        XCTAssertEqual(value.draft.sources.primary.text, source); XCTAssertEqual(value.draft.mode, mode)
        XCTAssertEqual(value.draft.registry, registry.identity)
        XCTAssertEqual(value.draft.producer, .compatibilityCompiler(revision: TeXCompiler(registry: registry).producerRevision))
        if registry.manifest.authoring != nil {
            let historical = [TeXCompiler.revision, TeXCompiler.greekRevision, TeXCompiler.symbolsRevision,
                TeXCompiler.fontStyleRevision, TeXCompiler.operatorDelimiterRevision,
                TeXCompiler.tablesRevision, TeXCompiler.tablesStretchRevision]
            XCTAssertFalse(historical.contains(TeXCompiler(registry: registry).producerRevision), "New schema must not carry an old source producer")
        }
        for node in value.draft.nodes { try value.draft.sources.validate(node.origin) }
        return value
    }
    private func layout(_ doc: ValidatedNotationDocument, _ size: Double, _ owner: KaTeXFontProvider) throws -> LayoutResult {
        let request = try LayoutRequest(notation: doc, profile: owner.context.layoutProfile, nominalSize: DrawingPoints(size), resources: owner.closure)
        try evidence.emit(request, test: name, stage: "layout-request")
        guard case .prepared(let preparation) = try owner.prepare(.init(profile: owner.context.layoutProfile, resources: owner.closure)) else {
            throw ContractError.invalid("Real authoring preparation required")
        }
        try evidence.emit(preparation, test: name, stage: "preparation-not-constructor-timing")
        let outcome = try KaTeXLayout(metrics: owner.metrics).layout(request)
        try evidence.emit(C13AuthoringEvidence.Layout(request: request, outcome: outcome), test: name, stage: "layout-not-drawn")
        guard case .laidOut(let value) = outcome else { throw ContractError.invalid("Required authoring layout unavailable") }
        XCTAssertEqual(value.request, request); XCTAssertEqual(value.displayList.resources, owner.closure)
        XCTAssertEqual(value.displayList.producer, .layoutEngine(revision: KaTeXLayout(metrics: owner.metrics).producerRevision))
        XCTAssertEqual(Set(value.displayList.knownNodes), Set(doc.draft.nodes.map(\.id)))
        return value
    }
    private func onlyTable(_ doc: ValidatedNotationDocument) throws -> (node: NotationNode, rows: [[NodeID]], intent: TableIntent) {
        let values = doc.draft.nodes.compactMap { node -> (NotationNode, [[NodeID]], TableIntent)? in
            if case .table(let rows, let intent) = node.kind { return (node, rows, intent) }; return nil
        }
        XCTAssertEqual(values.count, 1)
        return try XCTUnwrap(values.first)
    }
    private func tableSource(_ environment: TableEnvironment, _ body: String, twoColumns: Bool = true) -> String {
        let argument: String
        if environment.isArray { argument = twoColumns ? "{cc}" : "{c}" }
        else if environment == .subarray { argument = "{c}" }
        else if environment == .alignedat { argument = "{1}" }
        else { argument = "" }
        return "\\begin{\(environment.rawValue)}" + argument + body + "\\end{\(environment.rawValue)}"
    }
    func testAllElevenPositiveSpellingsInAllFourStylesBothModesAt20And40() throws {
        let r = try RegistrySnapshot.authoringPrimary(), p = try C13AuthoringSupport.owner(r)
        defer { try? p.close() }
        XCTAssertEqual(p.context.layoutProfile, .rhoeTeXAuthoringV1)
        XCTAssertEqual(p.producerRevision, KaTeXFontProvider.authoringRevision)
        let recipes: [(String, Double, Bool)] = [(#"\,"#, 3, true), (#"\thinspace"#, 3, true),
            (#"\:"#, 4, true), (#"\>"#, 4, true), (#"\medspace"#, 4, true),
            (#"\;"#, 5, true), (#"\thickspace"#, 5, true), (#"\enspace"#, 0.5, false),
            (#"\enskip"#, 0.5, false), (#"\quad"#, 1, false), (#"\qquad"#, 2, false)]
        XCTAssertEqual(Set(recipes.map(\.0)), Set(AuthoringContract.positiveSpaceInputs))
        let styles: [(String, Double, Double)] = [(#"\displaystyle"#, 1, 1), (#"\textstyle"#, 1, 1),
            (#"\scriptstyle"#, 0.7, 1.171), (#"\scriptscriptstyle"#, 0.5, 1.472)]
        for mode in [MathMode.inline, .display] { for (style, scale, quad) in styles {
            let control = try doc("{" + style + " ab}", r, mode)
            for (input, amount, mu) in recipes {
                let value = try doc("{" + style + " a" + input + " b}", r, mode)
                let nodes = value.draft.nodes.filter { $0.spaceIntent != nil }
                XCTAssertEqual(nodes.count, 1)
                XCTAssertEqual(nodes.first?.spaceIntent, r.explicitSpace(for: input))
                for size in [20.0, 40.0] {
                    let a = try layout(value, size, p), b = try layout(control, size, p)
                    let expected = mu ? amount * quad / 18 * size * scale : amount * size
                    XCTAssertEqual(a.displayList.metrics.advance.value - b.displayList.metrics.advance.value, expected, accuracy: 1e-8)
                    let ar = C13AuthoringSupport.runs(a), br = C13AuthoringSupport.runs(b)
                    XCTAssertEqual(ar.count, 2); XCTAssertEqual(br.count, 2)
                    if ar.count == 2 && br.count == 2 {
                        XCTAssertEqual(ar[1].glyphs[0].position.x.value - br[1].glyphs[0].position.x.value, expected, accuracy: 1e-8)
                    }
                }
            }
        }}
    }
    func testExplicitGlueKeepsAutomaticBinaryRelationAndLocalFontBehavior() throws {
        let r = try RegistrySnapshot.authoringPrimary(), p = try C13AuthoringSupport.owner(r); defer { try? p.close() }
        let controls = [(#"a+\quad b"#, "a+b", 1.0), (#"a=\enspace b"#, "a=b", 0.5),
                        (#"\mathsf{a\qquad b}"#, #"\mathsf{ab}"#, 2.0),
                        (#"\mathtt{a\enskip b}"#, #"\mathtt{ab}"#, 0.5)]
        for mode in [MathMode.inline, .display] { for (text, control, em) in controls {
            let a = try doc(text, r, mode), b = try doc(control, r, mode)
            for size in [20.0, 40.0] {
                let x = try layout(a, size, p), y = try layout(b, size, p)
                XCTAssertEqual(x.displayList.metrics.advance.value - y.displayList.metrics.advance.value, em * size, accuracy: 1e-8)
                XCTAssertEqual(C13AuthoringSupport.runs(x).map(\.font), C13AuthoringSupport.runs(y).map(\.font))
            }
        }}
        let attachments = [(#"x_{a\quad b}"#, #"x_{ab}"#, 1.0),
            (#"x^{a\,b}"#, #"x^{ab}"#, 3 * 1.171 / 18 * 0.7),
            (#"x_{y_{a\quad b}}"#, #"x_{y_{ab}}"#, 1.0),
            (#"x_{y_{a\,b}}"#, #"x_{y_{ab}}"#, 3 * 1.472 / 18 * 0.5)]
        for mode in [MathMode.inline, .display] { for (text, control, em) in attachments {
            let a = try doc(text, r, mode), b = try doc(control, r, mode)
            for size in [20.0, 40.0] {
                let x = try layout(a, size, p), y = try layout(b, size, p)
                XCTAssertEqual(x.displayList.metrics.advance.value - y.displayList.metrics.advance.value, em * size, accuracy: 1e-8)
            }
        }}
    }
    func testDirectSubstackUsesActualScriptSubarrayTreeAndLimitPlacement() throws {
        let r = try RegistrySnapshot.authoringPrimary(), p = try C13AuthoringSupport.owner(r); defer { try? p.close() }
        for mode in [MathMode.inline, .display] {
            for body in ["", "a", #"a\\b"#, #"a\\b\\c"#] {
                for inLimit in [false, true] {
                    let direct = #"\substack{"# + body + "}", expanded = tableSource(.subarray, body, twoColumns: false)
                    let a = try doc(inLimit ? #"\sum_{"# + direct + "}" : direct, r, mode)
                    let b = try doc(inLimit ? #"\sum_{"# + expanded + "}" : expanded, r, mode)
                    XCTAssertTrue(a.draft.nodes.contains { $0.origin.recipeID == AuthoringContract.substackRecipeID })
                    let t = try onlyTable(a)
                    XCTAssertEqual(t.intent.environment, .subarray); XCTAssertEqual(t.intent.cellStyle, .script)
                    XCTAssertTrue(t.rows.allSatisfy { $0.count == 1 })
                    for size in [20.0, 40.0] { C13AuthoringSupport.physicallyEqual(try layout(a, size, p), try layout(b, size, p)) }
                }
            }
        }
    }
    func testPositiveDistanceUnitsTerminalRetentionAndDeepCellAbsorption() throws {
        let r = try RegistrySnapshot.authoringPrimary(), p = try C13AuthoringSupport.owner(r); defer { try? p.close() }
        for mode in [MathMode.inline, .display] {
            let control = try doc(#"\begin{array}{c}a\end{array}"#, r, mode)
            for (literal, em) in [("2pt", 0.2), (".25em", 0.25), ("0.5ex", 0.2155), ("+ 0pt", 0)] {
                let d = try doc(#"\begin{array}{c}a\\["# + literal + #"]\end{array}"#, r, mode), t = try onlyTable(d)
                XCTAssertEqual(t.rows.count, 1); XCTAssertEqual(t.intent.authoring?.rowDistances.count, 1)
                XCTAssertEqual(t.intent.authoring?.rowDistances.first?.row, 0)
                for size in [20.0, 40.0] {
                    let a = try layout(d, size, p), b = try layout(control, size, p)
                    XCTAssertEqual(a.displayList.metrics.ascent.value - b.displayList.metrics.ascent.value, em * size / 2, accuracy: 1e-8)
                    XCTAssertEqual(a.displayList.metrics.descent.value - b.displayList.metrics.descent.value, em * size / 2, accuracy: 1e-8)
                }
            }
            // Both fractions are selected source. Their depth is at least
            // (.345 + .344*.7)em=.5858em > strut .36em+2pt .2em.
            // The unselected dfrac command remains an explicit rejection below.
            let deep = try doc(#"\begin{array}{c}\frac{a}{\frac{a}{b}}\\[2pt]\end{array}"#, r, mode)
            let deepControl = try doc(#"\begin{array}{c}\frac{a}{\frac{a}{b}}\end{array}"#, r, mode)
            for size in [20.0, 40.0] { C13AuthoringSupport.physicallyEqual(try layout(deep, size, p), try layout(deepControl, size, p)) }
            for environment in [TableEnvironment.array, .smallmatrix, .subarray] {
                for style in [#"\scriptstyle "#, #"\scriptscriptstyle "#] {
                    let a = try doc("{" + style + tableSource(environment, #"a\\[.25em]"#, twoColumns: false) + "}", r, mode)
                    let b = try doc("{" + style + tableSource(environment, "a", twoColumns: false) + "}", r, mode)
                    for size in [20.0, 40.0] {
                        let x = try layout(a, size, p), y = try layout(b, size, p)
                        // Em row distance keeps its text-options size even when
                        // outer struts shrink or cells use absolute script style.
                        XCTAssertEqual(x.displayList.metrics.ascent.value - y.displayList.metrics.ascent.value, 0.125 * size, accuracy: 1e-8)
                        XCTAssertEqual(x.displayList.metrics.descent.value - y.displayList.metrics.descent.value, 0.125 * size, accuracy: 1e-8)
                        XCTAssertEqual(C13AuthoringSupport.runs(x).map(\.pointSize), C13AuthoringSupport.runs(y).map(\.pointSize))
                    }
                }
            }
        }
    }
    func testSolidBoundaryRulesRetainOwnersAxisAndOverhangingInk() throws {
        let r = try RegistrySnapshot.authoringPrimary(), p = try C13AuthoringSupport.owner(r); defer { try? p.close() }
        for mode in [MathMode.inline, .display] {
            let d = try doc(#"\begin{array}{|c|}\hline a\\\hline b\\\hline\end{array}"#, r, mode)
            let control = try doc(#"\begin{array}{c}a\\b\end{array}"#, r, mode), t = try onlyTable(d)
            XCTAssertEqual(t.intent.authoring?.horizontalRules.map(\.boundary), [0, 1, 2])
            XCTAssertEqual(t.intent.authoring?.verticalRules.map(\.boundary), [0, 1])
            let suffix = try doc(#"\begin{array}{c|cc}a\end{array}"#, r, mode)
            let terminal = try doc(#"\begin{array}{c|}a\end{array}"#, r, mode)
            let suffixTable = try onlyTable(suffix)
            XCTAssertEqual(suffixTable.intent.columnAlignments.count, 1)
            XCTAssertEqual(suffixTable.intent.authoring?.verticalRules.map(\.boundary), [1])
            for size in [20.0, 40.0] {
                C13AuthoringSupport.physicallyEqual(try layout(suffix, size, p), try layout(terminal, size, p))
                let a = try layout(d, size, p), b = try layout(control, size, p), thickness = 0.04 * size
                let rules = a.displayList.operations.compactMap { op -> MathRect? in
                    if case .fillRule(let rect, let owner) = op, owner == t.node.id { return rect }; return nil
                }
                XCTAssertEqual(rules.count, 5)
                XCTAssertEqual(a.displayList.metrics.advance, b.displayList.metrics.advance)
                XCTAssertEqual(a.displayList.metrics.ascent, b.displayList.metrics.ascent)
                XCTAssertEqual(a.displayList.metrics.descent, b.displayList.metrics.descent)
                XCTAssertEqual(a.displayList.metrics.inkBounds.origin.y.value + a.displayList.metrics.inkBounds.height.value,
                               b.displayList.metrics.ascent.value + thickness, accuracy: 1e-8)
                XCTAssertEqual(a.displayList.metrics.inkBounds.origin.x.value, -thickness / 2, accuracy: 1e-8)
                let hs = rules.filter { abs($0.height.value - thickness) < 1e-9 }
                XCTAssertEqual(hs.count, 3)
                for (rect, y) in zip(hs, [1.45, 0.25, -0.95]) { XCTAssertEqual(rect.origin.y.value, y * size, accuracy: 1e-8) }
                let ar = C13AuthoringSupport.runs(a), br = C13AuthoringSupport.runs(b)
                XCTAssertEqual(ar.map(\.glyphs), br.map(\.glyphs)) // Single lines do not shift cell baselines.
            }
            for (style, scale) in [(#"\scriptstyle "#, 0.7), (#"\scriptscriptstyle "#, 0.5)] {
                let xdoc = try doc("{" + style + #"\begin{array}{|c|}\hline a\\\hline b\\\hline\end{array}}"#, r, mode)
                let ydoc = try doc("{" + style + #"\begin{array}{c}a\\b\end{array}}"#, r, mode)
                let table = try onlyTable(xdoc)
                for size in [20.0, 40.0] {
                    let x = try layout(xdoc, size, p), y = try layout(ydoc, size, p), thickness = 0.04 * scale * size
                    let lines = x.displayList.operations.compactMap { op -> MathRect? in
                        if case .fillRule(let rect, let owner) = op, owner == table.node.id { return rect }; return nil
                    }
                    XCTAssertEqual(lines.count, 5)
                    XCTAssertEqual(lines.filter { abs($0.height.value - thickness) < 1e-9 }.count, 3)
                    XCTAssertEqual(lines.filter { abs($0.width.value - thickness) < 1e-9 }.count, 2)
                    XCTAssertEqual(x.displayList.metrics.ascent, y.displayList.metrics.ascent)
                    XCTAssertEqual(x.displayList.metrics.descent, y.displayList.metrics.descent)
                    XCTAssertEqual(x.displayList.metrics.inkBounds.origin.y.value + x.displayList.metrics.inkBounds.height.value,
                                   y.displayList.metrics.ascent.value + thickness, accuracy: 1e-8)
                    XCTAssertEqual(x.displayList.metrics.inkBounds.origin.x.value, -thickness / 2, accuracy: 1e-8)
                    XCTAssertEqual(C13AuthoringSupport.runs(x).map(\.glyphs), C13AuthoringSupport.runs(y).map(\.glyphs))
                }
            }
        }
    }
    func testHorizontalRulesAcrossAllTwentyThreeEnvironmentsAndFenceGrowth() throws {
        let r = try RegistrySnapshot.authoringPrimary(), p = try C13AuthoringSupport.owner(r); defer { try? p.close() }
        for environment in try r.tableSelection().environments { for mode in [MathMode.inline, .display] {
            let d = try doc(tableSource(environment, #"\hline a\\\hline b\\\hline"#, twoColumns: false), r, mode)
            let t = try onlyTable(d)
            for size in [20.0, 40.0] {
                let a = try layout(d, size, p)
                XCTAssertEqual(a.displayList.operations.filter { if case .fillRule(_, let n) = $0 { return n == t.node.id }; return false }.count, 3)
            }
        }}
        let a = try doc(#"\begin{pmatrix}a\\[1em]b\end{pmatrix}"#, r, .display)
        let b = try doc(#"\begin{pmatrix}a\\b\end{pmatrix}"#, r, .display)
        XCTAssertGreaterThan(try layout(a, 20, p).displayList.metrics.ascent.value, try layout(b, 20, p).displayList.metrics.ascent.value)
    }
    func testTopRuleKeepsRealSourceFenceAndCellGeometryWhileAddingOnlyInk() throws {
        let r = try RegistrySnapshot.authoringPrimary(), p = try C13AuthoringSupport.owner(r); defer { try? p.close() }
        for mode in [MathMode.inline, .display] {
            let a = try doc(#"\begin{pmatrix}\hline a\\b\end{pmatrix}"#, r, mode)
            let b = try doc(#"\begin{pmatrix}a\\b\end{pmatrix}"#, r, mode), table = try onlyTable(a)
            for size in [20.0, 40.0] {
                let x = try layout(a, size, p), y = try layout(b, size, p)
                XCTAssertEqual(x.displayList.metrics.advance, y.displayList.metrics.advance)
                XCTAssertEqual(x.displayList.metrics.ascent, y.displayList.metrics.ascent)
                XCTAssertEqual(x.displayList.metrics.descent, y.displayList.metrics.descent)
                let xr = C13AuthoringSupport.runs(x), yr = C13AuthoringSupport.runs(y)
                XCTAssertEqual(xr.map(\.font), yr.map(\.font))
                XCTAssertEqual(xr.map(\.pointSize), yr.map(\.pointSize)); XCTAssertEqual(xr.map(\.glyphs), yr.map(\.glyphs))
                XCTAssertEqual(x.displayList.operations.filter { if case .fillRule(_, let n) = $0 { return n == table.node.id }; return false }.count, 1)
            }
        }
    }
    func testOldTableAndNonTableControlsConserveGeometryAcrossExactSelections() throws {
        let r = try RegistrySnapshot.authoringPrimary(), old = try RegistrySnapshot.tablesStretch()
        let p = try C13AuthoringSupport.owner(r), q = try C13AuthoringSupport.owner(old, authoring: false)
        defer { try? p.close(); try? q.close() }
        var texts = [#"a+\frac{1}{2}"#, #"\sqrt{x}"#, #"\left(a\middle|b\right)"#, #"\sum_{a}^{b}"#, #"\mathit{log}x"#]
        for e in try r.tableSelection().environments {
            let single = e == .subarray || e == .gathered
            texts.append(tableSource(e, single ? #"a\\b"# : #"a&b\\c&d"#, twoColumns: !single))
        }
        for text in texts { for mode in [MathMode.inline, .display] {
            let a = try doc(text, r, mode), b = try doc(text, old, mode)
            for size in [20.0, 40.0] { C13AuthoringSupport.physicallyEqual(try layout(a, size, p), try layout(b, size, q)) }
        }}
    }
    func testReservedAndMalformedSourceHasExplicitDiagnosticsWithoutLayoutSubstitution() throws {
        let r = try RegistrySnapshot.authoringPrimary()
        let cases: [(String, Diagnostic.Code)] = [
            (#"\begin{array}{c}\dfrac{a}{b}\\[2pt]\end{array}"#, .unsupportedFeature),
            (#"a\!b"#, .unsupportedFeature), (#"a\negmedspace b"#, .unsupportedFeature),
            (#"\begin{array}{c}a\\[-1em]b\end{array}"#, .unsupportedFeature),
            (#"\begin{array}{:c}a\end{array}"#, .unsupportedFeature),
            (#"\begin{array}{c}\hdashline a\end{array}"#, .unsupportedFeature),
            (#"\begin{array}{||c}a\end{array}"#, .unsupportedFeature),
            (#"\begin{array}{cc|}a\end{array}"#, .unsupportedFeature),
            (#"\begin{array}{c}\hline\hline a\end{array}"#, .unsupportedFeature),
            (#"\begin{array}{c}a\\[1e2pt]b\end{array}"#, .invalidSyntax),
            (#"\begin{array}{c}a\\[1025pt]b\end{array}"#, .resourceExhausted)]
        for (text, code) in cases { for mode in [MathMode.inline, .display] {
            guard case .rejected(let d) = try compile(text, r, mode) else { return XCTFail("Excluded source accepted: " + text) }
            XCTAssertTrue(d.contains { $0.code == code }); XCTAssertFalse(d.flatMap(\.spans).isEmpty)
        }}
    }
}
