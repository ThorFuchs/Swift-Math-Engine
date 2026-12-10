import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathMathML

// M07's one new file: B aa0d51bb854503356fd8737095dbab910c3fe538 + E18
// named activation on shared 9308f3c. No edits to the five historical checkers.
// These first checks cover logical/projection boundaries and old selections.
// They do NOT execute native processing or implement the pending K1/K2 target.
private enum M07Logical {
    static func compile(_ source: String, id: String, mode: MathMode,
                        registry: RegistrySnapshot) throws -> (CompileRequest, CompileOutcome) {
        let request = try CompileRequest(sources: .init(primary: .init(
            key: .init(documentID: "M07." + id + "." + mode.rawValue, revision: 1),
            text: source, profile: .katex019)), registry: registry.identity, mode: mode)
        return (request, try TeXCompiler(registry: registry).compile(request))
    }

    static func document(_ outcome: CompileOutcome) throws -> ValidatedNotationDocument {
        guard case .compiled(let doc) = outcome else {
            throw M02RuleError(description: "Expected actual source compilation")
        }
        return doc
    }

    static func exported(_ outcome: CoreExportOutcome) throws -> CoreExportBundle {
        guard case .exported(let bundle) = outcome else {
            throw M02RuleError(description: "Expected valid logical Core independent of native availability")
        }
        return bundle
    }

    static func children(_ owner: M02XMLNode) -> [String] {
        var stack = Array(owner.children.reversed()), ids: [String] = []
        while let node = stack.popLast() {
            if let id = node.attributes["data-node"] { ids.append(id) }
            else { stack.append(contentsOf: node.children.reversed()) }
        }
        return ids
    }

    // Independent tree/origin/Core closure rules, not an expansion of M02's
    // frozen XML target and not a claim of browser or full Core conformance.
    static func audit(_ bundle: CoreExportBundle, original: ValidatedNotationDocument) throws {
        try m02Require(InspectionEncoding.encode(bundle.notation) == InspectionEncoding.encode(original),
                       "Core retains the complete original validated notation")
        try m02Require(bundle.coreSnapshot == .candidate2025 && bundle.css.isEmpty
                       && bundle.resourceDependencies.isEmpty, "Logical target/resource closure")
        let root = try M02XML.parse(bundle.markup)
        try m02Require(root.name == "math" && root.children.map(\.name) == ["semantics"], "Core envelope")
        let semantics = root.children[0]
        try m02Require(semantics.children.count == 2 && semantics.children[1].name == "annotation",
                       "One presentation subtree followed by inert source annotation")
        try m02Require(semantics.children[1].attributes["encoding"] == "application/x-tex",
                       "Inert original TeX annotation encoding")
        try m02Require(semantics.children[1].text.utf8.elementsEqual(original.draft.sources.primary.text.utf8),
                       "Exact original source UTF8, including empty arguments and control spellings")
        try m02Require(root.attributes["display"] == (original.draft.mode == .display ? "block" : "inline")
                       && root.attributes["data-registry"] == original.draft.registry.revision
                       && root.attributes["data-registry-sha256"] == original.draft.registry.digest.hex,
                       "Original logical mode/registry")
        let linked = root.all.filter { $0.attributes["data-node"] != nil }
        try m02Require(root.all.count <= original.budgets.drawOperations
                       && bundle.markup.utf8.count <= 8_388_608, "Complete generated element/output budgets")
        try m02Require(linked.count == original.draft.nodes.count
                       && Set(linked.compactMap { $0.attributes["data-node"] }).count == linked.count,
                       "Exactly one linked identity per original semantic node")
        for node in original.draft.nodes {
            guard let element = linked.first(where: { $0.attributes["data-node"] == String(node.id.rawValue) }),
                  let encoded = element.attributes["data-origin"] else {
                throw M02RuleError(description: "Missing original node/origin")
            }
            let origin = try JSONDecoder().decode(NotationOrigin.self, from: Data(encoded.utf8))
            try m02Require(InspectionEncoding.encode(origin) == InspectionEncoding.encode(node.origin),
                           "Exact original node provenance, no reconstructed source")
            try original.draft.sources.validate(origin)
            try m02Require(children(element) == node.kind.children.map { String($0.rawValue) },
                           "Each original child has one owner in original order")
        }
        let physicalAttributes: Set<String> = ["data-glyph", "data-glyph-id", "data-font-sha256",
            "data-native-x", "data-native-y", "data-math-axis", "data-point-size", "data-rule-rectangle"]
        for element in semantics.children[0].all {
            try m02Require(physicalAttributes.isDisjoint(with: element.attributes.keys),
                           "No physical backend placement/identity attributes in logical Core")
            if M02XML.tokenNames.contains(element.name) {
                try m02Require(!element.text.unicodeScalars.contains {
                    (0xE000...0xF8FF).contains($0.value) || (0xF0000...0xFFFFD).contains($0.value)
                        || (0x100000...0x10FFFD).contains($0.value)
                }, "No native PUA in logical token text")
            }
            if let arity = ["mfrac": 2, "msub": 2, "msup": 2, "msubsup": 3,
                            "mover": 2, "munder": 2, "munderover": 3][element.name] {
                try m02Require(element.children.count == arity, "Finite structural child arity")
            }
        }
    }

    static func failure(_ operation: () throws -> Void) throws -> OpenTypeProjectionFailure {
        do { try operation() }
        catch let error as OpenTypeProjectionFailure { return error }
        throw M02RuleError(description: "Expected a typed OpenType semantic rejection")
    }

    static func anyFailure(_ operation: () throws -> Void) throws -> String {
        do { try operation() }
        catch { return String(describing: error) }
        throw M02RuleError(description: "Expected invalid projection to be rejected")
    }

    static func attributed(_ failure: OpenTypeProjectionFailure, in doc: ValidatedNotationDocument) throws {
        guard let id = failure.nodeID, let node = doc.draft.nodes.first(where: { $0.id == id }) else {
            throw M02RuleError(description: "Semantic node rejection must retain a real original nodeID")
        }
        try m02Require(!node.origin.spans.isEmpty, "Original node has source attribution available to observer")
        try doc.draft.sources.validate(node.origin)
    }

    static func failureRecord(_ failure: OpenTypeProjectionFailure,
                              in doc: ValidatedNotationDocument) throws -> [String: Any] {
        let original = failure.nodeID.flatMap { id in doc.draft.nodes.first { $0.id == id } }
        return ["code": failure.code.rawValue, "message": failure.message,
                "nodeID": failure.nodeID.map { $0.rawValue as Any } ?? NSNull(),
                // Available source provenance is a derived join, not an E
                // observer Diagnostic or a retroactive E17 attribution.
                "availableOriginalOrigin": try original.map { try m02JSON($0.origin) } ?? NSNull()]
    }
}

private struct M07SourceLedger {
    let directory: URL
    var rows: [[String: Any]] = []

    init(_ lane: String) throws {
        guard let selected = ProcessInfo.processInfo.environment["RHOE_M07_EVIDENCE_DIR"] else {
            throw M02RuleError(description: "Set fresh owned RHOE_M07_EVIDENCE_DIR for M07 checks")
        }
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let allowed = repo.appendingPathComponent("Research/MathML/M07/Evidence").standardizedFileURL.path + "/"
        let base = URL(fileURLWithPath: selected).standardizedFileURL
        try m02Require(base.path.hasPrefix(allowed), "M07 evidence stays in exact owned research tree")
        directory = base.appendingPathComponent(lane)
        try m02Require(!FileManager.default.fileExists(atPath: directory.path), "Never overwrite an attempt")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    mutating func record(_ id: String, _ observed: [String: Any], check: () throws -> Void) throws {
        var row = observed
        row["id"] = id; row["native"] = "notRun"; row["browser"] = "notRun"
        row["CoreAfterNative"] = "notRun"
        var problem: (any Error)?
        do { try check(); row["assertion"] = "passed" }
        catch { problem = error; row["assertion"] = "failed"; row["failure"] = String(describing: error) }
        rows.append(row)
        let data = try JSONSerialization.data(withJSONObject: [
            "kind": "M07 source/Core/projection-only operation; no native processing",
            "rows": rows], options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: directory.appendingPathComponent("outcomes.json"))
        if let problem { throw problem }
    }
}

@Suite(.serialized)
struct CompatibilityExpansionCoreTargetContractTests {












}
