import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFixtureKit
import SwiftMathContractFixtures
import SwiftMathTeX
import SwiftMathMathML

@Suite(.serialized)
struct M02CoreTargetContractTests {
    private var repo: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
    private func exportObservation(_ outcome: CoreExportOutcome) throws -> (CoreExportBundle?, [String: Any]) {
        switch outcome {
        case .exported(let bundle):
            return (bundle, ["core": "exported", "coreDiagnostics": try m02JSON(bundle.diagnostics)])
        case .unsupported(let errors):
            return (nil, ["core": "unsupported", "coreDiagnostics": try m02JSON(errors)])
        case .failed(let errors):
            return (nil, ["core": "failed", "coreDiagnostics": try m02JSON(errors)])
        case .unavailable(let errors):
            return (nil, ["core": "unavailable", "coreDiagnostics": try m02JSON(errors)])
        }
    }
    private func expectExport(_ bundle: CoreExportBundle?, _ doc: ValidatedNotationDocument) throws -> M02XMLNode {
        guard let bundle else { throw M02RuleError(description: "Expected exported bundle") }
        try m02Require(InspectionEncoding.encode(bundle.notation) == InspectionEncoding.encode(doc), "Notation retained")
        return try M02XML.validate(bundle)
    }
    private func sourceRules(_ id: String, _ xml: M02XMLNode, _ doc: ValidatedNotationDocument) throws {
        func contains(_ tag: String, _ count: Int = 1) throws {
            try m02Require(xml.nodes(tag).count == count, id + ": " + tag + " count")
        }
        func scripts(_ tag: String, _ base: String, _ lower: String, _ upper: String?) throws {
            let node = try xml.first(tag)
            let expected = [base, lower] + (upper.map { [$0] } ?? [])
            try m02Require(node.children.map(\.content) == expected, id + ": script order/content")
        }
        switch id {
        case "catalog:g00-f01":
            try m02Require(try xml.first("mi").text == "x", "Identifier x")
        case "catalog:g00-f02":
            try m02Require(M02XML.mu(xml) == [4,4,5,5], "Arithmetic TeX class glue")
            try m02Require(xml.nodes("mo").map(\.text) == ["+", "="], "Arithmetic token order")
        case "catalog:g00-f03":
            try contains("mfrac"); try contains("msqrt"); try contains("msup")
            let fraction = try xml.first("mfrac")
            try m02Require(fraction.children[0].content == "1" && fraction.children[1].content == "1+x2", "Fraction child order")
            try m02Require(try xml.first("msup").children.map(\.content) == ["x","2"], "Nested script order")
        case "catalog:g00-f04":
            try contains("msubsup", 2)
            try m02Require(xml.nodes("msubsup").map { $0.children.map(\.content) } == [["x","i","2"],["y","j","3"]], "Combined scripts")
        case "catalog:g00-f05":
            let tag = doc.draft.mode == .display ? "munderover" : "msubsup"
            try scripts(tag, "∑", "n=1", "N")
        case "catalog:g00-f06":
            try scripts("msubsup", "∫", "0", "1")
            try m02Require(M02XML.mu(xml).contains(3), "Integral explicit thin glue")
        case "catalog:g04-f07":
            try m02Require(try xml.first("mroot").children.map(\.content) == ["x+y","3"], "Radicand then index")
        case "catalog:g12-f01":
            try m02Require(xml.nodes("mi").map(\.text) == ["ℝ","ℂ"], "Double-struck logical Unicode")
        case "catalog:g12-f06":
            try m02Require(xml.nodes("mi").map(\.text) == ["\u{1D736}", "\u{1D499}"]
                && xml.nodes("mo").map(\.text) == ["+"], "Independent bold italic alpha/x and plus")
            try m02Require(M02XML.mu(xml) == [4, 4]
                && xml.nodes("mo").first?.attributes["data-effective-atom-class"] == "binary", "Independent bold binary glue/class")
            let fontLeaves = doc.draft.nodes.compactMap { node -> (String, String)? in
                guard let recipe = node.fontRecipe else { return nil }
                return (String(node.id.rawValue), recipe.logicalText)
            }
            for (nodeID, logical) in fontLeaves {
                let element = xml.all.first { $0.attributes["data-node"] == nodeID }
                try m02Require(element?.text.utf8.elementsEqual(logical.utf8) == true, "Declared portable font intent")
            }
            try m02Require(doc.draft.nodes.contains { $0.fontScope == .boldSymbol }, "Bold-symbol typed scope")
        case "catalog:g12-f08":
            let scopes = xml.nodes("mstyle")
            try m02Require(scopes.contains { $0.attributes["displaystyle"] == "true" && $0.attributes["scriptlevel"] == "0" }
                && scopes.contains { $0.attributes["displaystyle"] == "false" && $0.attributes["scriptlevel"] == "1" }, "Explicit style scopes")
        case "probe:forced-both": try scripts("munderover", "∑", "a", "b")
        case "probe:forced-lower": try scripts("munder", "∑", "a", nil)
        case "probe:forced-side": try scripts("msubsup", "∑", "a", "b")
        case "probe:scoped-name":
            try m02Require(xml.nodes("mi").contains { $0.text == "log" && $0.attributes["mathvariant"] == "normal" }, "Upright scoped function")
            try m02Require(xml.nodes("mi").contains { $0.text == "\u{1D465}" }, "Scoped logical italic x")
        case "probe:authored-name":
            for token in ["a","-","b","*","c"] {
                try m02Require(xml.nodes("mi").contains { $0.text == token && $0.attributes["mathvariant"] == "normal" }, "Normalized name " + token)
            }
            try m02Require(xml.nodes("mo").contains { $0.text == "\u{2061}" }, "Function application")
        case "probe:null-middle":
            try m02Require(xml.nodes("mspace").contains { $0.attributes["data-null-policy"] == "texNullSpace" && $0.attributes["width"] == "0.12em" }, "Automatic null spacing")
            try delimiterOwnership(xml, doc)
        case "probe:grouped-middle":
            let markers = xml.all.filter { $0.attributes["data-delimiter-side"] == "middle" }
            try m02Require(markers.count == 2 && markers.filter { $0.attributes["minsize"] == "1.2em" && $0.attributes["maxsize"] == "1.2em" }.count == 1, "Grouped marker sizing")
            try delimiterOwnership(xml, doc)
        case "probe:fixed-null":
            try m02Require(xml.nodes("mo").contains { $0.attributes["minsize"] == "1.8em" && $0.attributes["maxsize"] == "1.8em" }, "Bigl fixed size")
            try m02Require(xml.nodes("mspace").contains { $0.attributes["width"] == "0em" && $0.attributes["data-null-policy"] == "zero" }, "Fixed null")
        default: throw M02RuleError(description: "Unmapped frozen source rule " + id)
        }
    }
    private func delimiterOwnership(_ xml: M02XMLNode, _ doc: ValidatedNotationDocument) throws {
        let byID = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
        for node in doc.draft.nodes {
            guard let marker = node.delimiterIntent, case .automatic(let owner, let participates) = marker.size else { continue }
            try m02Require(byID[owner]?.fenceIntent != nil, "Nearest fence owner exists")
            guard let emitted = xml.all.first(where: { $0.attributes["data-node"] == String(node.id.rawValue) }) else {
                throw M02RuleError(description: "Missing marker")
            }
            if marker.side == .middle && !participates && !marker.definition!.logicalText.isEmpty {
                try m02Require(emitted.attributes["minsize"] == "1.2em" && emitted.attributes["maxsize"] == "1.2em", "Nonparticipating middle")
            }
            try doc.draft.sources.validate(node.origin)
        }
    }
    private func manualPositive(_ id: String, _ mode: MathMode) throws -> ValidatedNotationDocument {
        if id == "typed:escaping" {
            let text = "<&\"'\t\r\n<script onload=\"x\">😀</script>"
            return try M02Manual.document(text, source: "x" + text, recipeID: text, mode: mode, id: id)
        }
        if id == "typed:supplementary" {
            let text = "😀𝕜e\u{301}é"
            return try M02Manual.document(text, source: text, recipeID: text, mode: mode, id: id)
        }
        let fixed = try ContractFixtures.notation(fixtureID: "g00-f03")
        var nodes = fixed.draft.nodes
        guard let index = nodes.firstIndex(where: { $0.id == fixed.draft.root }),
              case .fraction(let numerator, let denominator, _, _) = nodes[index].kind else {
            throw M02RuleError(description: "Manual fraction contract changed")
        }
        let style: FractionStyle = id == "typed:forced-display-fraction" ? .display : .text
        let old = nodes[index]
        nodes[index] = .init(id: old.id, kind: .fraction(numerator: numerator, denominator: denominator, style: style, bar: false), origin: old.origin)
        return try .init(.init(sources: fixed.draft.sources, registry: fixed.draft.registry, mode: mode,
            producer: .manualContractFixture(id: id), root: fixed.draft.root, nodes: nodes))
    }


    @Test func exactResourceBoundaryExtension() throws {
        let first = try RegistrySnapshot.firstSlice(), exporter = CoreExporter(registry: first)
        var ledger = try M02Ledger("boundaries")
        let small = try M02Manual.document("x", budgets: .init(drawOperations: 4), id: "M02.boundary.elements")
        let (smallBundle, smallObservation) = try exportObservation(exporter.export(small, target: .candidate2025))
        var smallRow = smallObservation
        smallRow.merge(["sourceRequests": 0, "coreRequests": 1, "source": "notAttemptedManual",
            "intendedGuard": "exactElementLimit", "elementLimit": 4]) { _, new in new }
        try ledger.record(id: "elements-exact4", mode: "inline", observation: smallRow,
            document: small, bundle: smallBundle) {
            let xml = try expectExport(smallBundle, small)
            try m02Require(xml.all.count == 4, "Exact element success; frozen budget3 is failure-next")
        }
        let boundaryID = "M02.boundary.bytes", seed = try M02Manual.document("x", id: "M02.boundary.bytes")
        let envelope = try M02Manual.envelopeBytes(seed), available = 8_388_608 - envelope
        try m02Require(available > 0 && envelope > 0, "Independent envelope calculation")
        let ampersands = available / 5, remainder = available % 5
        let payload = String(repeating: "&", count: ampersands) + String(repeating: "x", count: remainder)
        for extra in [0, 1] {
            let value = payload + (extra == 0 ? "" : "x"), doc = try M02Manual.document(payload + (extra == 0 ? "" : "x"), id: boundaryID)
            let fragmentBytes = ampersands * 5 + remainder + extra
            try m02Require(fragmentBytes < 8_388_608, "Individual fragment does not hit cap first")
            let outcome = try exporter.export(doc, target: .candidate2025)
            let (bundle, observation) = try exportObservation(outcome)
            var row = observation
            row.merge(["sourceRequests": 0, "coreRequests": 1, "source": "notAttemptedManual",
                "intendedGuard": "finalOutputAppend", "independentEnvelopeBytes": envelope,
                "escapedFragmentBytes": fragmentBytes, "unescapedPayloadBytes": value.utf8.count,
                "expectedOutputBytes": 8_388_608 + extra]) { _, new in new }
            try ledger.record(id: extra == 0 ? "escaped-output-exact-cap" : "escaped-output-cap-plus1",
                mode: "inline", observation: row, document: doc, bundle: bundle) {
                if extra == 0 {
                    _ = try expectExport(bundle, doc)
                    try m02Require(bundle?.markup.utf8.count == 8_388_608, "Exact UTF8 cap success")
                } else {
                    guard case .failed(let errors) = outcome else { throw M02RuleError(description: "Cap+1 must fail without partial bundle") }
                    try m02Require(errors.map(\.code) == [.resourceExhausted] && errors[0].spans == doc.draft.nodes[0].origin.spans, "Final append exhaustion/origin")
                }
            }
        }
        try m02Require(ledger.rows.count == 3, "Three boundary calls separately counted")
        for failure in ledger.failures { Issue.record("\(failure)") }
    }

    @Test func independentXMLCheckerNegativeControls() throws {
        let open = #"<math xmlns="http://www.w3.org/1998/Math/MathML"><semantics>"#
        let end = #"<annotation encoding="application/x-tex">x</annotation></semantics></math>"#
        let controls: [(String, String)] = [
            ("foreign-namespace", #"<math xmlns="urn:foreign"><semantics><mi>x</mi>"# + end),
            ("wrong-arity", open + "<msup><mi>x</mi></msup>" + end),
            ("event-attribute", open + #"<mi onclick="run()">x</mi>"# + end),
            ("child-root-metadata", open + #"<mi data-registry="misplaced">x</mi>"# + end),
            ("misplaced-mu", open + #"<mi data-tex-mu="3">x</mi>"# + end),
            ("doctype", #"<!DOCTYPE math SYSTEM "https://example.invalid/not-fetched.dtd">"# + open + "<mi>x</mi>" + end),
            ("processing-instruction", "<?m02 ignored?>" + open + "<mi>x</mi>" + end)
        ]
        var ledger = try M02Ledger("checker-controls")
        for (id, markup) in controls {
            try ledger.record(id: id, mode: "checkerOnly",
                observation: ["sourceRequests": 0, "coreRequests": 0, "source": "notRun", "core": "notRun", "controlMarkup": markup],
                document: nil, bundle: nil) {
                var rejected = false
                do { try M02XML.validate(M02XML.parse(markup)) } catch { rejected = true }
                try m02Require(rejected, "Independent checker rejects " + id)
            }
        }
        for failure in ledger.failures { Issue.record("\(failure)") }
    }
}
private extension NotationKind {
    var atomTextForM02: String { if case .atom(let text, _, _, _) = self { text } else { "" } }
}
