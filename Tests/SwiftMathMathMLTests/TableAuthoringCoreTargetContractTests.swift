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




}
