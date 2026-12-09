import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private struct M02TableControl: Decodable {
    let id: String
    let sourceRef: String?
    let environment: String
    let expectedCells: [[String]]
    let expectedAlignments: [String]
    let expectedStyle: String
    var probeSource: String? = nil
}
private struct M02TableControls: Decodable { let controls: [M02TableControl] }
private struct M02TableSeeds: Decodable {
    struct Seed: Decodable { let id: String; let source: String }
    let cases: [Seed]
}

@Suite(.serialized)
struct M02TableCoreTargetContractTests {
    private var repo: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
    private func coreParts(_ outcome: CoreExportOutcome) -> (CoreExportBundle?, String) {
        switch outcome {
        case .exported(let bundle): return (bundle, "exported")
        case .unsupported: return (nil, "unsupported")
        case .failed: return (nil, "failed")
        case .unavailable: return (nil, "unavailable")
        }
    }
    private func probe(_ id: String, _ body: String, _ cells: [[String]],
                       environment: String = "matrix", alignments: [String]? = nil,
                       style: String = "text", whole: String? = nil) -> M02TableControl {
        .init(id: id, sourceRef: nil, environment: environment, expectedCells: cells,
              expectedAlignments: alignments ?? Array(repeating: "center", count: cells.first?.count ?? 0),
              expectedStyle: style, probeSource: whole ?? "\\begin{\(environment)}\(body)\\end{\(environment)}")
    }
    private func validate(_ bundle: CoreExportBundle, _ control: M02TableControl) throws {
        let doc = bundle.notation, xml = try M02XML.validate(bundle, tables: true)
        try m02Require(doc.schemaVersion == 6 && doc.draft.atomContractRevision == "W13.TABLE.v1"
            && doc.draft.registry.revision == "E13.tables-primary.v1"
            && doc.draft.registry.digest.hex == "ca4eaeab075c62b1052d489846687b00875001950a54b4f6b81d5b4a7c6d6095", "Exact table context")
        try m02Require(bundle.stylesheetRevision == "W13.B.Core.tables.v1", "Distinct table producer")
        try m02Require(doc.draft.producer == .compatibilityCompiler(revision: "W13.B.TeX.tables.v1"), "Exact table source producer")
        try m02Require(bundle.diagnostics.contains {
            $0.code == .fidelityLoss && $0.severity == .warning && $0.backend == .core && $0.featureID == "core-tables"
        }, "Explicit table geometry/browser fidelity warning")
        let tables = doc.draft.nodes.filter { if case .table = $0.kind { true } else { false } }
        try m02Require(tables.count == (control.id == "probe:nested" ? 2 : 1), "Independent table count")
        let emittedTables = xml.nodes("mtable")
        try m02Require(emittedTables.count == tables.count, "Every typed table is emitted as mtable")
        for table in tables {
            try m02Require(emittedTables.filter { $0.attributes["data-node"] == String(table.id.rawValue) }.count == 1,
                "Each emitted table binds one unique typed ID")
        }
        let ordered = tables.sorted {
            $0.origin.spans.reduce(0) { $0 + $1.end - $1.start } > $1.origin.spans.reduce(0) { $0 + $1.end - $1.start }
        }
        guard let outer = ordered.first, case .table(let rows, let intent) = outer.kind,
              let emitted = xml.nodes("mtable").first(where: { $0.attributes["data-node"] == String(outer.id.rawValue) }) else {
            throw M02RuleError(description: "Missing logical outer table")
        }
        try m02Require(intent.environment.rawValue == control.environment
            && intent.columnAlignments.map(\.rawValue) == control.expectedAlignments, "Independent environment/alignment")
        try m02Require(rows.count == control.expectedCells.count && emitted.children.count == rows.count, "Exact retained row count")
        let byID = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
        let expectedDisplay = control.expectedStyle == "display" ? "true" : "false"
        let expectedLevel = control.expectedStyle == "script" ? "1" : "0"
        for (r, row) in rows.enumerated() {
            let tr = emitted.children[r]
            try m02Require(tr.name == "mtr" && tr.children.count == control.expectedCells[r].count
                && row.count == control.expectedCells[r].count, "Exact row width/order")
            for (c, cellID) in row.enumerated() {
                let td = tr.children[c]
                try m02Require(td.name == "mtd" && td.attributes == ["style": "text-align:" + control.expectedAlignments[c]], "Exact finite alignment attribute")
                try m02Require(td.content.utf8.elementsEqual(control.expectedCells[r][c].utf8), "Independent cell content/order")
                try m02Require(td.children.count == 1 && td.children[0].name == "mstyle"
                    && td.children[0].attributes == ["displaystyle": expectedDisplay, "scriptlevel": expectedLevel], "Explicit forced cell style")
                try m02Require(td.children[0].children.count == 1
                    && td.children[0].children[0].attributes["data-node"] == String(cellID.rawValue), "Each cell keeps its rooted identity")
                guard let cell = byID[cellID] else { throw M02RuleError(description: "Missing cell root") }
                try doc.draft.sources.validate(cell.origin)
            }
        }
        if control.id == "probe:nested" {
            let inner = ordered[1]
            guard case .table(let innerRows, let innerIntent) = inner.kind,
                  let innerXML = emittedTables.first(where: { $0.attributes["data-node"] == String(inner.id.rawValue) }) else {
                throw M02RuleError(description: "Missing independently bound inner table")
            }
            let expected = [["b", "c"], ["d", "e"]]
            try m02Require(innerIntent.environment == .matrix && innerIntent.columnAlignments == [.center, .center]
                && innerRows.count == 2 && innerXML.children.count == 2, "Independent inner matrix shape/alignment")
            for r in 0..<2 {
                let tr = innerXML.children[r]
                try m02Require(tr.children.count == 2 && innerRows[r].count == 2, "Inner two-column rows")
                for c in 0..<2 {
                    let td = tr.children[c]
                    try m02Require(td.content == expected[r][c] && td.attributes == ["style": "text-align:center"], "Independent inner cell/order/alignment")
                    try m02Require(td.children.count == 1 && td.children[0].name == "mstyle"
                        && td.children[0].attributes == ["displaystyle": "false", "scriptlevel": "0"], "Inner forced text style")
                    try m02Require(td.children[0].children.count == 1
                        && td.children[0].children[0].attributes["data-node"] == String(innerRows[r][c].rawValue), "Inner rooted cell identities")
                }
            }
            try m02Require(emitted.nodes("mtable").contains { $0 === innerXML }, "Inner table remains inside outer cell")
        }
        let padding = doc.draft.nodes.filter { $0.origin.recipeID == "W13.table.padding.v1" }
        try m02Require(padding.count == (control.id == "probe:ragged" ? 1 : 0), "Generated padding count")
        for cell in padding {
            guard case .row(let children) = cell.kind else { throw M02RuleError(description: "Padding must be a row") }
            try m02Require(children.isEmpty && cell.origin.expansions.isEmpty
                && cell.origin.spans.count == 1 && cell.origin.spans[0].start == cell.origin.spans[0].end, "Zero-width generated padding provenance")
            try m02Require(cell.origin.spans[0].start == #"\begin{matrix}a"#.utf8.count, "Padding anchors to exact first row end")
        }
        for node in doc.draft.nodes where node.delimiterIntent != nil && node.origin.recipeID == "W13.table.fence.v1" {
            try m02Require(node.origin.spans.count == 1 && node.origin.spans[0].start == node.origin.spans[0].end,
                "Generated table endpoint is not authored glyph bytes")
        }
        let endpoints: [String: [String]] = ["pmatrix": ["(", ")"], "bmatrix": ["[", "]"], "Bmatrix": ["{", "}"],
            "vmatrix": ["\u{2223}", "\u{2223}"], "Vmatrix": ["∥", "∥"], "cases": ["{", ""], "dcases": ["{", ""], "rcases": ["", "}"], "drcases": ["", "}"]]
        if let expected = endpoints[control.environment] {
            let generated = doc.draft.nodes.filter { $0.delimiterIntent != nil && $0.origin.recipeID == "W13.table.fence.v1" }
            let logical = try [DelimiterSide.left, .right].map { side -> String in
                guard let endpoint = generated.first(where: { $0.delimiterIntent?.side == side }),
                      let element = xml.all.first(where: { $0.attributes["data-node"] == String(endpoint.id.rawValue) }) else {
                    throw M02RuleError(description: "Missing generated endpoint")
                }
                if expected[side == .left ? 0 : 1].isEmpty {
                    try m02Require(element.name == "mspace" && element.attributes["width"] == "0.12em"
                        && element.attributes["data-null-policy"] == "texNullSpace", "Generated cases null retains auto-null space")
                }
                return element.content
            }
            try m02Require(logical == expected, "Independent enclosing fence spelling/order")
            let left = generated.first { $0.delimiterIntent?.side == .left }!
            let right = generated.first { $0.delimiterIntent?.side == .right }!
            try m02Require(left.origin.spans[0].start == 0
                && right.origin.spans[0].start == doc.draft.sources.primary.text.utf8.count, "Endpoint begin/end boundaries")
        }
        if control.id == "probe:font-reset" {
            let outsideZ = xml.nodes("mi").filter { $0.text == "\u{1D433}" }
            try m02Require(outsideZ.count == 1 && xml.nodes("mi").last === outsideZ[0]
                && !emitted.all.contains { $0 === outsideZ[0] }, "Outer bold z restored after table")
        }
        if control.id == "probe:inner-fence" {
            var ids: Set<NodeID> = [], stack = [rows[0][0]]
            while let id = stack.popLast(), let node = byID[id] {
                ids.insert(id); stack.append(contentsOf: node.kind.children)
            }
            for id in ids {
                if let marker = byID[id]?.delimiterIntent, case .automatic(let owner, _) = marker.size {
                    try m02Require(ids.contains(owner) && byID[owner]?.fenceIntent != nil, "Inner fence owner stays in its cell")
                }
            }
            try m02Require(M02XML.mu(emitted).reduce(0, +) == 0, "Table cell inherits explicit classless middle")
        }
        if control.id == "probe:cell-local-style" {
            func levels(_ node: M02XMLNode, _ inherited: String) -> [(String, String)] {
                let level = node.attributes["scriptlevel"] ?? inherited
                if M02XML.tokenNames.contains(node.name) { return [(node.text, level)] }
                return node.children.flatMap { levels($0, level) }
            }
            let left = levels(emitted.children[0].children[0], "0"), right = levels(emitted.children[0].children[1], "0")
            try m02Require(left.count == 1 && left[0].0 == "a" && left[0].1 == "1"
                && right.count == 1 && right[0].0 == "b" && right[0].1 == "0", "Cell declaration does not leak")
        }
    }

    @Test func primaryEnvironmentsAndShapeProbes() throws {
        let data = try Data(contentsOf: repo.appendingPathComponent("Research/MathML/M02/TABLE_PRIMARY_CONTROLS.json"))
        var controls = try JSONDecoder().decode(M02TableControls.self, from: data).controls
        let primary: Set<String> = ["matrix", "pmatrix", "bmatrix", "Bmatrix", "vmatrix", "Vmatrix", "smallmatrix",
            "array", "darray", "cases", "dcases", "rcases", "drcases"]
        try m02Require(controls.count == 13 && Set(controls.map(\.environment)) == primary, "Exact13 primary names")
        controls += [
            probe("probe:ragged", #"a\\b&c"#, [["a", ""], ["b", "c"]]),
            probe("probe:trailing", #"a\\"#, [["a"]]),
            probe("probe:explicit-empty", "{}", [[""]]),
            probe("probe:empty", "", []),
            probe("probe:empty-pair", "&", [["", ""]]),
            probe("probe:prior-empty-row", #"\\a"#, [[""], ["a"]]),
            probe("probe:all-alignments", "{lcr}a&b&c", [["a", "b", "c"]], environment: "array", alignments: ["left", "center", "right"]),
            probe("probe:nested", #"a&\begin{matrix}b&c\\d&e\end{matrix}\\f&g"#, [["a", "bcde"], ["f", "g"]]),
            probe("probe:inner-fence", #"\left(a\middle|b\right)&c"#, [["(a\u{2223}b)", "c"]]),
            probe("probe:font-reset", "", [["a", "\u{1D41B}"], ["c", "d"]], whole: #"\mathbf{\begin{matrix}a&\mathbf{b}\\c&d\end{matrix}z}"#),
            probe("probe:cell-local-style", #"\scriptstyle a&b"#, [["a", "b"]])
        ]
        let seeds = try JSONDecoder().decode(M02TableSeeds.self,
            from: Data(contentsOf: repo.appendingPathComponent("Launch/W13/common/TABLE_SEEDS.json")))
        let byID = Dictionary(uniqueKeysWithValues: seeds.cases.map { ($0.id, $0.source) })
        let registry = try RegistrySnapshot.tablesPrimary(), compiler = TeXCompiler(registry: registry)
        let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
        var ledger = try M02Ledger("tables-primary")
        for control in controls {
            guard let source = control.probeSource ?? byID[control.id] else { throw M02RuleError(description: "Missing named seed") }
            for mode in [MathMode.inline, .display] {
                let request = try CompileRequest(sources: .init(primary: .init(
                    key: .init(documentID: "M02.tables." + control.id + "." + mode.rawValue, revision: 1), text: source, profile: .katex019)),
                    registry: registry.identity, mode: mode)
                let outcome = try compiler.compile(request)
                guard case .compiled(let doc) = outcome else {
                    try ledger.record(id: control.id, mode: mode.rawValue,
                        observation: ["sourceRequests": 1, "coreRequests": 0, "request": try m02JSON(request), "sourceOutcome": try m02JSON(outcome)],
                        document: nil, bundle: nil) { throw M02RuleError(description: "Expected primary source acceptance") }
                    continue
                }
                let core = try exporter.export(doc, target: .candidate2025)
                let (bundle, state) = coreParts(core)
                try ledger.record(id: control.id, mode: mode.rawValue,
                    observation: ["sourceRequests": 1, "coreRequests": 1, "source": "compiled", "request": try m02JSON(request),
                        "core": state, "coreOutcome": try m02JSON(core)], document: doc, bundle: bundle) {
                    guard let bundle else { throw M02RuleError(description: "Expected logical table export") }
                    try validate(bundle, control)
                }
            }
        }
        try m02Require(ledger.rows.count == 48, "24 named definitions in both modes")
        for failure in ledger.failures { Issue.record("\(failure)") }
    }

    @Test func finiteTableStyleCheckerControls() throws {
        let open = #"<math xmlns="http://www.w3.org/1998/Math/MathML"><semantics><mtable><mtr><mtd style=""#
        let end = #""><mstyle displaystyle="false" scriptlevel="0"><mi>x</mi></mstyle></mtd></mtr></mtable><annotation encoding="application/x-tex">x</annotation></semantics></math>"#
        var ledger = try M02Ledger("table-checker")
        for style in ["text-align:left", "text-align:center", "text-align:right", "text-align:justify", "text-align:left;color:red", "background:url(https://example.invalid/x)"] {
            try ledger.record(id: "style-" + String(ledger.rows.count), mode: "checkerOnly",
                observation: ["sourceRequests": 0, "coreRequests": 0, "style": style], document: nil, bundle: nil) {
                var accepted = false
                do { try M02XML.validate(M02XML.parse(open + style + end), tables: true); accepted = true } catch { }
                try m02Require(accepted == ["text-align:left", "text-align:center", "text-align:right"].contains(style), "Finite style checker decision")
                var baseAccepted = false
                do { try M02XML.validate(M02XML.parse(open + style + end)); baseAccepted = true } catch { }
                try m02Require(!baseAccepted, "Frozen base checker still excludes tables/style")
            }
        }
        let envelope = #"<math xmlns="http://www.w3.org/1998/Math/MathML"><semantics><mrow>"#
        let annotation = #"</mrow><annotation encoding="application/x-tex">x</annotation></semantics></math>"#
        let cell = #"<mtd style="text-align:center"><mstyle displaystyle="false" scriptlevel="0"><mi>x</mi></mstyle></mtd>"#
        for (id, body) in [("orphan-row", "<mtr>" + cell + "</mtr>"), ("orphan-cell", cell)] {
            let markup = envelope + body + annotation
            try ledger.record(id: id, mode: "checkerOnly",
                observation: ["sourceRequests": 0, "coreRequests": 0, "controlMarkup": markup], document: nil, bundle: nil) {
                for tableMode in [false, true] {
                    var rejected = false
                    do { try M02XML.validate(M02XML.parse(markup), tables: tableMode) } catch { rejected = true }
                    try m02Require(rejected, "Orphan table wrapper rejected in both policies")
                }
            }
        }
        try m02Require(ledger.rows.count == 8, "Six finite-style and two orphan checker controls")
        for failure in ledger.failures { Issue.record("\(failure)") }
    }

    @Test func newTableRegistryDoesNotSilentlyEnableLegacyCore() throws {
        let registry = try RegistrySnapshot.tablesPrimary(), compiler = TeXCompiler(registry: registry)
        var ledger = try M02Ledger("table-policy-guards")
        for mode in [MathMode.inline, .display] {
            let request = try CompileRequest(sources: .init(primary: .init(
                key: .init(documentID: "M02.table-policy." + mode.rawValue, revision: 1),
                text: #"\begin{matrix}a\end{matrix}"#, profile: .katex019)), registry: registry.identity, mode: mode)
            guard case .compiled(let doc) = try compiler.compile(request) else { throw M02RuleError(description: "Table guard source failed") }
            let outcome = try CoreExporter(registry: registry).export(doc, target: .candidate2025)
            let (bundle, state) = coreParts(outcome)
            try ledger.record(id: "explicit-classless-required", mode: mode.rawValue,
                observation: ["sourceRequests": 1, "coreRequests": 1, "source": "compiled", "core": state,
                    "request": try m02JSON(request), "coreOutcome": try m02JSON(outcome)], document: doc, bundle: bundle) {
                guard case .unsupported(let errors) = outcome else { throw M02RuleError(description: "Legacy table Core must not export") }
                try m02Require(errors.count == 1 && errors[0].code == .resourceMismatch
                    && errors[0].backend == .core && errors[0].spans.isEmpty, "Exact table policy error, no partial bundle")
            }
        }
        for failure in ledger.failures { Issue.record("\(failure)") }
    }
}

// T2 uses a distinct registry/producer and separately counted evidence lanes.
// The primary test functions above remain the exact accepted source prefix.
private struct M02T2Table: Decodable {
    let environment: String
    let cells: [[String]]
    let alignments: [String]
    let style: String
    let alignmentPairs: Int?
}
private struct M02T2Control: Decodable {
    let id: String
    let sourceRef: String?
    let source: String?
    let tables: [M02T2Table]
    let prefixAnchors: [Int]?
    let paddingCount: Int?
}
private struct M02T2Controls: Decodable { let controls: [M02T2Control] }

extension M02TableCoreTargetContractTests {
    private func t2Seeds() throws -> [String: String] {
        let data = try Data(contentsOf: repo.appendingPathComponent("Launch/W13/common/TABLE_SEEDS.json"))
        let seeds = try JSONDecoder().decode(M02TableSeeds.self, from: data)
        return Dictionary(uniqueKeysWithValues: seeds.cases.map { ($0.id, $0.source) })
    }
    private func t2Source(_ text: String, id: String, mode: MathMode, registry: RegistrySnapshot) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: id, revision: 1), text: text, profile: .katex019)),
                  registry: registry.identity, mode: mode)
    }
    private func t2SamePresentation(_ lhs: M02XMLNode, _ rhs: M02XMLNode) -> Bool {
        lhs.name == rhs.name && lhs.attributes == rhs.attributes && lhs.text.utf8.elementsEqual(rhs.text.utf8)
            && lhs.children.count == rhs.children.count && zip(lhs.children, rhs.children).allSatisfy { pair in t2SamePresentation(pair.0, pair.1) }
    }
    private func t2Validate(_ bundle: CoreExportBundle, control: M02T2Control) throws -> M02XMLNode {
        let doc = bundle.notation, xml = try M02XML.validate(bundle, tables: true)
        try m02Require(doc.schemaVersion == 6 && doc.draft.atomContractRevision == "W13.TABLE.v1"
            && doc.draft.registry.revision == "E13.tables-stretch.v1"
            && doc.draft.registry.digest.hex == "76e19710ba23b5d9679bc77415f4763b2cd603e1b2815376a5a58fd72ea2dbb4", "Exact T2 context")
        try m02Require(doc.draft.producer == .compatibilityCompiler(revision: "W13.B.TeX.tables.v2")
            && bundle.stylesheetRevision == "W13.B.Core.tables.v2", "Distinct T2 source/Core producers")
        try m02Require(bundle.diagnostics.contains { $0.code == .fidelityLoss && $0.severity == .warning && $0.backend == .core },
            "T2 logical table fidelity warning")
        try m02Require(TableContract.alignmentPrefixRecipeID == "W13.table.alignment-prefix.v1", "Exact shared prefix contract")
        let nodes = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
        let tables = doc.draft.nodes.filter { if case .table = $0.kind { true } else { false } }
        let emitted = xml.nodes("mtable")
        try m02Require(tables.count == control.tables.count && emitted.count == control.tables.count, "Every expected table is an mtable")
        var tableXML: [String: M02XMLNode] = [:]
        var prefixAnchors: [Int] = []
        for expected in control.tables {
            let candidates = tables.filter { if case .table(_, let intent) = $0.kind { intent.environment.rawValue == expected.environment } else { false } }
            try m02Require(candidates.count == 1, "Unique independently named table environment")
            let table = candidates[0]
            guard case .table(let rows, let intent) = table.kind else { throw M02RuleError(description: "Missing T2 table") }
            let matches = emitted.filter { $0.attributes["data-node"] == String(table.id.rawValue) }
            try m02Require(matches.count == 1, "Unique T2 typed/emitted table identity")
            let element = matches[0]; tableXML[expected.environment] = element
            try m02Require(intent.columnAlignments.map(\.rawValue) == expected.alignments && intent.alignmentPairs == expected.alignmentPairs,
                "Independent T2 alignment and explicit pair capacity")
            try m02Require(rows.count == expected.cells.count && element.children.count == expected.cells.count, "Independent T2 retained row count")
            let display = expected.style == "display" ? "true" : "false", level = expected.style == "script" ? "1" : "0"
            for (r, row) in rows.enumerated() {
                let tr = element.children[r]
                try m02Require(tr.children.count == expected.cells[r].count && row.count == expected.cells[r].count, "T2 effective width, no unused capacity columns")
                for (c, rootID) in row.enumerated() {
                    let td = tr.children[c]
                    try m02Require(td.attributes == ["style": "text-align:" + expected.alignments[c]]
                        && td.content.utf8.elementsEqual(expected.cells[r][c].utf8), "Independent T2 cell content/order/alignment")
                    try m02Require(td.children.count == 1 && td.children[0].name == "mstyle"
                        && td.children[0].attributes == ["displaystyle": display, "scriptlevel": level], "T2 forced cell style")
                    try m02Require(td.children[0].children.count == 1
                        && td.children[0].children[0].attributes["data-node"] == String(rootID.rawValue), "T2 cell root retained")
                    guard let root = nodes[rootID] else { throw M02RuleError(description: "Missing T2 cell root") }
                    var own: [NotationNode] = [], stack = [rootID]
                    while let id = stack.popLast(), let node = nodes[id] {
                        own.append(node)
                        if case .table = node.kind { continue }
                        stack.append(contentsOf: node.kind.children)
                    }
                    let prefixes = own.filter { node in
                        if case .group = node.kind { return node.origin.recipeID == "W13.table.alignment-prefix.v1" }
                        return false
                    }
                    let authoredSecond = ["aligned", "alignedat"].contains(expected.environment) && !c.isMultiple(of: 2)
                        && root.origin.recipeID != "W13.table.padding.v1"
                    try m02Require(prefixes.count == (authoredSecond ? 1 : 0), "One actual ordinary prefix per second authored cell only")
                    for prefix in prefixes {
                        guard case .group(let emptyID) = prefix.kind, let empty = nodes[emptyID], case .row(let children) = empty.kind else {
                            throw M02RuleError(description: "Prefix must be ordinary group of an empty row")
                        }
                        try m02Require(children.isEmpty && prefix.atomClassOverride == nil && prefix.glueIntent == nil
                            && prefix.fontScope == nil && prefix.mathStyle == nil && prefix.operatorIntent == nil,
                            "No private class/glue surrogate for alignment prefix")
                        try m02Require(prefix.origin.spans.count == 1 && prefix.origin.spans[0].start == prefix.origin.spans[0].end
                            && prefix.origin.expansions.isEmpty, "Zero-width original alignment-prefix provenance")
                        try m02Require(empty.origin.spans == prefix.origin.spans && empty.origin.expansions.isEmpty,
                            "Generated empty prefix row has the same zero-width original cell anchor")
                        try doc.draft.sources.validate(prefix.origin)
                        prefixAnchors.append(prefix.origin.spans[0].start)
                    }
                    if control.id == "probe:t2-binary-aligned" || control.id == "probe:t2-binary-alignedat"
                        || control.id == "probe:t2-cell-style" || control.id == "probe:t2-ragged-aligned" {
                        if authoredSecond && expected.cells[r][c].hasPrefix("+") {
                            try m02Require(M02XML.mu(td) == [4, 4]
                                && td.nodes("mo").first(where: { $0.text == "+" })?.attributes["data-effective-atom-class"] == "binary",
                                "Independent empty-ordinary prefix retains leading binary and4/4mu")
                        }
                    }
                    if expected.environment == "subarray" { try m02Require(M02XML.mu(td).isEmpty, "Script subarray has no implicit class glue") }
                }
            }
        }
        if let anchors = control.prefixAnchors { try m02Require(prefixAnchors.sorted() == anchors.sorted(), "Exact independently specified cell-start byte offsets") }
        let padding = doc.draft.nodes.filter { $0.origin.recipeID == "W13.table.padding.v1" }
        try m02Require(padding.count == (control.paddingCount ?? 0), "T2 exact generated padding count")
        for node in padding {
            guard case .row(let children) = node.kind else { throw M02RuleError(description: "Padding remains an empty row") }
            try m02Require(children.isEmpty && node.origin.expansions.isEmpty && node.origin.spans.count == 1
                && node.origin.spans[0].start == node.origin.spans[0].end, "T2 strict zero-width padding")
            if control.id == "probe:t2-ragged-aligned" {
                try m02Require(node.origin.spans[0].start == #"\begin{aligned}a"#.utf8.count, "T2 padding anchors to exact row end")
            }
        }
        let fences: [String: [String]] = ["pmatrix": ["(", ")"], "bmatrix": ["[", "]"], "Bmatrix": ["{", "}"],
            "vmatrix": ["\u{2223}", "\u{2223}"], "Vmatrix": ["\u{2225}", "\u{2225}"],
            "cases": ["{", ""], "dcases": ["{", ""], "rcases": ["", "}"], "drcases": ["", "}"]]
        for expected in control.tables {
            let family = expected.environment.hasSuffix("*") ? String(expected.environment.dropLast()) : expected.environment
            guard let characters = fences[family] else { continue }
            let generated = doc.draft.nodes.filter { $0.delimiterIntent != nil && $0.origin.recipeID == "W13.table.fence.v1" }
            for (index, side) in [DelimiterSide.left, .right].enumerated() {
                guard let node = generated.first(where: { $0.delimiterIntent?.side == side }),
                      let token = xml.all.first(where: { $0.attributes["data-node"] == String(node.id.rawValue) }) else {
                    throw M02RuleError(description: "Missing T2 logical fence")
                }
                try m02Require(token.content == characters[index], "Independent logical T2 fence spelling")
                if characters[index].isEmpty {
                    try m02Require(token.name == "mspace" && token.attributes["width"] == "0.12em"
                        && token.attributes["data-null-policy"] == "texNullSpace", "New context conserves cases auto-null policy")
                }
                let expectedOffset = control.id == "probe:t2-font-reset"
                    ? (side == .left ? #"\mathbf{"#.utf8.count : doc.draft.sources.primary.text.utf8.count - 2)
                    : (side == .left ? 0 : doc.draft.sources.primary.text.utf8.count)
                try m02Require(node.origin.spans.count == 1 && node.origin.spans[0].start == expectedOffset
                    && node.origin.spans[0].end == expectedOffset, "T2 generated fence exact boundary provenance")
            }
        }
        if control.id == "probe:t2-nested" {
            guard let outer = tableXML["aligned"], let inner = tableXML["subarray"] else { throw M02RuleError(description: "Nested T2 tables absent") }
            try m02Require(outer.children[0].children[0].nodes("mtable").contains { $0 === inner }, "Independent nested table stays in exact outer cell")
        }
        if control.id == "probe:t2-font-reset" {
            let zs = xml.nodes("mi").filter { $0.text == "\u{1D433}" }
            try m02Require(zs.count == 1 && xml.nodes("mi").last === zs[0]
                && !emitted.flatMap(\.all).contains { $0 === zs[0] }, "T2 outer bold z restored")
        }
        if control.id == "probe:t2-cell-style" {
            func levels(_ node: M02XMLNode, _ inherited: String) -> [(String, String)] {
                let level = node.attributes["scriptlevel"] ?? inherited
                if M02XML.tokenNames.contains(node.name) { return [(node.text, level)] }
                return node.children.flatMap { levels($0, level) }
            }
            let table = tableXML["aligned"]!, left = levels(table.children[0].children[0], "0"), right = levels(table.children[0].children[1], "0")
            try m02Require(left.contains { $0.0 == "a" && $0.1 == "1" }
                && right.contains { $0.0 == "b" && $0.1 == "0" }, "T2 local style does not leak across cells")
        }
        if control.id.hasSuffix("-tall") || ["T2-aligned-03", "T2-gathered-03", "T2-alignedat-03"].contains(control.id) {
            try m02Require(xml.nodes("mfrac").count == 1 && xml.first("mfrac").children.map(\.content) == ["a", "b"], "T2 fraction tag and numerator/denominator order")
        }
        if control.id.hasSuffix("-tall") || control.id == "T2-gathered-04" {
            try m02Require(try xml.first("msup").children.map(\.content) == ["x", "2"]
                && xml.first("msub").children.map(\.content) == ["y", "1"], "T2 script base/index order")
        }
        return xml
    }

    @Test func t2StretchLogicalTablesAndAuthoredPrefixes() throws {
        let data = try Data(contentsOf: repo.appendingPathComponent("Research/MathML/M02/T2/CONTROLS.json"))
        let controls = try JSONDecoder().decode(M02T2Controls.self, from: data).controls, seeds = try t2Seeds()
        try m02Require(controls.count == 72, "52 frozen seeds plus20 separate T2 probes")
        let names: Set<String> = ["matrix*", "pmatrix*", "bmatrix*", "Bmatrix*", "vmatrix*", "Vmatrix*", "subarray", "aligned", "gathered", "alignedat"]
        try m02Require(Set(controls.flatMap { $0.tables.map(\.environment) }) == names, "All10 exact stretch names")
        let registry = try RegistrySnapshot.tablesStretch(), compiler = TeXCompiler(registry: registry)
        let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
        var ledger = try M02Ledger("t2-stretch")
        for control in controls {
            guard let source = control.source ?? control.sourceRef.flatMap({ seeds[$0] }) else { throw M02RuleError(description: "Missing T2 named source") }
            for mode in [MathMode.inline, .display] {
                let request = try t2Source(source, id: "M02.T2." + control.id + "." + mode.rawValue, mode: mode, registry: registry)
                let compiled = try compiler.compile(request)
                guard case .compiled(let doc) = compiled else {
                    try ledger.record(id: control.id, mode: mode.rawValue,
                        observation: ["sourceRequests": 1, "coreRequests": 0, "sourceOutcome": try m02JSON(compiled), "request": try m02JSON(request)], document: nil, bundle: nil) {
                        throw M02RuleError(description: "Expected T2 source acceptance")
                    }
                    continue
                }
                let outcome = try exporter.export(doc, target: .candidate2025), (bundle, state) = coreParts(outcome)
                try ledger.record(id: control.id, mode: mode.rawValue,
                    observation: ["sourceRequests": 1, "coreRequests": 1, "source": "compiled", "core": state,
                        "coreOutcome": try m02JSON(outcome), "request": try m02JSON(request)], document: doc, bundle: bundle) {
                    guard let bundle else { throw M02RuleError(description: "Expected T2 logical export") }
                    _ = try t2Validate(bundle, control: control)
                }
            }
        }
        try m02Require(ledger.rows.count == 144, "Exactly144 T2 positive source/Core stage rows")
        for failure in ledger.failures { Issue.record("\(failure)") }
    }

    @Test func t2ConservesPrimaryPresentationAndSelection() throws {
        let controls = try JSONDecoder().decode(M02TableControls.self,
            from: Data(contentsOf: repo.appendingPathComponent("Research/MathML/M02/TABLE_PRIMARY_CONTROLS.json"))).controls
        let primary = try RegistrySnapshot.tablesPrimary(), stretch = try RegistrySnapshot.tablesStretch(), seeds = try t2Seeds()
        try m02Require(m02SHA(RegistrySnapshot.tablesPrimaryManifestData()) == "ca4eaeab075c62b1052d489846687b00875001950a54b4f6b81d5b4a7c6d6095", "Primary manifest remains byte-frozen")
        var ledger = try M02Ledger("t2-primary-conservation")
        for control in controls {
            guard let source = seeds[control.id] else { throw M02RuleError(description: "Missing original primary seed") }
            for mode in [MathMode.inline, .display] {
                var oldDoc: ValidatedNotationDocument?, oldXML: M02XMLNode?
                for (label, registry) in [("primary", primary), ("stretch", stretch)] {
                    let request = try t2Source(source, id: "M02.T2.conserve." + control.id + "." + mode.rawValue, mode: mode, registry: registry)
                    let compiled = try TeXCompiler(registry: registry).compile(request)
                    guard case .compiled(let doc) = compiled else {
                        try ledger.record(id: control.id + "-" + label, mode: mode.rawValue,
                            observation: ["sourceRequests": 1, "coreRequests": 0, "sourceOutcome": try m02JSON(compiled), "request": try m02JSON(request)], document: nil, bundle: nil) {
                            throw M02RuleError(description: "Primary conservation source rejected")
                        }
                        continue
                    }
                    let outcome = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025)
                    let (bundle, state) = coreParts(outcome)
                    try ledger.record(id: control.id + "-" + label, mode: mode.rawValue,
                        observation: ["sourceRequests": 1, "coreRequests": 1, "source": "compiled", "core": state,
                            "coreOutcome": try m02JSON(outcome), "request": try m02JSON(request)], document: doc, bundle: bundle) {
                        guard let bundle else { throw M02RuleError(description: "Primary conservation Core rejected") }
                        if label == "primary" {
                            try validate(bundle, control); oldDoc = doc; oldXML = try M02XML.validate(bundle, tables: true)
                        } else {
                            let expected = M02T2Table(environment: control.environment, cells: control.expectedCells,
                                alignments: control.expectedAlignments, style: control.expectedStyle, alignmentPairs: nil)
                            let c = M02T2Control(id: control.id, sourceRef: control.id, source: nil, tables: [expected], prefixAnchors: nil, paddingCount: nil)
                            let xml = try t2Validate(bundle, control: c)
                            guard let oldDoc, let oldXML else { throw M02RuleError(description: "Missing successful primary baseline") }
                            try m02Require(doc.draft.root == oldDoc.draft.root
                                && InspectionEncoding.encode(doc.draft.nodes) == InspectionEncoding.encode(oldDoc.draft.nodes), "Exact primary logical nodes/root conserved")
                            try m02Require(t2SamePresentation(xml.children[0].children[0], oldXML.children[0].children[0]), "Exact primary presentation attributes/text/tree conserved")
                        }
                    }
                }
            }
        }
        try m02Require(ledger.rows.count == 52, "13primary x2modes x2explicit contexts")
        for failure in ledger.failures { Issue.record("\(failure)") }
    }

    @Test func t2KeepsOldSelectionAndExcludedGrammarExplicit() throws {
        let primary = try RegistrySnapshot.tablesPrimary(), stretch = try RegistrySnapshot.tablesStretch(), seeds = try t2Seeds()
        let representatives = ["T2-matrixstar-c-width", "T2-pmatrixstar-c-width", "T2-bmatrixstar-c-width", "T2-Bmatrixstar-c-width", "T2-vmatrixstar-c-width", "T2-Vmatrixstar-c-width", "T2-subarray-c-short", "T2-aligned-01", "T2-gathered-01", "T2-alignedat-01"]
        let invalid = ["N-bad-star-align", "N-unterminated-star-option", "N-subarray-too-many-columns", "N-subarray-bad-align", "N-subarray-excess-cell", "N-alignedat-bad-count", "N-alignedat-excess-pairs"]
        let excluded = ["N-row-distance", "N-horizontal-rule", "N-tag"]
        var selection = try M02Ledger("t2-primary-selection"), diagnostics = try M02Ledger("t2-diagnostics")
        for (ids, registry, lane) in [(representatives, primary, "selection"), (invalid + excluded, stretch, "diagnostics")] {
            for id in ids {
                guard let source = seeds[id] else { throw M02RuleError(description: "Missing frozen negative source") }
                for mode in [MathMode.inline, .display] {
                    let request = try t2Source(source, id: "M02.T2.negative." + id + "." + mode.rawValue, mode: mode, registry: registry)
                    let outcome = try TeXCompiler(registry: registry).compile(request)
                    let verify = {
                        guard case .rejected(let errors) = outcome else { throw M02RuleError(description: "Expected precise source rejection") }
                        let expected: Diagnostic.Code = lane == "selection" || excluded.contains(id) ? .unsupportedFeature : .invalidSyntax
                        try m02Require(!errors.isEmpty && errors.allSatisfy { $0.code == expected && !$0.spans.isEmpty }, "Exact T2 rejection stage/code with original span")
                        for error in errors { for span in error.spans { try request.sources.primary.validate(span) } }
                    }
                    let observation: [String: Any] = ["sourceRequests": 1, "coreRequests": 0, "core": "notRun",
                        "sourceOutcome": try m02JSON(outcome), "request": try m02JSON(request)]
                    let doc: ValidatedNotationDocument?
                    if case .compiled(let value) = outcome { doc = value } else { doc = nil }
                    if lane == "selection" {
                        try selection.record(id: id, mode: mode.rawValue, observation: observation, document: doc, bundle: nil, verify: verify)
                    } else {
                        try diagnostics.record(id: id, mode: mode.rawValue, observation: observation, document: doc, bundle: nil, verify: verify)
                    }
                }
            }
        }
        var policy = try M02Ledger("t2-policy-guards")
        for mode in [MathMode.inline, .display] {
            let request = try t2Source(#"\begin{matrix*}a\end{matrix*}"#, id: "M02.T2.policy." + mode.rawValue, mode: mode, registry: stretch)
            let compiled = try TeXCompiler(registry: stretch).compile(request)
            guard case .compiled(let doc) = compiled else {
                try policy.record(id: "explicit-classless-required", mode: mode.rawValue,
                    observation: ["sourceRequests": 1, "coreRequests": 0, "sourceOutcome": try m02JSON(compiled),
                        "request": try m02JSON(request)], document: nil, bundle: nil) {
                    throw M02RuleError(description: "T2 guard source rejected")
                }
                continue
            }
            let outcome = try CoreExporter(registry: stretch).export(doc, target: .candidate2025), (bundle, state) = coreParts(outcome)
            try policy.record(id: "explicit-classless-required", mode: mode.rawValue,
                observation: ["sourceRequests": 1, "coreRequests": 1, "source": "compiled", "core": state,
                    "coreOutcome": try m02JSON(outcome), "request": try m02JSON(request)], document: doc, bundle: bundle) {
                guard case .unsupported(let errors) = outcome else { throw M02RuleError(description: "New T2 selection cannot silently use legacy Core") }
                try m02Require(errors.count == 1 && errors[0].code == .resourceMismatch && errors[0].backend == .core
                    && errors[0].spans.isEmpty, "Exact explicit-policy guard")
            }
        }
        try m02Require(selection.rows.count == 20 && diagnostics.rows.count == 20 && policy.rows.count == 2, "Separately conserved T2 negative/guard counts")
        for failure in selection.failures + diagnostics.failures + policy.failures { Issue.record("\(failure)") }
    }
}
