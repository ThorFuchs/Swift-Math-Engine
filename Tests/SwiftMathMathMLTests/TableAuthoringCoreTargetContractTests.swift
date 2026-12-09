import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

// Independent W14.Core.authoring.target.v1 policy, scoped to exact schema7.
// The old three delegated files and their default validator are unchanged.
private enum M03AuthoringXML {
    static let digest = "4d2fc525df96125b79a0e26985c965deeea4cb79dee7aefa17e2137551eb7fcb"
    static let widths: Set<String> = ["0em", "0.12em", "0.166666666667em", "0.195166666667em", "0.222222222222em", "0.245333333333em", "0.260222222222em", "0.277777777778em", "0.325277777778em", "0.327111111111em", "0.408888888889em", "0.5em", "1em", "2em"]
    static func tree(_ root: M02XMLNode) throws {
        try m02Require(root.name == "math" && root.children.map(\.name) == ["semantics"], "Exact math envelope")
        let semantics = root.children[0]
        try m02Require(semantics.children.count == 2 && semantics.children[1].name == "annotation", "One presentation and inert annotation")
        try m02Require(semantics.children[0].all.allSatisfy { !["math", "semantics", "annotation"].contains($0.name) }, "No nested executable/envelope vocabulary")
        var parents: [ObjectIdentifier: String] = [:]
        for node in root.all { for child in node.children { parents[ObjectIdentifier(child)] = node.name } }
        var ids: Set<String> = []
        for node in root.all {
            let table: [String: Set<String>] = ["mtable": [], "mtr": [], "mtd": ["style"]]
            guard let local = M02XML.allowed[node.name] ?? table[node.name] else { throw M02RuleError(description: "Unapproved authoring tag " + node.name) }
            try m02Require((node.attributes["data-node"] == nil) == (node.attributes["data-origin"] == nil), "Paired semantic identity/origin")
            if let id = node.attributes["data-node"] { try m02Require(ids.insert(id).inserted, "No duplicate semantic identity") }
            for (key, value) in node.attributes {
                if key == "xmlns" { try m02Require(node === root && value == M02XML.namespace, "Root namespace only"); continue }
                try m02Require(!key.contains(":") && (local.contains(key) || (M02XML.dataNames.contains(key) && M02XML.permitsData(key, on: node)) || ["displaystyle", "scriptlevel"].contains(key)), "Closed attribute/placement: " + key)
                switch key {
                case "width": try m02Require(widths.contains(value), "Finite authoring width bytes")
                case "style": try m02Require(node.name == "mtd" && ["text-align:left", "text-align:center", "text-align:right"].contains(value), "No new CSS beyond finite cell alignment")
                case "display": try m02Require(["inline", "block"].contains(value), "Display enum")
                case "encoding": try m02Require(value == "application/x-tex", "Inert source encoding")
                case "mathvariant": try m02Require(node.name == "mi" && value == "normal", "Finite variant")
                case "displaystyle", "fence", "separator", "stretchy", "symmetric", "largeop", "movablelimits": try m02Require(["true", "false"].contains(value), "Finite Boolean")
                case "scriptlevel": try m02Require(["0", "1", "2"].contains(value), "Absolute finite depth, no relative reset")
                case "form": try m02Require(["prefix", "infix", "postfix"].contains(value), "Operator form")
                case "lspace", "rspace": try m02Require(value == "0em", "Operator own-space zero")
                case "minsize", "maxsize": try m02Require(["1.2em", "1.8em", "2.4em", "3em"].contains(value), "Fixed delimiter size")
                case "accent", "accentunder": try m02Require(value == "false", "Nonaccent script")
                case "linethickness": try m02Require(value == "0", "No arbitrary line thickness")
                default: break
                }
            }
            if M02XML.tokenNames.contains(node.name) || ["annotation", "mspace"].contains(node.name) { try m02Require(node.children.isEmpty, "Leaf/space arity") }
            else { try m02Require(node.text.isEmpty, "No structural raw text") }
            if node.name == "mtable" { try m02Require(node.children.allSatisfy { $0.name == "mtr" }, "Table row children") }
            if node.name == "mtr" { try m02Require(parents[ObjectIdentifier(node)] == "mtable" && node.children.allSatisfy { $0.name == "mtd" }, "Row containment") }
            if node.name == "mtd" { try m02Require(parents[ObjectIdentifier(node)] == "mtr", "Cell containment") }
            let arity = ["mfrac": 2, "mroot": 2, "msub": 2, "msup": 2, "msubsup": 3, "munder": 2, "mover": 2, "munderover": 3]
            if let n = arity[node.name] { try m02Require(node.children.count == n, "Structural child order/arity") }
            if node.name == "mo" { try m02Require(node.attributes["lspace"] == "0em" && node.attributes["rspace"] == "0em", "No browser dictionary spacing") }
            if M02XML.tokenNames.contains(node.name) {
                try m02Require(!node.text.unicodeScalars.contains { (0xe000...0xf8ff).contains($0.value) || (0xf0000...0xffffd).contains($0.value) || (0x100000...0x10fffd).contains($0.value) }, "No physical PUA substitution")
            }
        }
    }
    static func bundle(_ bundle: CoreExportBundle) throws -> M02XMLNode {
        let doc = bundle.notation, root = try M02XML.parse(bundle.markup)
        try m02Require(doc.schemaVersion == 7 && doc.draft.atomContractRevision == "W14.AUTHORING.v1" && doc.draft.registry.revision == "E14.authoring-primary.v1" && doc.draft.registry.digest.hex == digest, "Exact new schema/contract/selection")
        try m02Require(doc.draft.producer == .compatibilityCompiler(revision: "W14.B.TeX.authoring.v1") && bundle.stylesheetRevision == "W14.B.Core.authoring.v1", "Actual released new source/Core producers")
        try m02Require(bundle.css.isEmpty && bundle.resourceDependencies.isEmpty, "Empty CSS/resource closure")
        try tree(root)
        let source = doc.draft.sources.primary
        try m02Require(root.attributes["display"] == (doc.draft.mode == .inline ? "inline" : "block") && root.attributes["data-registry"] == doc.draft.registry.revision && root.attributes["data-registry-sha256"] == digest && root.attributes["data-source-profile"] == source.profile.rawValue, "Root context and mode")
        try m02Require(try root.first("annotation").text.utf8.elementsEqual(source.text.utf8), "Source annotation exact UTF8")
        let linked = root.all.filter { $0.attributes["data-node"] != nil }
        try m02Require(linked.count == doc.draft.nodes.count, "Exactly one semantic identity per typed node")
        for node in doc.draft.nodes {
            guard let element = linked.first(where: { $0.attributes["data-node"] == String(node.id.rawValue) }), let origin = element.attributes["data-origin"] else { throw M02RuleError(description: "Missing typed/XML binding") }
            let decoded = try JSONDecoder().decode(NotationOrigin.self, from: Data(origin.utf8))
            try m02Require(decoded == node.origin, "Exact semantic origin binding")
            try doc.draft.sources.validate(node.origin)
        }
        return root
    }
}

private struct M03AuthoringLedger {
    let lane: String
    let directory: URL
    var rows: [[String: Any]] = []
    init(_ lane: String) throws {
        self.lane = lane
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard let path = ProcessInfo.processInfo.environment["RHOE_M03_EVIDENCE_DIR"] else { throw M02RuleError(description: "Set fresh owned RHOE_M03_EVIDENCE_DIR") }
        let root = URL(fileURLWithPath: path).standardizedFileURL
        try m02Require(root.path.hasPrefix(repo.appendingPathComponent("Research/MathML/M03/Evidence").path + "/"), "Owned M03 evidence only")
        directory = root.appendingPathComponent(lane)
        try m02Require(!FileManager.default.fileExists(atPath: directory.path), "Never overwrite an attempt/lane")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    mutating func record(_ id: String, _ mode: String, _ observation: [String: Any], doc: ValidatedNotationDocument? = nil, bundle: CoreExportBundle? = nil, verify: () throws -> Void) throws {
        let stem = String(format: "%03d", rows.count) + "-" + id.replacingOccurrences(of: ":", with: "-") + "-" + mode
        var row = observation; row["id"] = id; row["mode"] = mode; row["lane"] = lane; row["artifactStem"] = stem
        row["browser"] = "notRun"; row["native"] = "notRun"; row["layout"] = "notRun"
        if let doc {
            let data = try InspectionEncoding.encode(doc); try data.write(to: directory.appendingPathComponent(stem + ".notation.json"), options: .atomic)
            row["typedSHA256"] = m02SHA(data); row["typedBytes"] = data.count
        }
        if let bundle {
            let data = try InspectionEncoding.encode(bundle), xml = Data(bundle.markup.utf8)
            try data.write(to: directory.appendingPathComponent(stem + ".core-bundle.json"), options: .atomic)
            try xml.write(to: directory.appendingPathComponent(stem + ".mathml"), options: .atomic)
            row["bundleSHA256"] = m02SHA(data); row["bundleBytes"] = data.count; row["markupSHA256"] = m02SHA(xml); row["markupBytes"] = xml.count
        }
        do { try verify(); row["assertion"] = "passed" } catch { row["assertion"] = "failed"; row["failure"] = String(describing: error) }
        rows.append(row)
        try JSONSerialization.data(withJSONObject: ["lane": lane, "rows": rows], options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]).write(to: directory.appendingPathComponent("outcomes.json"), options: .atomic)
    }
    var failures: [String] { rows.filter { $0["assertion"] as? String == "failed" }.map { "\($0["id"] ?? "?"): \($0["failure"] ?? "?")" } }
}

@Suite(.serialized)
struct M03TableAuthoringCoreTargetContractTests {
    private func request(_ source: String, id: String, mode: MathMode, registry: RegistrySnapshot) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "M03." + id + "." + mode.rawValue, revision: 1), text: source, profile: .katex019)), registry: registry.identity, mode: mode)
    }
    private func parts(_ outcome: CoreExportOutcome) -> (CoreExportBundle?, String) {
        switch outcome { case .exported(let b): (b, "exported"); case .unsupported: (nil, "unsupported"); case .failed: (nil, "failed"); case .unavailable: (nil, "unavailable") }
    }
    private func run(_ source: String, id: String, mode: MathMode, registry: RegistrySnapshot, ledger: inout M03AuthoringLedger, verify: (ValidatedNotationDocument, CoreExportOutcome, CoreExportBundle?) throws -> Void) throws {
        let req = try request(source, id: id, mode: mode, registry: registry), compiled = try TeXCompiler(registry: registry).compile(req)
        guard case .compiled(let doc) = compiled else {
            try ledger.record(id, mode.rawValue, ["sourceRequests": 1, "coreRequests": 0, "request": try m02JSON(req), "sourceOutcome": try m02JSON(compiled)]) { throw M02RuleError(description: "Expected source acceptance") }; return
        }
        let outcome = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025), (bundle, state) = parts(outcome)
        try ledger.record(id, mode.rawValue, ["sourceRequests": 1, "coreRequests": 1, "request": try m02JSON(req), "sourceOutcome": try m02JSON(compiled), "core": state, "coreOutcome": try m02JSON(outcome)], doc: doc, bundle: bundle) { try verify(doc, outcome, bundle) }
    }
    private func exported(_ bundle: CoreExportBundle?, doc: ValidatedNotationDocument) throws -> M02XMLNode {
        guard let bundle else { throw M02RuleError(description: "Expected Core export, no substitution") }
        try m02Require(InspectionEncoding.encode(bundle.notation) == InspectionEncoding.encode(doc), "Public notation retained")
        return try M03AuthoringXML.bundle(bundle)
    }

    @Test func authoringPositiveSpacesFollowPinnedStyleUnits() throws {
        let aliases: [(String, ExplicitSpaceIntent, [String])] = [
            (#"\,"#, .thinMu, ["0.166666666667em", "0.195166666667em", "0.245333333333em"]),
            (#"\thinspace"#, .thinMu, ["0.166666666667em", "0.195166666667em", "0.245333333333em"]),
            (#"\:"#, .mediumMu, ["0.222222222222em", "0.260222222222em", "0.327111111111em"]),
            (#"\>"#, .mediumMu, ["0.222222222222em", "0.260222222222em", "0.327111111111em"]),
            (#"\medspace"#, .mediumMu, ["0.222222222222em", "0.260222222222em", "0.327111111111em"]),
            (#"\;"#, .thickMu, ["0.277777777778em", "0.325277777778em", "0.408888888889em"]),
            (#"\thickspace"#, .thickMu, ["0.277777777778em", "0.325277777778em", "0.408888888889em"]),
            (#"\enspace"#, .halfEm, ["0.5em", "0.5em", "0.5em"]), (#"\enskip"#, .halfEm, ["0.5em", "0.5em", "0.5em"]),
            (#"\quad"#, .em, ["1em", "1em", "1em"]), (#"\qquad"#, .doubleEm, ["2em", "2em", "2em"])]
        let registry = try RegistrySnapshot.authoringPrimary(); var ledger = try M03AuthoringLedger("authoring-spaces")
        for (n, alias) in aliases.enumerated() { for mode in [MathMode.inline, .display] {
            let body = "a" + alias.0 + " b"
            let contexts: [(String, String, Int)] = [("root", body, 0), ("text", "{\\textstyle " + body + "}", 0),
                ("script", "{\\scriptstyle " + body + "}", 1), ("scriptscript", "{\\scriptscriptstyle " + body + "}", 2),
                ("attachment", "x_{" + body + "}", 1), ("fraction", "\\frac{c}{" + body + "}", mode == .inline ? 1 : 0),
                ("subarray", "\\begin{subarray}{c}" + body + "\\end{subarray}", 1)]
            for (label, source, tier) in contexts {
                try run(source, id: "space\(n)-" + label, mode: mode, registry: registry, ledger: &ledger) { doc, _, bundle in
                    let xml = try exported(bundle, doc: doc), spaces = doc.draft.nodes.filter { $0.spaceIntent != nil }
                    try m02Require(spaces.count == 1 && spaces[0].spaceIntent == alias.1, "Independent alias intent, exactly one explicit space")
                    let node = spaces[0]
                    guard case .row(let children) = node.kind, let range = source.range(of: alias.0) else { throw M02RuleError(description: "Empty authored space root") }
                    let start = source.utf8.distance(from: source.utf8.startIndex, to: range.lowerBound), end = start + alias.0.utf8.count
                    try m02Require(children.isEmpty && node.glueIntent == nil && node.atomClassOverride == nil && node.operatorIntent == nil && node.fontScope == nil && node.mathStyle == nil, "Explicit space is neutral, not an atom/glue surrogate")
                    try m02Require(node.origin.spans == [doc.draft.sources.primary.span(start..<end)] && node.origin.recipeID == "W14.authoring.space.v1", "Actual command bytes and fixed source recipe")
                    let element = xml.all.first { $0.attributes["data-node"] == String(node.id.rawValue) }!
                    let wrapped = alias.1.unit == .em && tier > 0
                    let space: M02XMLNode
                    if wrapped {
                        try m02Require(element.name == "mstyle" && Set(element.attributes.keys) == ["data-node", "data-origin", "scriptlevel", "displaystyle"] && element.attributes["scriptlevel"] == "0" && element.attributes["displaystyle"] == "false" && element.children.count == 1, "Outer semantic owner, isolated absolute text reset")
                        space = element.children[0]
                        try m02Require(space.name == "mspace" && space.attributes == ["width": alias.2[tier]] && space.children.isEmpty && space.text.isEmpty, "Anonymous empty inner space only; no captured neighbor")
                    } else {
                        space = element
                        let keys: Set<String> = alias.1.unit == .mu ? ["data-node", "data-origin", "width", "data-tex-mu"] : ["data-node", "data-origin", "width"]
                        try m02Require(space.name == "mspace" && Set(space.attributes.keys) == keys && space.attributes["width"] == alias.2[tier], "Exact independent local-quad or fixed-em width")
                        if alias.1.unit == .mu { try m02Require(space.attributes["data-tex-mu"] == String(Int(alias.1.value)), "Mu metadata does not relabel fixed em") }
                    }
                    try m02Require(xml.nodes("mspace").count == 1 && xml.nodes("mi").contains { $0.text == "a" } && xml.nodes("mi").contains { $0.text == "b" }, "Space retained without fake glyph or neighbor loss")
                    try m02Require(bundle!.diagnostics.contains { $0.code == .fidelityLoss && $0.severity == .warning && $0.backend == .core && $0.featureID == "core-authoring-spaces" }, "Explicit target-font/browser geometry fidelity warning")
                }
            }
        } }
        try m02Require(ledger.rows.count == 154, "11 aliases x7 independent style locations x2 modes")
        for failure in ledger.failures { Issue.record("\(failure)") }
    }

    @Test func authoringSubstackKeepsLogicalTreeAndRealOrigins() throws {
        let controls: [(String, String, [[[String]]])] = [
            ("empty", #"\substack{}"#, [[]]), ("single", #"\substack{a}"#, [[["a"]]]),
            ("two", #"\substack{a\\b}"#, [[["a"], ["b"]]]), ("explicit-empty", #"\substack{{}\\a}"#, [[[""], ["a"]]]),
            ("trailing", #"\substack{a\\}"#, [[["a"]]]), ("leading-empty", #"\substack{\\a}"#, [[[""], ["a"]]]),
            ("sum", #"\sum_{\substack{a\\b}}"#, [[["a"], ["b"]]]),
            ("nested", #"\substack{\substack{a\\b}\\c}"#, [[["ab"], ["c"]], [["a"], ["b"]]]),
            ("font", #"\mathbf{\substack{a\\\mathbf{b}}z}"#, [[["a"], ["\u{1D41B}"]]])]
        let registry = try RegistrySnapshot.authoringPrimary(); var ledger = try M03AuthoringLedger("authoring-substack")
        for (id, source, expected) in controls { for mode in [MathMode.inline, .display] {
            try run(source, id: id, mode: mode, registry: registry, ledger: &ledger) { doc, _, bundle in
                let xml = try exported(bundle, doc: doc)
                let tables = doc.draft.nodes.filter { if case .table = $0.kind { true } else { false } }.sorted {
                    $0.origin.spans.reduce(0) { $0 + $1.end - $1.start } > $1.origin.spans.reduce(0) { $0 + $1.end - $1.start }
                }
                try m02Require(tables.count == expected.count && xml.nodes("mtable").count == expected.count, "Independent nested table count")
                var emitted: [M02XMLNode] = []
                for (index, table) in tables.enumerated() {
                    guard case .table(let rows, let intent) = table.kind, let element = xml.nodes("mtable").first(where: { $0.attributes["data-node"] == String(table.id.rawValue) }) else { throw M02RuleError(description: "Missing substack typed/XML table") }
                    emitted.append(element)
                    try m02Require(intent.environment == .subarray && intent.columnAlignments == (rows.isEmpty ? [] : [.center]) && intent.cellStyle == .script && rows.count == expected[index].count, "Centered script, real effective row/column counts")
                    try m02Require(table.origin.recipeID == "W14.authoring.substack.v1" && !table.origin.spans.isEmpty, "Real substack command/body recipe")
                    for span in table.origin.spans { try doc.draft.sources.primary.validate(span) }
                    for (r, tr) in element.children.enumerated() {
                        try m02Require(tr.children.count == 1 && tr.children[0].content == expected[index][r][0] && rows[r].count == 1, "Ordered real empty/nonempty substack cells")
                        let td = tr.children[0]
                        try m02Require(td.attributes == ["style": "text-align:center"] && td.children.count == 1 && td.children[0].attributes == ["displaystyle": "false", "scriptlevel": "1"], "Finite forced-script cell wrapper")
                    }
                }
                try m02Require(doc.draft.sources.primary.text == source && !source.contains("\\begin"), "No synthetic environment source replaces authored command")
                if id == "nested" { try m02Require(emitted[0].children[0].children[0].nodes("mtable").contains { $0 === emitted[1] }, "Nested table stays in exact outer cell") }
                if id == "sum" { try m02Require(xml.nodes(mode == .display ? "munder" : "msub").count == 1, "Substack under actual sum attachment") }
                if id == "font" { try m02Require(xml.nodes("mi").last?.text == "\u{1D433}" && !emitted[0].all.contains { $0.name == "mi" && $0.text == "\u{1D433}" }, "Outside bold z restored") }
                try m02Require(bundle!.diagnostics.contains { $0.code == .fidelityLoss && $0.featureID == "core-tables" }, "Existing logical table fidelity warning retained")
            }
        } }
        try m02Require(ledger.rows.count == 18, "Nine independently specified substack controls in both modes")
        for failure in ledger.failures { Issue.record("\(failure)") }
    }

    @Test func authoringTableMetadataIsExplicitlyUnsupportedByCore() throws {
        let controls: [(String, String, Double?, TableLengthUnit?, Int?, [Int], [Int])] = [
            ("zero", #"\begin{matrix}a\\[0pt]b\end{matrix}"#, 0, .pt, 0, [], []),
            ("pt", #"\begin{matrix}a\\[2pt]b\end{matrix}"#, 2, .pt, 0, [], []),
            ("em", #"\begin{matrix}a\\[.25em]b\end{matrix}"#, 0.25, .em, 0, [], []),
            ("ex", #"\begin{matrix}a\\[0.5ex]b\end{matrix}"#, 0.5, .ex, 0, [], []),
            ("terminal", #"\begin{matrix}a\\[2pt]\end{matrix}"#, 2, .pt, 0, [], []),
            ("top-rule", #"\begin{matrix}\hline a\end{matrix}"#, nil, nil, nil, [0], []),
            ("bottom-rule", #"\begin{matrix}a\\\hline\end{matrix}"#, nil, nil, nil, [1], []),
            ("vertical", #"\begin{array}{|c|}a\end{array}"#, nil, nil, nil, [], [0, 1])]
        let registry = try RegistrySnapshot.authoringPrimary(); var ledger = try M03AuthoringLedger("authoring-unsupported")
        for (id, source, value, unit, row, horizontal, vertical) in controls { for mode in [MathMode.inline, .display] {
            try run(source, id: id, mode: mode, registry: registry, ledger: &ledger) { doc, outcome, bundle in
                let metadata = doc.draft.nodes.compactMap { node -> TableAuthoringIntent? in if case .table(_, let intent) = node.kind { intent.authoring } else { nil } }
                try m02Require(metadata.count == 1 && !metadata[0].isEmpty, "Authored option remains explicit typed metadata")
                let a = metadata[0]
                try m02Require(a.horizontalRules.map(\.boundary) == horizontal && a.verticalRules.map(\.boundary) == vertical && (a.horizontalRules + a.verticalRules).allSatisfy { $0.style == .solid }, "Independent solid rule boundaries")
                if let value, let unit, let row { try m02Require(a.rowDistances.count == 1 && a.rowDistances[0].row == row && a.rowDistances[0].length == .init(value: value, unit: unit), "Exact authored unit/value/retained row, including zero and terminal") }
                else { try m02Require(a.rowDistances.isEmpty, "Rules do not invent a distance") }
                let origins = a.rowDistances.map(\.origin) + a.horizontalRules.map(\.origin) + a.verticalRules.map(\.origin)
                for origin in origins { try doc.draft.sources.validate(origin); try m02Require(origin.spans.contains { $0.end > $0.start }, "Actual metadata source bytes") }
                guard case .unsupported(let errors) = outcome else { throw M02RuleError(description: "Authored metadata cannot silently export/zero/drop") }
                try m02Require(bundle == nil && !errors.isEmpty && errors.allSatisfy { $0.code == .unsupportedFeature && $0.backend == .core }, "Core unsupported, no partial bundle")
                try m02Require(Set(errors.flatMap(\.spans)) == Set(origins.flatMap(\.spans)), "Exact rejected metadata spans, not a made-up browser result")
            }
        } }
        try m02Require(ledger.rows.count == 16, "Eight option controls in both modes")
        for failure in ledger.failures { Issue.record("\(failure)") }
    }

    @Test func authoringSelectionAndTargetStayClosed() throws {
        let primary = try RegistrySnapshot.authoringPrimary(), old = try RegistrySnapshot.tablesStretch()
        let newAliases = [#"\thinspace"#, #"\:"#, #"\>"#, #"\medspace"#, #"\;"#, #"\thickspace"#, #"\enspace"#, #"\enskip"#, #"\quad"#, #"\qquad"#]
        var negatives: [(String, String, RegistrySnapshot, Diagnostic.Code)] = newAliases.enumerated().map { ("old-alias\($0.offset)", "a" + $0.element + " b", old, .unsupportedFeature) }
        negatives += [("old-substack", #"\substack{a\\b}"#, old, .unsupportedFeature), ("old-gap", #"\begin{matrix}a\\[0pt]b\end{matrix}"#, old, .unsupportedFeature), ("old-rule", #"\begin{matrix}\hline a\end{matrix}"#, old, .unsupportedFeature)]
        for (i, source) in [#"a\! b"#, #"a\negthinspace b"#, #"a\negmedspace b"#, #"a\negthickspace b"#, #"\begin{array}{c:c}a&b\end{array}"#, #"\begin{array}{c||c}a&b\end{array}"#, #"\begin{matrix}a\\[-1pt]b\end{matrix}"#, #"\begin{matrix}a\cr b\end{matrix}"#].enumerated() { negatives.append(("reserved\(i)", source, primary, .unsupportedFeature)) }
        negatives += [("exponent", #"\begin{matrix}a\\[1e2pt]b\end{matrix}"#, primary, .invalidSyntax), ("unit", #"\begin{matrix}a\\[1cm]b\end{matrix}"#, primary, .unsupportedFeature), ("magnitude", #"\begin{matrix}a\\[1025pt]b\end{matrix}"#, primary, .resourceExhausted), ("rule-in-cell", #"\begin{matrix}a\hline b\end{matrix}"#, primary, .invalidSyntax)]
        var selection = try M03AuthoringLedger("authoring-selection")
        for (id, source, registry, code) in negatives { for mode in [MathMode.inline, .display] {
            let req = try request(source, id: id, mode: mode, registry: registry), outcome = try TeXCompiler(registry: registry).compile(req)
            let doc: ValidatedNotationDocument?; if case .compiled(let value) = outcome { doc = value } else { doc = nil }
            try selection.record(id, mode.rawValue, ["sourceRequests": 1, "coreRequests": 0, "request": try m02JSON(req), "sourceOutcome": try m02JSON(outcome)], doc: doc) {
                guard case .rejected(let errors) = outcome else { throw M02RuleError(description: "Expected exact finite source gate") }
                try m02Require(!errors.isEmpty && errors.allSatisfy { $0.code == code && $0.backend == .source && !$0.spans.isEmpty }, "Precise source-stage code and actual span")
                for span in errors.flatMap(\.spans) { try req.sources.primary.validate(span) }
            }
        } }
        var policy = try M03AuthoringLedger("authoring-policy")
        for mode in [MathMode.inline, .display] { for label in ["legacy", "wrong-registry"] {
            let req = try request(#"a\quad b"#, id: label, mode: mode, registry: primary), compiled = try TeXCompiler(registry: primary).compile(req)
            guard case .compiled(let doc) = compiled else { throw M02RuleError(description: "Policy source unavailable") }
            let exporter = label == "legacy" ? CoreExporter(registry: primary) : CoreExporter(registry: old, middleSpacing: .classlessMiddle)
            let outcome = try exporter.export(doc, target: .candidate2025), (bundle, state) = parts(outcome)
            try policy.record(label, mode.rawValue, ["sourceRequests": 1, "coreRequests": 1, "request": try m02JSON(req), "core": state, "coreOutcome": try m02JSON(outcome)], doc: doc, bundle: bundle) {
                guard case .unsupported(let errors) = outcome else { throw M02RuleError(description: "No silent legacy/cross-registry activation") }
                try m02Require(errors.count == 1 && errors[0].code == .resourceMismatch && errors[0].backend == .core && errors[0].spans.isEmpty, "Exact non-source policy guard")
            }
        } }
        var typed = try M03AuthoringLedger("authoring-typed-negative")
        for intent in [ExplicitSpaceIntent.negativeThinMu, .negativeMediumMu, .negativeThickMu] { for mode in [MathMode.inline, .display] {
            let spelling = intent == .negativeThinMu ? #"\!"# : intent == .negativeMediumMu ? #"\negmedspace"# : #"\negthickspace"#
            let archive = try SourceArchive(primary: .init(key: .init(documentID: "M03.manual." + intent.rawValue + mode.rawValue, revision: 1), text: spelling, profile: .katex019))
            let node = NotationNode(id: .init(rawValue: 0), kind: .row([]), origin: try .init(spans: [archive.primary.span(0..<spelling.utf8.count)], recipeID: AuthoringContract.spaceRecipeID), spaceIntent: intent)
            let doc = try ValidatedNotationDocument(.init(sources: archive, registry: primary.identity, mode: mode, producer: .manualContractFixture(id: "M03.negative." + intent.rawValue), root: node.id, nodes: [node], atomContractRevision: AuthoringContract.revision))
            let outcome = try CoreExporter(registry: primary, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025), (bundle, state) = parts(outcome)
            try typed.record(intent.rawValue, mode.rawValue, ["sourceRequests": 0, "coreRequests": 1, "source": "notRun: explicit manual typed control", "core": state, "coreOutcome": try m02JSON(outcome)], doc: doc, bundle: bundle) {
                guard case .unsupported(let errors) = outcome else { throw M02RuleError(description: "Typed negative cannot pretend CSS width is signed advance") }
                try m02Require(bundle == nil && !errors.isEmpty && errors.allSatisfy { $0.code == .unsupportedFeature && $0.backend == .core && !$0.spans.isEmpty }, "Explicit negative Core disposition")
            }
        } }
        var checker = try M03AuthoringLedger("authoring-checker")
        let prefix = "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><semantics><mrow>", suffix = "</mrow><annotation encoding=\"application/x-tex\">x</annotation></semantics></math>"
        let controls = [("negative-width", "<mspace width=\"-0.1em\"></mspace>"), ("css-url", "<mrow style=\"background:url(https://example.invalid/)\"></mrow>"), ("legacy-table", "<mtable rowspacing=\"2em\"></mtable>"), ("script", "<script>x</script>"), ("relative-depth", "<mstyle scriptlevel=\"+0\"><mspace width=\"1em\"></mspace></mstyle>"), ("orphan-cell", "<mtd style=\"text-align:center\"></mtd>"), ("duplicate-id", "<mrow data-node=\"0\" data-origin=\"{}\"><mi data-node=\"0\" data-origin=\"{}\">x</mi></mrow>")]
        for (id, body) in controls {
            let markup = prefix + body + suffix
            try checker.record(id, "checkerOnly", ["sourceRequests": 0, "coreRequests": 0, "controlMarkup": markup]) {
                var rejected = false; do { try M03AuthoringXML.tree(M02XML.parse(markup)) } catch { rejected = true }
                try m02Require(rejected, "Independent finite target rejects unsafe/unreviewed markup")
            }
        }
        let newWidth = prefix + "<mspace width=\"0.195166666667em\"></mspace>" + suffix
        try checker.record("old-policy-closed", "checkerOnly", ["sourceRequests": 0, "coreRequests": 0, "controlMarkup": newWidth]) {
            let root = try M02XML.parse(newWidth); try M03AuthoringXML.tree(root)
            var rejected = false; do { try M02XML.validate(root, tables: true) } catch { rejected = true }
            try m02Require(rejected, "Old validator not globally widened by new target")
        }
        try m02Require(selection.rows.count == 50 && policy.rows.count == 4 && typed.rows.count == 6 && checker.rows.count == 8, "Distinct source/manual/Core/checker denominators")
        for failure in selection.failures + policy.failures + typed.failures + checker.failures { Issue.record("\(failure)") }
    }
}
