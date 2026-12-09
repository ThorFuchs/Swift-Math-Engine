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

    @Test func frozen58BaseStageCases() throws {
        let bytes = try Data(contentsOf: repo.appendingPathComponent("Research/MathML/M02/FROZEN_PILOT.json"))
        try m02Require(m02SHA(bytes) == "f13f17dd1da82e63dd38a5dacf26f69c66b24382efdd75e658cf8bda94e722dc", "Frozen pilot bytes")
        let pilot = try JSONDecoder().decode(M02Pilot.self, from: bytes)
        try m02Require(pilot.cases.count == 32 && pilot.cases.reduce(0, { $0 + $1.modes.count }) == 58, "Frozen denominators")
        let registry = try RegistrySnapshot.operatorsAndDelimiters(), first = try RegistrySnapshot.firstSlice()
        let compiler = TeXCompiler(registry: registry)
        let exporter = CoreExporter(registry: registry), manualExporter = CoreExporter(registry: first)
        let catalog = try FixtureCatalog.load()
        try FixtureCatalogAdmission.current().validate(catalog)
        let fixtures = Dictionary(uniqueKeysWithValues: catalog.groups.flatMap(\.fixtures).map { ($0.id, $0) })
        var ledger = try M02Ledger("base58")
        for definition in pilot.cases {
            for modeName in definition.modes {
                let mode: MathMode = modeName == "display" ? .display : .inline
                do {
                    if definition.lane == "sourcePositive" || definition.lane == "sourceNegative" {
                        guard let source = definition.source ?? definition.catalogFixtureID.flatMap({ fixtures[$0]?.source }) else {
                            throw M02RuleError(description: "Missing sole-catalogue source")
                        }
                        let request = try CompileRequest(sources: .init(primary: .init(
                            key: .init(documentID: "M02." + definition.id + "." + modeName, revision: 1),
                            text: source, profile: .katex019)), registry: registry.identity, mode: mode)
                        let compiled = try compiler.compile(request)
                        var observation: [String: Any] = ["sourceRequests": 1, "coreRequests": 0,
                            "request": try m02JSON(request), "core": "notRun"]
                        switch compiled {
                        case .notRun:
                            observation["source"] = "notRun"; observation["typed"] = "notRun"
                            try ledger.record(id: definition.id, mode: modeName, observation: observation, document: nil, bundle: nil) {
                                throw M02RuleError(description: "Requested source compilation was not run")
                            }
                        case .compiled(let doc):
                            observation["source"] = "compiled"; observation["typed"] = "validated"
                            if definition.lane == "sourceNegative" {
                                try ledger.record(id: definition.id, mode: modeName, observation: observation, document: doc, bundle: nil) {
                                    throw M02RuleError(description: "Unexpected source acceptance")
                                }
                            } else {
                                let outcome = try exporter.export(doc, target: .candidate2025)
                                let (bundle, coreObservation) = try exportObservation(outcome)
                                observation.merge(coreObservation) { _, new in new }; observation["coreRequests"] = 1
                                try ledger.record(id: definition.id, mode: modeName, observation: observation, document: doc, bundle: bundle) {
                                    let xml = try expectExport(bundle, doc)
                                    try sourceRules(definition.id, xml, doc)
                                    try m02Require(bundle?.stylesheetRevision == "W10.B.Core.opdelim.v1", "Legacy producer")
                                }
                            }
                        case .rejected(let errors):
                            observation["source"] = "rejected"; observation["typed"] = "notRun"
                            observation["sourceDiagnostics"] = try m02JSON(errors)
                            try ledger.record(id: definition.id, mode: modeName, observation: observation, document: nil, bundle: nil) {
                                let expected: Diagnostic.Code = definition.id == "negative:unrepresented-table" ? .unsupportedFeature : .invalidSyntax
                                try m02Require(definition.lane == "sourceNegative" && !errors.isEmpty && errors.allSatisfy { $0.code == expected }, "Exact source rejection")
                                for diagnostic in errors { for span in diagnostic.spans { try request.sources.primary.validate(span) } }
                            }
                        }
                    } else {
                        let doc: ValidatedNotationDocument
                        let selected: CoreExporter
                        if definition.lane == "typedPositive" {
                            doc = try manualPositive(definition.id, mode); selected = manualExporter
                        } else {
                            selected = definition.id == "backend:registry-mismatch" ? exporter : manualExporter
                            switch definition.id {
                            case "backend:source-NUL": doc = try M02Manual.document("x", source: "x\u{0}", id: definition.id)
                            case "backend:node-NUL": doc = try M02Manual.document("\u{0}", id: definition.id)
                            case "backend:registry-mismatch": doc = try M02Manual.document("x", id: definition.id)
                            case "backend:element-budget": doc = try M02Manual.document("x", budgets: .init(drawOperations: 3), id: definition.id)
                            case "backend:escaped-byte-budget": doc = try M02Manual.document(String(repeating: "&", count: 8_388_608 / 5 + 1), id: definition.id)
                            case "backend:unadmitted-variant": doc = try M02Manual.document("1", variant: .bold, role: .number, id: definition.id)
                            default: throw M02RuleError(description: "Unknown frozen backend control")
                            }
                        }
                        let outcome = try selected.export(doc, target: .candidate2025)
                        let (bundle, coreObservation) = try exportObservation(outcome)
                        var observation = coreObservation
                        observation.merge(["sourceRequests": 0, "coreRequests": 1, "source": "notAttemptedManual",
                            "typed": "validated", "contextRationale": "Historical first-slice manual/backend guard control",
                            "exporterRegistry": try m02JSON(selected.registry.identity)]) { _, new in new }
                        try ledger.record(id: definition.id, mode: modeName, observation: observation, document: doc, bundle: bundle) {
                            if definition.lane == "typedPositive" {
                                let xml = try expectExport(bundle, doc)
                                if definition.id.hasPrefix("typed:forced-") {
                                    let fraction = try xml.first("mfrac")
                                    try m02Require(fraction.attributes["displaystyle"] == (definition.id.contains("display") ? "true" : "false")
                                        && fraction.attributes["scriptlevel"] == "0" && fraction.attributes["linethickness"] == "0", "Manual style/bar")
                                } else {
                                    try m02Require(try xml.first("mtext").text.utf8.elementsEqual(doc.draft.nodes[0].kind.atomTextForM02.utf8), "Exact manual token bytes")
                                }
                            } else {
                                let expected: Diagnostic.Code = definition.id == "backend:registry-mismatch" ? .resourceMismatch
                                    : (definition.id == "backend:element-budget" || definition.id == "backend:escaped-byte-budget" ? .resourceExhausted : .unsupportedFeature)
                                let diagnostics: [Diagnostic]
                                switch outcome {
                                case .unsupported(let errors):
                                    try m02Require(expected != .resourceExhausted, "Exhaustion must be failed"); diagnostics = errors
                                case .failed(let errors):
                                    try m02Require(expected == .resourceExhausted, "Only exhaustion is failed"); diagnostics = errors
                                default: throw M02RuleError(description: "Negative published success/unavailable")
                                }
                                try m02Require(diagnostics.map(\.code) == [expected] && diagnostics.allSatisfy { $0.backend == .core }, "Exact Core error")
                                let expectedSpans = definition.id == "backend:source-NUL" || definition.id == "backend:registry-mismatch" ? [] : doc.draft.nodes[0].origin.spans
                                try m02Require(diagnostics[0].spans == expectedSpans, "Exact error origin")
                            }
                        }
                    }
                } catch {
                    try ledger.record(id: definition.id, mode: modeName, observation: ["infrastructureError": String(describing: error)],
                        document: nil, bundle: nil) { throw error }
                }
            }
        }
        try m02Require(ledger.rows.count == 58, "Exactly58 base rows")
        for failure in ledger.failures { Issue.record("\(failure)") }
    }
    @Test func separatelyCountedMiddlePolicyExtension() throws {
        let registry = try RegistrySnapshot.operatorsAndDelimiters(), compiler = TeXCompiler(registry: registry)
        let cases: [(String, String, Int, Int)] = [
            ("exposed", #"\left(a\middle|b\middle\Vert c\right]"#, 20, 0),
            ("grouped", #"\left(a{\middle|}b\right)"#, 0, 0),
            ("nested", #"\left(a\middle|\left[b\middle\Vert c\right]\right)"#, 20, 0),
            ("interior-style", #"\left(a\scriptstyle b\middle|c\right)"#, 0, 0),
            ("explicit-glue", #"\left(a\,\middle|\,b\right)"#, 16, 6),
            ("binary-boundary", #"\left(a+\middle|b\right)"#, 10, 4)
        ]
        var ledger = try M02Ledger("policy")
        for (id, source, oldMu, newMu) in cases {
            for mode in [MathMode.inline, .display] {
                let request = try CompileRequest(sources: .init(primary: .init(
                    key: .init(documentID: "M02.policy." + id + "." + mode.rawValue, revision: 1),
                    text: source, profile: .katex019)), registry: registry.identity, mode: mode)
                guard case .compiled(let doc) = try compiler.compile(request) else {
                    try ledger.record(id: id, mode: mode.rawValue,
                        observation: ["sourceRequests": 1, "coreRequests": 0, "source": "rejected", "request": try m02JSON(request)],
                        document: nil, bundle: nil) { throw M02RuleError(description: "Policy source rejected") }
                    continue
                }
                var legacyBundle: CoreExportBundle?
                for policy in [CoreMiddleSpacing.legacyRelations, .classlessMiddle] {
                    let exporter = CoreExporter(registry: registry, middleSpacing: policy)
                    let (bundle, coreObservation) = try exportObservation(exporter.export(doc, target: .candidate2025))
                    if policy == .legacyRelations { legacyBundle = bundle }
                    var observation = coreObservation
                    observation.merge(["sourceRequests": policy == .legacyRelations ? 1 : 0,
                        "coreRequests": 1, "source": "compiledSharedAcrossPolicies",
                        "policy": policy.rawValue, "request": try m02JSON(request),
                        "expectedMu": policy == .legacyRelations ? oldMu : newMu]) { _, new in new }
                    try ledger.record(id: id + "-" + policy.rawValue, mode: mode.rawValue,
                        observation: observation, document: doc, bundle: bundle) {
                        let xml = try expectExport(bundle, doc)
                        try m02Require(M02XML.mu(xml).reduce(0, +) == (policy == .legacyRelations ? oldMu : newMu), "Independent mu sum")
                        try m02Require(bundle?.stylesheetRevision == (policy == .legacyRelations ? "W10.B.Core.opdelim.v1" : "W12.B.Core.middle.v2"), "Policy producer")
                        try delimiterOwnership(xml, doc)
                        if id == "explicit-glue" { try m02Require(M02XML.mu(xml).filter { $0 == 3 }.count == 2, "Explicit glue survives") }
                        if id == "binary-boundary" {
                            let plus = xml.nodes("mo").first { $0.text == "+" }
                            try m02Require(plus?.attributes["data-effective-atom-class"] == (policy == .legacyRelations ? "ordinary" : "binary"), "Classless binary boundary")
                        }
                    }
                }
                if id == "exposed" {
                    let (bundle, observation) = try exportObservation(CoreExporter(registry: registry).export(doc, target: .candidate2025))
                    var row = observation
                    row["sourceRequests"] = 0; row["coreRequests"] = 1; row["source"] = "compiledSharedDefaultComparison"
                    try ledger.record(id: "default-vs-explicit-legacy", mode: mode.rawValue,
                        observation: row, document: doc, bundle: bundle) {
                        guard let bundle, let legacyBundle else { throw M02RuleError(description: "Default/legacy unavailable") }
                        try m02Require(InspectionEncoding.encode(bundle) == InspectionEncoding.encode(legacyBundle), "Default bytes unchanged")
                    }
                }
            }
        }
        try m02Require(ledger.rows.count == 26, "24 policy exports plus2 default comparisons")
        for failure in ledger.failures { Issue.record("\(failure)") }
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
