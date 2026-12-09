// B-owned source/lowering tests; M's three exact target-contract paths are separate.
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum PrimaryTables {
    static func request(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        _ budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B12.primary.control", revision: 1), text: source, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        _ budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let outcome = try TeXCompiler(registry: registry).compile(request(source, registry, mode, budgets))
        guard case .compiled(let doc) = outcome else { throw ContractError.invalid("Primary source rejected: \(source); \(outcome)") }
        return doc
    }
    static func table(_ doc: ValidatedNotationDocument) throws -> ([[NodeID]], TableIntent) {
        for node in doc.draft.nodes { if case .table(let rows, let intent) = node.kind { return (rows, intent) } }
        throw ContractError.invalid("No actual typed table")
    }
    static func export(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> CoreExportBundle {
        guard case .exported(let bundle) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025) else {
            throw ContractError.invalid("Primary Core failed")
        }
        return bundle
    }
    static func source(_ env: TableEnvironment, _ body: String, preamble: String = "lcr") -> String {
        #"\begin{"# + env.rawValue + "}" + (env.isArray ? "{" + preamble + "}" : "") + body + #"\end{"# + env.rawValue + "}"
    }
}

@Test func primaryTableAllThirteenNamesUseActualSharedShapeAndCore() throws {
    let registry = try RegistrySnapshot.tablesPrimary()
    #expect(try registry.tableSelection().environments == TableEnvironment.primary)
    for env in TableEnvironment.primary {
        for mode in [MathMode.inline, .display] {
            let source = PrimaryTables.source(env, #"a&b\\c&d"#)
            let doc = try PrimaryTables.compile(source, registry, mode), (rows, intent) = try PrimaryTables.table(doc)
            #expect(doc.schemaVersion == 6 && doc.draft.atomContractRevision == TableContract.revision)
            #expect(doc.draft.producer == .compatibilityCompiler(revision: "W13.B.TeX.tables.v1"))
            #expect(intent.environment == env && rows.count == 2 && rows.allSatisfy { $0.count == 2 })
            let align: [TableColumnAlignment] = env.isArray ? [.left, .center] : Array(repeating: env.isCases ? .left : .center, count: 2)
            #expect(intent.columnAlignments == align)
            #expect(Set(rows.flatMap { $0 }).count == 4)
            #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(doc)) == doc)
            for node in doc.draft.nodes { try doc.draft.sources.validate(node.origin) }
            let core = try PrimaryTables.export(doc, registry), xml = try XMLDocument(xmlString: core.markup)
            #expect(core.stylesheetRevision == "W13.B.Core.tables.v1" && core.notation == doc)
            #expect(core.css.isEmpty && core.resourceDependencies.isEmpty)
            #expect(core.diagnostics.contains { $0.code == .fidelityLoss && $0.severity == .warning && $0.featureID == "core-tables" })
            #expect(try xml.nodes(forXPath: "//*[local-name()='mtable']").count == 1)
            #expect(try xml.nodes(forXPath: "//*[local-name()='mtr']").count == 2)
            let cells = try xml.nodes(forXPath: "//*[local-name()='mtd']").map { $0 as! XMLElement }
            #expect(cells.count == 4)
            for (index, cell) in cells.enumerated() {
                #expect(cell.sm02Attribute(forName: "style")?.stringValue == "text-align:" + align[index % 2].rawValue)
                let wrapper = try #require(cell.children?.first as? XMLElement)
                #expect(wrapper.name == "mstyle")
                #expect(wrapper.sm02Attribute(forName: "displaystyle")?.stringValue == (intent.cellStyle == .display ? "true" : "false"))
                #expect(wrapper.sm02Attribute(forName: "scriptlevel")?.stringValue == (intent.cellStyle == .script ? "1" : "0"))
            }
            for attr in ["columnalign", "rowspacing", "columnspacing", "rowlines", "columnlines"] {
                #expect(try xml.nodes(forXPath: "//*[@" + attr + "]").isEmpty)
            }
        }
    }
}

@Test func primaryTableEmptyRaggedAndUnusedPreambleAreNotInventedColumns() throws {
    let registry = try RegistrySnapshot.tablesPrimary()
    let cases: [(String, Int, Int)] = [
        (PrimaryTables.source(.matrix, ""), 0, 0), (PrimaryTables.source(.matrix, "{}"), 1, 1),
        (PrimaryTables.source(.matrix, #"\\"#), 1, 1), (PrimaryTables.source(.matrix, #"a\\"#), 1, 1),
        (PrimaryTables.source(.matrix, #"a\\\\"#), 2, 1), (PrimaryTables.source(.matrix, "&"), 1, 2),
        (PrimaryTables.source(.matrix, #"a&b\\c"#), 2, 2),
        (PrimaryTables.source(.array, "a", preamble: "lcr"), 1, 1), (PrimaryTables.source(.cases, "a"), 1, 1)]
    for (source, height, width) in cases {
        let doc = try PrimaryTables.compile(source, registry), (rows, intent) = try PrimaryTables.table(doc)
        #expect(rows.count == height && rows.allSatisfy { $0.count == width } && intent.columnAlignments.count == width)
        _ = try PrimaryTables.export(doc, registry)
        let padding = doc.draft.nodes.filter { $0.origin.recipeID == TableContract.paddingRecipeID }
        #expect(padding.count == (source.contains(#"a&b\\c"#) ? 1 : 0))
        for node in padding {
            #expect(node.kind == .row([]) && node.origin.expansions.isEmpty && node.origin.spans.allSatisfy { $0.start == $0.end })
        }
    }
}

@Test func primaryTableCellFontStyleAndFenceStateAreLocal() throws {
    let registry = try RegistrySnapshot.tablesPrimary()
    let source = #"\mathrm{\begin{matrix}x&\mathit{x}\end{matrix}x}x"#
    let doc = try PrimaryTables.compile(source, registry)
    let xs = doc.draft.nodes.filter { if case .atom(let t, .identifier, _, _) = $0.kind { t == "x" } else { false } }
        .sorted { $0.origin.spans[0].start < $1.origin.spans[0].start }
    let expected: [MathAlphabet?] = [nil, .textItalic, .roman, nil]
    #expect(xs.map { $0.fontRecipe?.requestedAlphabet } == expected)
    _ = try PrimaryTables.export(doc, registry)
    let styled = try PrimaryTables.compile(PrimaryTables.source(.matrix, #"\scriptstyle x&y"#), registry)
    let (rows, intent) = try PrimaryTables.table(styled)
    let nodes = Dictionary(uniqueKeysWithValues: styled.draft.nodes.map { ($0.id, $0) })
    #expect(intent.cellStyle == .text && nodes[rows[0][0]]?.mathStyle == .script && nodes[rows[0][1]]?.mathStyle == nil)
    let nested = try PrimaryTables.compile(PrimaryTables.source(.pmatrix, #"a&\left[b\middle|c\right]"#), registry)
    let middles = nested.draft.nodes.compactMap(\.delimiterIntent).filter { $0.side == .middle }
    #expect(middles.count == 1)
    #expect(nested.draft.nodes.filter { $0.fenceIntent != nil }.count == 2)
    _ = try PrimaryTables.export(nested, registry)
}

@Test func primaryTableDiagnosticsAndFreshStatePreserveStages() throws {
    let registry = try RegistrySnapshot.tablesPrimary(), compiler = TeXCompiler(registry: registry)
    let baselineRequest = try PrimaryTables.request(PrimaryTables.source(.matrix, "x"), registry)
    guard case .compiled(let baseline) = try compiler.compile(baselineRequest) else { throw ContractError.invalid("Missing baseline") }
    let failures: [(String, Diagnostic.Code, EngineBudgets)] = [
        (#"\begin{matrix}x\end{pmatrix}"#, .invalidSyntax, .init()), (#"\begin{matrix}x"#, .invalidSyntax, .init()),
        (#"\begin{array}{c}a&b\end{array}"#, .invalidSyntax, .init()), (#"\begin{array}c a\end{array}"#, .unsupportedFeature, .init()),
        // E c99 primary admission predates c64's diagnostic refinement. Preserve
        // that context; the two corrected classifications belong to stretch v2.
        (#"\begin{array}a&b\end{array}"#, .unsupportedFeature, .init()), (#"\begin{array}{p{2em}}a\end{array}"#, .invalidSyntax, .init()),
        (#"\begin{array}{}a\end{array}"#, .invalidSyntax, .init()), (#"\begin{array}{x}a\end{array}"#, .invalidSyntax, .init()),
        (#"\begin{array}{|c}a\end{array}"#, .unsupportedFeature, .init()), (#"\begin{cases}a&b&c\end{cases}"#, .unsupportedFeature, .init()),
        (#"\begin{matrix}a\\[2pt]b\end{matrix}"#, .unsupportedFeature, .init()), (#"\begin{matrix}a\cr b\end{matrix}"#, .unsupportedFeature, .init()),
        (#"\begin{matrix}\text{words}\end{matrix}"#, .unsupportedFeature, .init()), (#"\begin{matrix*}[r]a\end{matrix*}"#, .unsupportedFeature, .init()),
        (#"\begin{matrix}\left(a&b\right)\end{matrix}"#, .invalidSyntax, .init()),
        (#"\left(\begin{matrix}a\middle|b\end{matrix}\right)"#, .invalidSyntax, .init()),
        (#"\begin{matrix}x\end{matrix}"#, .resourceExhausted, .init(tokens: 3)),
        (#"\begin{pmatrix}x\end{pmatrix}"#, .resourceExhausted, .init(nodes: 1)),
        (PrimaryTables.source(.matrix, Array(repeating: "x", count: 257).joined(separator: "&")), .resourceExhausted, .init()),
        (PrimaryTables.source(.matrix, String(repeating: #"x\\"#, count: 1025)), .resourceExhausted, .init())]
    for (source, code, budgets) in failures {
        guard case .rejected(let errors) = try compiler.compile(PrimaryTables.request(source, registry, .inline, budgets)) else {
            Issue.record("Expected primary diagnostic: \(source)"); continue
        }
        #expect(errors.map(\.code) == [code])
        #expect(errors.allSatisfy { $0.backend == .source && !$0.spans.isEmpty })
        guard case .compiled(let after) = try compiler.compile(baselineRequest) else { throw ContractError.invalid("State leaked") }
        #expect(try InspectionEncoding.encode(after) == InspectionEncoding.encode(baseline))
    }
    // Raising only caller token/node allowances reaches the fixed cell ceiling;
    // it does not change the TableContract limit or default profiles.
    let wide = Array(repeating: "x", count: 129).joined(separator: "&") + #"\\"#
    let product = PrimaryTables.source(.matrix, String(repeating: wide, count: 129))
    if case .rejected(let errors) = try compiler.compile(PrimaryTables.request(product, registry, .inline, .init(tokens: 50_000, nodes: 20_000))) {
        #expect(errors.map(\.code) == [.resourceExhausted])
    } else { Issue.record("Table product ceiling bypassed") }
}

@Test func primaryTableOldProfilesAndCoreWrapperBoundsRemainExplicit() throws {
    let source = PrimaryTables.source(.pmatrix, "x")
    for registry in [try RegistrySnapshot.firstSlice(), try .greek123(), try .fontsF2Dotless(), try .operatorsAndDelimiters()] {
        guard case .rejected(let errors) = try TeXCompiler(registry: registry).compile(PrimaryTables.request(source, registry)) else {
            Issue.record("Old profile privately activated table source"); continue
        }
        #expect(errors.map(\.code) == [.unsupportedFeature])
    }
    let registry = try RegistrySnapshot.tablesPrimary()
    let plain = PrimaryTables.source(.matrix, "x")
    let doc = try PrimaryTables.compile(plain, registry, .inline, .init(drawOperations: 8))
    let core = try PrimaryTables.export(doc, registry), xml = try XMLDocument(xmlString: core.markup)
    #expect(try xml.nodes(forXPath: "//*").count == 8)
    let next = try PrimaryTables.compile(plain, registry, .inline, .init(drawOperations: 7))
    guard case .failed(let errors) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(next, target: .candidate2025) else {
        Issue.record("Core generated table wrapper/child budget ignored"); return
    }
    #expect(errors.map(\.code) == [.resourceExhausted])
    guard case .unsupported(let mismatch) = try CoreExporter(registry: registry).export(doc, target: .candidate2025) else {
        Issue.record("Legacy Core option silently activated table selection"); return
    }
    #expect(mismatch.map(\.code) == [.resourceMismatch])
}
