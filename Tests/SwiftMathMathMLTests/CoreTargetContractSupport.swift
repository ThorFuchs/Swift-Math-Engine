import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
#if os(Linux)
import Crypto
#else
import CryptoKit
#endif
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

struct M02RuleError: Error, CustomStringConvertible {
    let description: String
}
func m02Require(_ condition: Bool, _ message: String) throws {
    if !condition { throw M02RuleError(description: message) }
}
func m02SHA(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}
func m02JSON<T: Encodable>(_ value: T) throws -> Any {
    try JSONSerialization.jsonObject(with: InspectionEncoding.encode(value))
}
final class M02XMLNode {
    let name: String
    let attributes: [String: String]
    var children: [M02XMLNode] = []
    var text = ""
    init(_ name: String, _ attributes: [String: String]) {
        self.name = name; self.attributes = attributes
    }
    var all: [M02XMLNode] {
        var result: [M02XMLNode] = [], stack = [self]
        while let node = stack.popLast() {
            result.append(node); stack.append(contentsOf: node.children.reversed())
        }
        return result
    }
    var content: String {
        if children.isEmpty { return text }
        return text + children.map(\.content).joined()
    }
    func nodes(_ name: String) -> [M02XMLNode] { all.filter { $0.name == name } }
    func first(_ name: String) throws -> M02XMLNode {
        guard let node = nodes(name).first else { throw M02RuleError(description: "Missing " + name) }
        return node
    }
}
private final class M02XMLReader: NSObject, XMLParserDelegate {
    var root: M02XMLNode?
    var stack: [M02XMLNode] = []
    var problem: String?
    func parser(_ parser: XMLParser, didStartMappingPrefix prefix: String, toURI namespaceURI: String) {
        if !prefix.isEmpty || namespaceURI != M02XML.namespace {
            problem = "Unexpected namespace declaration"; parser.abortParsing()
        }
    }
    func parser(_ parser: XMLParser, didStartElement name: String,
                namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        guard namespaceURI == M02XML.namespace else {
            problem = "Unexpected element namespace"; parser.abortParsing(); return
        }
        let node = M02XMLNode(name, attributes)
        if let parent = stack.last { parent.children.append(node) }
        else if root == nil { root = node }
        else { problem = "Multiple XML roots"; parser.abortParsing() }
        stack.append(node)
    }
    func parser(_ parser: XMLParser, didEndElement: String, namespaceURI: String?, qualifiedName: String?) {
        if !stack.isEmpty { stack.removeLast() }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { stack.last?.text += string }
    func parser(_ parser: XMLParser, foundCDATA data: Data) {
        problem = "CDATA is outside this generated subset"; parser.abortParsing()
    }
    func parser(_ parser: XMLParser, resolveExternalEntityName name: String, systemID: String?) -> Data? {
        problem = "External entity resolution forbidden"; parser.abortParsing(); return nil
    }
}
enum M02XML {
    static let namespace = "http://www.w3.org/1998/Math/MathML"
    // Independently specified current-output subset; never discovered from output.
    static let dataNames: Set<String> = [
        "data-source-profile", "data-registry", "data-registry-sha256", "data-node", "data-origin",
        "data-group", "data-font-scope", "data-atom-class", "data-atom-role",
        "data-atom-class-override", "data-effective-atom-class", "data-operator-id",
        "data-delimiter-id", "data-delimiter-side", "data-null-policy", "data-name-glyph",
        "data-font-recipe", "data-physical-face", "data-metric-face", "data-compatibility-face", "data-tex-mu"
    ]
    static let tokenNames: Set<String> = ["mi", "mn", "mo", "mtext"]
    static func permitsData(_ name: String, on node: M02XMLNode) -> Bool {
        switch name {
        case "data-source-profile", "data-registry", "data-registry-sha256": return node.name == "math"
        case "data-node", "data-origin": return (allowed[node.name] != nil && !["math", "semantics", "annotation"].contains(node.name)) || node.name == "mtable"
        case "data-tex-mu": return node.name == "mspace"
        case "data-group": return node.name == "mrow"
        case "data-font-scope", "data-atom-class-override": return ["mrow", "mstyle"].contains(node.name)
        case "data-atom-class", "data-atom-role": return tokenNames.contains(node.name) || node.name == "mspace"
        case "data-delimiter-id", "data-delimiter-side": return ["mo", "mspace"].contains(node.name)
        case "data-null-policy": return node.name == "mspace"
        case "data-name-glyph": return node.name == "mi"
        case "data-font-recipe", "data-physical-face", "data-metric-face", "data-compatibility-face": return tokenNames.contains(node.name)
        case "data-effective-atom-class": return tokenNames.contains(node.name) || ["mrow", "mstyle"].contains(node.name)
        case "data-operator-id": return ["mo", "mrow"].contains(node.name)
        default: return false
        }
    }
    static let allowed: [String: Set<String>] = [
        "math": ["display"], "semantics": [], "annotation": ["encoding"],
        "mi": ["mathvariant"], "mn": [], "mtext": [],
        "mo": ["form", "fence", "separator", "stretchy", "symmetric", "largeop", "movablelimits",
               "lspace", "rspace", "minsize", "maxsize"],
        "mspace": ["width"], "mrow": [], "mstyle": [], "mfrac": ["linethickness"],
        "msqrt": [], "mroot": [], "msub": [], "msup": [], "msubsup": [],
        "munder": ["accentunder"], "mover": ["accent"], "munderover": ["accentunder", "accent"]
    ]
    static func parse(_ markup: String) throws -> M02XMLNode {
        try m02Require(!markup.contains("<!DOCTYPE") && !markup.contains("<!ENTITY")
            && !markup.contains("<?"), "DTD/entity/PI outside generated output policy")
        let reader = M02XMLReader(), parser = XMLParser(data: Data(markup.utf8))
        parser.shouldProcessNamespaces = true
        parser.shouldReportNamespacePrefixes = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        let accepted = parser.parse()
        try m02Require(accepted && reader.problem == nil && reader.stack.isEmpty,
            reader.problem ?? parser.parserError?.localizedDescription ?? "XML parse failure")
        guard let root = reader.root else { throw M02RuleError(description: "Missing root") }
        return root
    }
    static func validate(_ root: M02XMLNode, tables: Bool = false) throws {
        try m02Require(root.name == "math" && root.children.map(\.name) == ["semantics"], "Root/semantics structure")
        let semantics = root.children[0]
        try m02Require(semantics.children.count == 2 && semantics.children[1].name == "annotation",
            "Presentation then inert source annotation")
        try m02Require(semantics.children[0].all.allSatisfy {
            !["math", "semantics", "annotation"].contains($0.name)
        }, "Envelope elements cannot occur inside presentation")
        var parents: [ObjectIdentifier: String] = [:]
        if tables {
            for parent in root.all { for child in parent.children { parents[ObjectIdentifier(child)] = parent.name } }
        }
        for node in root.all {
            let tableAttributes: [String: Set<String>] = ["mtable": [], "mtr": [], "mtd": ["style"]]
            guard let local = allowed[node.name] ?? (tables ? tableAttributes[node.name] : nil) else { throw M02RuleError(description: "Unallowed element " + node.name) }
            try m02Require((node.attributes["data-node"] == nil) == (node.attributes["data-origin"] == nil), "Node identity and origin are paired")
            for (name, value) in node.attributes {
                if name == "xmlns" {
                    try m02Require(node === root && value == namespace, "Unexpected namespace declaration"); continue
                }
                try m02Require(!name.contains(":"), "Namespaced attribute outside subset")
                try m02Require(local.contains(name) || (dataNames.contains(name) && permitsData(name, on: node))
                    || name == "displaystyle" || name == "scriptlevel", "Unallowed attribute " + name)
                switch name {
                case "style": try m02Require(tables && node.name == "mtd"
                    && ["text-align:left", "text-align:center", "text-align:right"].contains(value), "Finite generated mtd alignment only")
                case "display": try m02Require(["inline", "block"].contains(value), "Display value")
                case "encoding": try m02Require(value == "application/x-tex", "Annotation encoding")
                case "mathvariant": try m02Require(node.name == "mi" && value == "normal", "Only mi normal variant")
                case "displaystyle", "fence", "separator", "stretchy", "symmetric", "largeop", "movablelimits":
                    try m02Require(["true", "false"].contains(value), "Boolean " + name)
                case "accent", "accentunder": try m02Require(value == "false", "Explicit nonaccent script")
                case "scriptlevel": try m02Require(["0", "1", "2"].contains(value), "Absolute finite style level")
                case "form": try m02Require(["prefix", "infix", "postfix"].contains(value), "Operator form")
                case "lspace", "rspace": try m02Require(value == "0em", "Direct mo spacing is explicit zero")
                case "minsize", "maxsize": try m02Require(["1.2em", "1.8em", "2.4em", "3em"].contains(value), "Fixed size")
                case "linethickness": try m02Require(value == "0", "Current no-bar thickness")
                case "width":
                    try m02Require(["0em", "0.12em", "0.166666666667em", "0.222222222222em", "0.277777777778em"].contains(value), "Finite explicit space")
                default: break
                }
            }
            if tokenNames.contains(node.name) || node.name == "annotation" || node.name == "mspace" {
                try m02Require(node.children.isEmpty, "Token/annotation/space cannot have element children")
            }
            if !tokenNames.contains(node.name) && node.name != "annotation" {
                try m02Require(node.text.isEmpty, "Structural elements have no raw text")
            }
            if node.name == "mtable" { try m02Require(node.children.allSatisfy { $0.name == "mtr" }, "Table rows only") }
            if node.name == "mtr" { try m02Require(node.children.allSatisfy { $0.name == "mtd" }, "Row cells only") }
            if node.name == "mtr" { try m02Require(parents[ObjectIdentifier(node)] == "mtable", "Row parent is table") }
            if node.name == "mtd" { try m02Require(parents[ObjectIdentifier(node)] == "mtr", "Cell parent is row") }
            if node.name == "mo" && (node.attributes["lspace"] != nil || node.attributes["rspace"] != nil) {
                try m02Require(node.attributes["lspace"] == "0em" && node.attributes["rspace"] == "0em",
                    "Operator defaults cannot introduce additional spaces")
            }
            let arity = ["mfrac": 2, "mroot": 2, "msub": 2, "msup": 2, "msubsup": 3,
                         "munder": 2, "mover": 2, "munderover": 3]
            if let count = arity[node.name] { try m02Require(node.children.count == count, "Child arity " + node.name) }
            if tokenNames.contains(node.name) {
                try m02Require(!node.text.unicodeScalars.contains {
                    (0xe000...0xf8ff).contains($0.value) || (0xf0000...0xffffd).contains($0.value)
                        || (0x100000...0x10fffd).contains($0.value)
                }, "No physical PUA in presentation text")
            }
        }
    }
    static func validate(_ bundle: CoreExportBundle, tables: Bool = false) throws -> M02XMLNode {
        let root = try parse(bundle.markup)
        try validate(root, tables: tables)
        let notation = bundle.notation, primary = notation.draft.sources.primary
        if notation.draft.registry.revision == "E10.operators-delimiters.v1" || (tables && ["E13.tables-primary.v1", "E13.tables-stretch.v1"].contains(notation.draft.registry.revision)) {
            try m02Require(root.nodes("mo").allSatisfy {
                $0.attributes["lspace"] == "0em" && $0.attributes["rspace"] == "0em"
            }, "Selected operator profile fixes mo own spaces")
        }
        try m02Require(root.attributes["display"] == (notation.draft.mode == .display ? "block" : "inline"), "Mode")
        try m02Require(root.attributes["data-registry"] == notation.draft.registry.revision
            && root.attributes["data-registry-sha256"] == notation.draft.registry.digest.hex
            && root.attributes["data-source-profile"] == primary.profile.rawValue, "Root identities")
        try m02Require(try root.first("annotation").text.utf8.elementsEqual(primary.text.utf8), "Source bytes round-trip")
        let linked = root.all.filter { $0.attributes["data-node"] != nil }
        try m02Require(linked.count == notation.draft.nodes.count, "One emitted identity per typed node")
        try m02Require(Set(linked.compactMap { $0.attributes["data-node"] }).count == linked.count, "Unique emitted IDs")
        for node in notation.draft.nodes {
            guard let element = linked.first(where: { $0.attributes["data-node"] == String(node.id.rawValue) }),
                  let encoded = element.attributes["data-origin"] else {
                throw M02RuleError(description: "Missing node/provenance")
            }
            let origin = try JSONDecoder().decode(NotationOrigin.self, from: Data(encoded.utf8))
            try m02Require(InspectionEncoding.encode(origin) == InspectionEncoding.encode(node.origin), "Exact origin encoding")
            try notation.draft.sources.validate(origin)
        }
        try m02Require(bundle.coreSnapshot == .candidate2025 && bundle.css.isEmpty && bundle.resourceDependencies.isEmpty, "Target/resource closure")
        try m02Require(bundle.markup.utf8.count <= 8_388_608, "Output byte cap")
        try m02Require(root.all.count <= notation.budgets.drawOperations, "Output element budget")
        return root
    }
    static func mu(_ node: M02XMLNode) -> [Int] {
        node.all.compactMap { $0.name == "mspace" ? $0.attributes["data-tex-mu"].flatMap(Int.init) : nil }
    }
}
struct M02PilotDefinition: Decodable {
    let id: String
    let lane: String
    let source: String?
    let catalogFixtureID: String?
    let modes: [String]
}
struct M02Pilot: Decodable { let cases: [M02PilotDefinition] }
enum M02Manual {
    static func document(_ text: String, source: String = "x", variant: MathVariant = .normal,
                         role: AtomRole = .text, recipeID: String? = nil, budgets: EngineBudgets = .init(),
                         mode: MathMode = .inline, id: String = "M02.manual") throws -> ValidatedNotationDocument {
        let primary = SourceDocument(key: .init(documentID: id, revision: 1), text: source, profile: .katex019)
        return try .init(.init(sources: .init(primary: primary), registry: RegistrySnapshot.firstSliceIdentity,
            mode: mode, producer: .manualContractFixture(id: id), root: .init(rawValue: 0),
            nodes: [.init(id: .init(rawValue: 0), kind: .atom(text: text, role: role, atomClass: .ordinary, variant: variant),
                origin: .init(spans: [primary.span(0..<source.utf8.count)], recipeID: recipeID))]), budgets: budgets)
    }
    static func escaping(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;").replacingOccurrences(of: "\t", with: "&#9;")
            .replacingOccurrences(of: "\n", with: "&#10;").replacingOccurrences(of: "\r", with: "&#13;")
    }
    // Independent byte arithmetic over the declared one-token envelope.
    // Does not call the exporter or derive a length from an emitted snapshot.
    static func envelopeBytes(_ doc: ValidatedNotationDocument) throws -> Int {
        func element(_ name: String, _ attributes: [String: String]) -> Int {
            2 * name.utf8.count + 5 + attributes.reduce(0) { sum, pair in
                sum + pair.key.utf8.count + escaping(pair.value).utf8.count + 4
            }
        }
        let source = doc.draft.sources.primary, node = doc.draft.nodes[0]
        let origin = String(decoding: try InspectionEncoding.encode(node.origin), as: UTF8.self)
        return element("math", ["xmlns": M02XML.namespace, "display": doc.draft.mode == .display ? "block" : "inline",
            "data-source-profile": source.profile.rawValue, "data-registry": doc.draft.registry.revision,
            "data-registry-sha256": doc.draft.registry.digest.hex])
            + element("semantics", [:])
            + element("annotation", ["encoding": "application/x-tex"]) + escaping(source.text).utf8.count
            + element("mtext", ["data-node": "0", "data-origin": origin, "data-atom-class": "ordinary", "data-atom-role": "text"])
    }
}
struct M02Ledger {
    let lane: String
    let directory: URL
    var rows: [[String: Any]] = []
    init(_ lane: String) throws {
        self.lane = lane
        guard let root = ProcessInfo.processInfo.environment["RHOE_M02_EVIDENCE_DIR"] else {
            throw M02RuleError(description: "Set fresh owned RHOE_M02_EVIDENCE_DIR")
        }
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let allowed = repo.appendingPathComponent("Research/MathML/M02/Evidence").standardizedFileURL.path + "/"
        let base = URL(fileURLWithPath: root).standardizedFileURL
        try m02Require(base.path.hasPrefix(allowed), "Evidence destination must be owned M02 path")
        directory = base.appendingPathComponent(lane)
        try m02Require(!FileManager.default.fileExists(atPath: directory.path), "Never overwrite an attempt")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    mutating func record(id: String, mode: String, observation: [String: Any],
                         document: ValidatedNotationDocument?, bundle: CoreExportBundle?,
                         verify: () throws -> Void) throws {
        let key = String(format: "%03d", rows.count) + "-" + id.replacingOccurrences(of: ":", with: "-") + "-" + mode
        var row = observation
        row["id"] = id; row["mode"] = mode; row["lane"] = lane
        row["native"] = "notRun"; row["browser"] = "notRun"; row["layout"] = "notRun"
        if let document {
            let data = try InspectionEncoding.encode(document)
            try data.write(to: directory.appendingPathComponent(key + ".notation.json"))
            row["typedInputSHA256"] = m02SHA(data); row["typedInputBytes"] = data.count
            row["schemaVersion"] = document.schemaVersion; row["registry"] = try m02JSON(document.draft.registry)
            row["sourceProfile"] = document.draft.sources.primary.profile.rawValue
            row["sourceSHA256"] = m02SHA(Data(document.draft.sources.primary.text.utf8))
        }
        if let bundle {
            let data = Data(bundle.markup.utf8)
            try data.write(to: directory.appendingPathComponent(key + ".mathml"))
            row["markupSHA256"] = m02SHA(data); row["markupBytes"] = data.count
            let complete = try InspectionEncoding.encode(bundle)
            try complete.write(to: directory.appendingPathComponent(key + ".core-bundle.json"))
            row["coreBundleSHA256"] = m02SHA(complete); row["coreBundleBytes"] = complete.count
            row["coreProducer"] = bundle.stylesheetRevision; row["target"] = bundle.coreSnapshot.rawValue
        }
        do { try verify(); row["assertion"] = "passed" }
        catch { row["assertion"] = "failed"; row["failure"] = String(describing: error) }
        row["artifactStem"] = key
        rows.append(row)
        let data = try JSONSerialization.data(withJSONObject: ["lane": lane, "rows": rows],
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: directory.appendingPathComponent("outcomes.json"))
    }
    var failures: [String] {
        rows.filter { ($0["assertion"] as? String) == "failed" }.map {
            ($0["id"] as? String ?? "?") + ": " + ($0["failure"] as? String ?? "?")
        }
    }
}
