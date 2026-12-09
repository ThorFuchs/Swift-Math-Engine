// B-owned source/Core controls. M's three named test files remain M-owned.
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum StretchTables {
    static let stars = ["matrix*", "pmatrix*", "bmatrix*", "Bmatrix*", "vmatrix*", "Vmatrix*"]
    static let names = stars + ["subarray", "aligned", "gathered", "alignedat"]
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent() }
    static func source(_ name: String, _ body: String = "a", _ argument: String = "") -> String {
        #"\begin{"# + name + "}" + argument + body + #"\end{"# + name + "}"
    }
    static func request(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        _ budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B12.stretch", revision: 1), text: source, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        _ budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let engine = MathEngine(compiler: TeXCompiler(registry: registry))
        guard case .completed(.compiled(let document)) = try engine.compile(request(source, registry, mode, budgets)) else {
            throw ContractError.invalid("Stretch facade source rejected: " + source)
        }
        #expect(document.draft.producer == .compatibilityCompiler(revision: "W13.B.TeX.tables.v2"))
        #expect(document.schemaVersion == 6 && document.draft.atomContractRevision == TableContract.revision)
        #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(document)) == document)
        for node in document.draft.nodes { try document.draft.sources.validate(node.origin) }
        return document
    }
    static func table(_ doc: ValidatedNotationDocument) throws -> ([[NodeID]], TableIntent) {
        for node in doc.draft.nodes { if case .table(let rows, let intent) = node.kind { return (rows, intent) } }
        throw ContractError.invalid("Missing stretch table")
    }
    static func export(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> (CoreExportBundle, XMLDocument) {
        let engine = MathEngine(exporter: CoreExporter(registry: registry, middleSpacing: .classlessMiddle))
        guard case .exported(let bundle) = try engine.export(doc) else { throw ContractError.invalid("Stretch facade Core did not export") }
        #expect(bundle.stylesheetRevision == "W13.B.Core.tables.v2" && bundle.notation == doc)
        #expect(bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
        #expect(bundle.diagnostics.contains { $0.featureID == "core-tables" && $0.code == .fidelityLoss && $0.severity == .warning })
        return (bundle, try XMLDocument(xmlString: bundle.markup))
    }
}

@Test func stretchSixStarredFamiliesUseExactOptionalAlignmentAndFences() throws {
    let registry = try RegistrySnapshot.tablesStretch()
    #expect(Set(try registry.tableSelection().environments.map(\.rawValue)) == Set(TableEnvironment.primary.map(\.rawValue) + StretchTables.names))
    for name in StretchTables.stars {
        for (argument, alignment) in [("", TableColumnAlignment.center), (" [ l ] ", .left), ("[c]", .center), ("[r]", .right)] {
            for mode in [MathMode.inline, .display] {
                let doc = try StretchTables.compile(StretchTables.source(name, #"a&b\\c"#, argument), registry, mode)
                let (rows, intent) = try StretchTables.table(doc)
                #expect(intent.environment.rawValue == name && intent.columnAlignments == [alignment, alignment])
                #expect(rows.count == 2 && rows.allSatisfy { $0.count == 2 } && intent.cellStyle == .text)
                #expect(doc.draft.nodes.filter { $0.origin.recipeID == TableContract.paddingRecipeID }.count == 1)
                let (_, xml) = try StretchTables.export(doc, registry)
                let cells = try xml.nodes(forXPath: "//*[local-name()='mtd']").map { $0 as! XMLElement }
                #expect(cells.map(\.stringValue) == ["a", "b", "c", ""])
                #expect(cells.allSatisfy { $0.sm02Attribute(forName: "style")?.stringValue == "text-align:" + alignment.rawValue })
                let endpoints = doc.draft.nodes.filter { $0.delimiterIntent != nil && $0.origin.recipeID == TableContract.fenceRecipeID }
                #expect(endpoints.count == (name == "matrix*" ? 0 : 2))
                for node in endpoints { #expect(node.origin.spans.allSatisfy { $0.start == $0.end }) }
            }
        }
    }
    // Literal l is selected ordinary cell math; bare square brackets are not
    // selected atom spellings, although explicit delimiter functions admit them.
    let unstarred = try StretchTables.compile(StretchTables.source("matrix", "l&a"), registry)
    let (_, intent) = try StretchTables.table(unstarred)
    #expect(intent.columnAlignments == [.center, .center])
    let (_, xml) = try StretchTables.export(unstarred, registry)
    #expect(try xml.nodes(forXPath: "//*[local-name()='mtd']").map(\.stringValue) == ["l", "a"])
    let original = try StretchTables.request(StretchTables.source("matrix", "[l]a"), registry)
    if case .rejected(let diagnostics) = try TeXCompiler(registry: registry).compile(original) {
        #expect(diagnostics.map(\.code) == [.unsupportedFeature] && diagnostics.allSatisfy { $0.backend == .source })
    } else { Issue.record("Ordinary matrix privately consumed an unselected bracket option") }
}

@Test func stretchSubarrayHasOneScriptColumnInsideRealLimits() throws {
    let registry = try RegistrySnapshot.tablesStretch()
    for alignment in ["l", "c"] {
        for mode in [MathMode.inline, .display] {
            let source = #"\sum_{"# + StretchTables.source("subarray", #"i\\j"#, "{" + alignment + "}") + "}^n"
            let doc = try StretchTables.compile(source, registry, mode), (rows, intent) = try StretchTables.table(doc)
            #expect(intent.environment == .subarray && intent.cellStyle == .script && rows.count == 2)
            #expect(intent.columnAlignments == [alignment == "l" ? .left : .center])
            let (_, xml) = try StretchTables.export(doc, registry)
            for cell in try xml.nodes(forXPath: "//*[local-name()='mtd']") {
                let style = try #require(cell.children?.first as? XMLElement)
                #expect(style.sm02Attribute(forName: "displaystyle")?.stringValue == "false")
                #expect(style.sm02Attribute(forName: "scriptlevel")?.stringValue == "1")
            }
        }
    }
    let empty = try StretchTables.compile(StretchTables.source("subarray", "", "{c}"), registry)
    #expect(try StretchTables.table(empty).0.isEmpty)
    _ = try StretchTables.export(empty, registry)
}

@Test func stretchEmbeddedEmptyAndPairCapacityDoNotInventColumns() throws {
    let registry = try RegistrySnapshot.tablesStretch()
    for name in ["aligned", "gathered", "alignedat"] {
        let argument = name == "alignedat" ? "{3}" : ""
        for body in ["", #"a\\"#, #"\\"#] {
            let doc = try StretchTables.compile(StretchTables.source(name, body, argument), registry)
            let (rows, intent) = try StretchTables.table(doc)
            #expect(rows.count == 1 && rows[0].count == 1 && intent.cellStyle == .display)
            #expect(intent.columnAlignments == [name == "gathered" ? .center : .right])
            #expect(intent.alignmentPairs == (name == "alignedat" ? 3 : nil))
            _ = try StretchTables.export(doc, registry)
        }
    }
    for count in ["3", "0003", " 0 3 ", "128"] {
        let doc = try StretchTables.compile(StretchTables.source("alignedat", "a&=b", "{" + count + "}"), registry)
        let (rows, intent) = try StretchTables.table(doc)
        #expect(rows.count == 1 && rows[0].count == 2 && intent.columnAlignments == [.right, .left])
        #expect(intent.alignmentPairs == (count == "128" ? 128 : 3))
        _ = try StretchTables.export(doc, registry)
    }
}

@Test func stretchAlignmentPrefixesAreAtomicOrdinaryAndPreserveBinaryAndRelationEdges() throws {
    let registry = try RegistrySnapshot.tablesStretch(), source = StretchTables.source("aligned", "a&+b&c&=d")
    let doc = try StretchTables.compile(source, registry), (rows, _) = try StretchTables.table(doc)
    let nodes = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
    let anchors = doc.draft.nodes.filter { $0.origin.recipeID == TableContract.alignmentPrefixRecipeID }
    #expect(anchors.count == 4 && Set(anchors.map(\.id)).count == 4)
    let ampersands = Array(source.utf8).enumerated().filter { $0.element == 38 }.map(\.offset)
    for column in [1, 3] {
        guard case .row(let children) = try #require(nodes[rows[0][column]]).kind,
              case .group(let emptyID) = try #require(nodes[children[0]]).kind else {
            throw ContractError.invalid("Alignment prefix is not an atomic group")
        }
        #expect(children.count == 2 && nodes[emptyID]?.kind == .row([]))
        let group = try #require(nodes[children[0]])
        #expect(group.origin.spans.allSatisfy { $0.start == $0.end })
        let at = ampersands[column - 1] + 1
        let expectedOrigin = [try doc.draft.sources.primary.span(at..<at)]
        #expect(group.origin.spans == expectedOrigin && nodes[emptyID]?.origin.spans == expectedOrigin)
        #expect(group.atomClassOverride == nil && group.fontScope == nil && group.glueIntent == nil)
    }
    let (_, xml) = try StretchTables.export(doc, registry)
    let cells = try xml.nodes(forXPath: "//*[local-name()='mtd']")
    #expect(try cells[1].nodes(forXPath: ".//*[local-name()='mo'][text()='+']").first.flatMap { $0 as? XMLElement }?.sm02Attribute(forName: "data-effective-atom-class")?.stringValue == "binary")
    for (column, expected) in [(1, ["4", "4"]), (3, ["5", "5"])] {
        let spaces = try cells[column].nodes(forXPath: ".//*[local-name()='mspace'][@data-tex-mu]").map { ($0 as! XMLElement).sm02Attribute(forName: "data-tex-mu")!.stringValue! }
        #expect(spaces == expected)
    }
    let ragged = try StretchTables.compile(StretchTables.source("aligned", #"a\\b&+c"#), registry)
    #expect(ragged.draft.nodes.filter { $0.origin.recipeID == TableContract.alignmentPrefixRecipeID }.count == 2)
    #expect(ragged.draft.nodes.filter { $0.origin.recipeID == TableContract.paddingRecipeID }.count == 1)
    _ = try StretchTables.export(ragged, registry)
}

@Test func stretchIndependentADiagnosticsAndFixedResourceBoundsRemainPerCall() throws {
    struct Packet: Decodable { struct Record: Decodable { let id: String, source: String, proposedDiagnostic: Diagnostic.Code }; let records: [Record] }
    let registry = try RegistrySnapshot.tablesStretch(), compiler = TeXCompiler(registry: registry)
    let packet = try JSONDecoder().decode(Packet.self, from: Data(contentsOf: StretchTables.root.appendingPathComponent("Specs/A12/diagnostics.expected.json")))
    #expect(packet.records.count == 24)
    let baseline = try StretchTables.request(StretchTables.source("aligned", "a&+b"), registry)
    let original = try InspectionEncoding.encode(compiler.compile(baseline))
    var cases = packet.records.map { ($0.source, $0.proposedDiagnostic, EngineBudgets()) }
    cases += [(StretchTables.source("alignedat", "a", "{0}"), .invalidSyntax, .init()),
        (StretchTables.source("alignedat", "a", "{129}"), .resourceExhausted, .init()),
        (StretchTables.source("gathered", #"a\\b&c"#), .invalidSyntax, .init()),
        (StretchTables.source("subarray", #"a\\b&c"#, "{c}"), .invalidSyntax, .init()),
        (StretchTables.source("aligned", "a&+b"), .resourceExhausted, .init(nodes: 5)),
        (StretchTables.source("aligned", #"\left(a&b\right)"#), .invalidSyntax, .init())]
    for (source, code, budgets) in cases {
        guard case .rejected(let diagnostics) = try compiler.compile(StretchTables.request(source, registry, .inline, budgets)) else {
            Issue.record("Expected actual source diagnostic: \(source)"); continue
        }
        #expect(diagnostics.map(\.code) == [code] && diagnostics.allSatisfy { $0.backend == .source })
        for d in diagnostics { for span in d.spans { try StretchTables.request(source, registry).sources.primary.validate(span) } }
        #expect(try InspectionEncoding.encode(compiler.compile(baseline)) == original)
    }
    let wide = StretchTables.source("alignedat", Array(repeating: "a", count: 256).joined(separator: "&"), "{128}")
    let exact = try StretchTables.compile(wide, registry, .display, .init(nodes: 641))
    #expect(exact.draft.nodes.count == 641)
    _ = try StretchTables.export(exact, registry)
    if case .rejected(let errors) = try compiler.compile(StretchTables.request(wide, registry, .display, .init(nodes: 640))) {
        #expect(errors.map(\.code) == [.resourceExhausted])
    } else { Issue.record("Generated alignment prefix nodes escaped the shared budget") }
}

@Test func stretchSelectionCannotActivatePrimaryOrLegacyContextsAndScopesRestore() throws {
    let primary = try RegistrySnapshot.tablesPrimary(), registry = try RegistrySnapshot.tablesStretch()
    for name in StretchTables.names {
        let argument = name == "subarray" ? "{l}" : name == "alignedat" ? "{1}" : ""
        let input = try StretchTables.request(StretchTables.source(name, "a", argument), primary)
        if case .rejected(let errors) = try TeXCompiler(registry: primary).compile(input) {
            #expect(errors.map(\.code) == [.unsupportedFeature])
        } else { Issue.record("Frozen primary activated \(name)") }
    }
    let source = #"\mathbf{\begin{aligned}x&\mathit{x}\end{aligned}x}x"#
    let doc = try StretchTables.compile(source, registry)
    let xs = doc.draft.nodes.filter { if case .atom(let t, .identifier, _, _) = $0.kind { t == "x" } else { false } }
        .sorted { $0.origin.spans[0].start < $1.origin.spans[0].start }
    let expected: [MathAlphabet?] = [nil, .textItalic, .bold, nil]
    #expect(xs.map { $0.fontRecipe?.requestedAlphabet } == expected)
    _ = try StretchTables.export(doc, registry)
    if case .unsupported(let errors) = try CoreExporter(registry: registry).export(doc, target: .candidate2025) {
        #expect(errors.map(\.code) == [.resourceMismatch])
    } else { Issue.record("Default legacy Core privately activated stretch") }
    if case .unsupported(let errors) = try CoreExporter(registry: primary, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025) {
        #expect(errors.map(\.code) == [.resourceMismatch])
    } else { Issue.record("Primary Core accepted a foreign stretch identity") }
}

@Test func stretchChangesConserveAllFortyEightOriginalPrimaryBundlesExactly() throws {
    struct Packet: Decodable { struct Row: Decodable { let request: CompileRequest, coreOutcome: CoreExportOutcome }; let rows: [Row] }
    let file = StretchTables.root.appendingPathComponent("Research/MathML/M02/Evidence/E13-joined-primary-frameworks/tables-primary/outcomes.json")
    let packet = try JSONDecoder().decode(Packet.self, from: Data(contentsOf: file))
    #expect(packet.rows.count == 48)
    let registry = try RegistrySnapshot.tablesPrimary(), compiler = TeXCompiler(registry: registry)
    let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
    for row in packet.rows {
        guard case .exported(let expected) = row.coreOutcome,
              case .compiled(let actual) = try compiler.compile(row.request) else { throw ContractError.invalid("Frozen primary control unavailable") }
        #expect(actual == expected.notation)
        #expect(try InspectionEncoding.encode(exporter.export(actual, target: .candidate2025)) == InspectionEncoding.encode(row.coreOutcome))
    }
}
