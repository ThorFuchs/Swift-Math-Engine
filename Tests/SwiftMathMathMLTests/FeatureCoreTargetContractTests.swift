import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

// M05 only. E87d31b/Bbb28ab5d1 delegate this fifth file, not a new helper
// or any emitter. W16 allowances never change the four historical checkers.
private enum M05FeatureXML {
    static let policy = "W16.Core.features.target.v1"
    static let producer = "W16.B.Core.features.v1"
    static let sourceProducer = "W16.B.TeX.features.v1"
    static let dotlessSourceProducer = "W16.B.TeX.features-dotless.v1"
    static let primaryDigest = "e80c9efe98db136298512a12597e6cb04a233af93817ddf8565750317a12b363"
    static let stretchDigest = "36b3a57e2f8cd4770533e283622bb718a88206dc486d586ffcbdbea07f1a8200"
    static let dotlessDigest = "cebd4fe1d6a8631ac0daa31597683a6358f765cf4f0a4e0d98d24bb7ef0e19f2"
    // Fixed from complete pinned macro definitions, not learned from compiler output.
    static let dotless: [String: (physical: String, logical: String, target: String, line: Int)] = [
        "\\imath": ("\u{E131}", "\u{0131}", "\\@imath", 788),
        "\\jmath": ("\u{E237}", "\u{0237}", "\\@jmath", 789)]
    static let widths: Set<String> = ["0em", "0.12em", "0.166666666667em", "0.195166666667em", "0.222222222222em", "0.245333333333em", "0.260222222222em", "0.277777777778em", "0.325277777778em", "0.327111111111em", "0.408888888889em", "0.5em", "1em", "2em"]
    // Independent fixed pin/E-B policy values, never learned from exporter output.
    static let carriers: [DecorationKind: (String, Bool)] = [
        .acute: ("\u{02CA}", false), .grave: ("\u{02CB}", false), .ddot: ("\u{00A8}", false),
        .tilde: ("~", false), .bar: ("\u{02C9}", false), .breve: ("\u{02D8}", false),
        .check: ("\u{02C7}", false), .hat: ("^", false), .vec: ("\u{20D7}", false),
        .dot: ("\u{02D9}", false), .mathring: ("\u{02DA}", false), .widecheck: ("\u{02C7}", true),
        .widehat: ("^", true), .widetilde: ("~", true), .overline: ("\u{203E}", true),
        .underline: ("\u{203E}", true), .overbrace: ("\u{23DE}", true), .underbrace: ("\u{23DF}", true)
    ]
    static func carrierAttributes(_ stretchy: Bool) -> [String: String] {
        ["stretchy": stretchy ? "true" : "false", "form": "postfix", "lspace": "0em", "rspace": "0em", "largeop": "false", "movablelimits": "false"]
    }
    static func atomText(_ id: NodeID, in doc: ValidatedNotationDocument) -> String {
        let nodes = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
        var stack = [id], result = ""
        while let next = stack.popLast(), let node = nodes[next] {
            if case .atom(let text, _, _, _) = node.kind { result += text }
            else { stack.append(contentsOf: node.kind.children.reversed()) }
        }
        return result
    }
    static func semanticChildren(_ owner: M02XMLNode) -> [String] {
        var stack = Array(owner.children.reversed()), result: [String] = []
        while let node = stack.popLast() {
            if let id = node.attributes["data-node"] { result.append(id) }
            else { stack.append(contentsOf: node.children.reversed()) }
        }
        return result
    }
    static func syntax(_ markup: String, work: Int = 65_536) throws -> M02XMLNode {
        try m02Require(markup.utf8.count <= 8_388_608, "Feature XML byte ceiling")
        let root = try M02XML.parse(markup)
        try m02Require(root.name == "math" && root.children.map(\.name) == ["semantics"], "Feature envelope")
        let semantics = root.children[0]
        try m02Require(semantics.children.count == 2 && semantics.children[1].name == "annotation", "Presentation then inert source annotation")
        try m02Require(semantics.children[0].all.allSatisfy { !["math", "semantics", "annotation"].contains($0.name) }, "No nested envelope")
        let all = root.all
        try m02Require(all.count <= work, "Feature generated element budget")
        var parents: [ObjectIdentifier: String] = [:], ids = Set<String>()
        for parent in all { for child in parent.children { parents[ObjectIdentifier(child)] = parent.name } }
        for node in all {
            let tables: [String: Set<String>] = ["mtable": [], "mtr": [], "mtd": ["style"]]
            guard let local = M02XML.allowed[node.name] ?? tables[node.name] else { throw M02RuleError(description: "Unapproved feature XML tag " + node.name) }
            try m02Require((node.attributes["data-node"] == nil) == (node.attributes["data-origin"] == nil), "Paired identity/origin")
            if let id = node.attributes["data-node"] { try m02Require(ids.insert(id).inserted, "Unique semantic XML identity") }
            for (key, value) in node.attributes {
                if key == "xmlns" { try m02Require(node === root && value == M02XML.namespace, "Exact namespace"); continue }
                try m02Require(!key.contains(":"), "No namespaced attribute")
                try m02Require(local.contains(key) || (M02XML.dataNames.contains(key) && M02XML.permitsData(key, on: node)) || ["displaystyle", "scriptlevel"].contains(key), "Unapproved feature attribute " + key)
                switch key {
                case "display": try m02Require(["inline", "block"].contains(value), "Mode")
                case "encoding": try m02Require(value == "application/x-tex", "Inert source encoding")
                case "accent", "accentunder", "displaystyle", "fence", "separator", "stretchy", "symmetric", "largeop", "movablelimits":
                    try m02Require(["true", "false"].contains(value), "Boolean feature attribute")
                case "scriptlevel": try m02Require(["0", "1", "2"].contains(value), "Finite style level")
                case "mathvariant": try m02Require(node.name == "mi" && value == "normal", "Finite normal mi")
                case "form": try m02Require(["prefix", "infix", "postfix"].contains(value), "Finite operator form")
                case "lspace", "rspace": try m02Require(value == "0em", "No extra operator spacing")
                case "minsize", "maxsize": try m02Require(["1.2em", "1.8em", "2.4em", "3em"].contains(value), "Inherited fixed delimiter sizes")
                case "linethickness": try m02Require(value == "0", "Primary finite no-bar only")
                case "width": try m02Require(widths.contains(value), "Frozen inherited finite widths")
                case "style": try m02Require(node.name == "mtd" && ["text-align:left", "text-align:center", "text-align:right"].contains(value), "Inherited cell alignment only")
                default: break
                }
            }
            if M02XML.tokenNames.contains(node.name) || ["annotation", "mspace"].contains(node.name) { try m02Require(node.children.isEmpty, "Leaf arity") }
            else { try m02Require(node.text.isEmpty, "No structural raw text") }
            let arities = ["mfrac": 2, "mroot": 2, "msub": 2, "msup": 2, "msubsup": 3, "mover": 2, "munder": 2, "munderover": 3]
            if let n = arities[node.name] { try m02Require(node.children.count == n, "Feature structural arity") }
            if node.name == "mtable" { try m02Require(node.children.allSatisfy { $0.name == "mtr" }, "Table rows") }
            if node.name == "mtr" { try m02Require(parents[ObjectIdentifier(node)] == "mtable" && node.children.allSatisfy { $0.name == "mtd" }, "Row ownership") }
            if node.name == "mtd" { try m02Require(parents[ObjectIdentifier(node)] == "mtr", "Cell ownership") }
            if M02XML.tokenNames.contains(node.name) {
                try m02Require(!node.text.unicodeScalars.contains { (0xE000...0xF8FF).contains($0.value) || (0xF0000...0xFFFFD).contains($0.value) || (0x100000...0x10FFFD).contains($0.value) }, "No physical PUA")
            }
            if node.name == "mo" { try m02Require(node.attributes["lspace"] == "0em" && node.attributes["rspace"] == "0em", "Exact mo spacing") }
        }
        return root
    }
    static func carrier(_ owner: M02XMLNode, kind: DecorationKind) throws {
        guard let (text, stretchy) = carriers[kind] else { throw M02RuleError(description: "Unreviewed feature carrier") }
        let below = [.underline, .underbrace].contains(kind)
        try m02Require(owner.name == (below ? "munder" : "mover") && owner.children.count == 2, "Decoration placement/arity")
        try m02Require(owner.attributes[below ? "accentunder" : "accent"] == "true", "Decoration carrier accent flag, including bare brace")
        let generated = owner.children[1]
        try m02Require(generated.name == "mo" && generated.text.utf8.elementsEqual(text.utf8) && generated.children.isEmpty, "Closed logical carrier")
        try m02Require(generated.attributes == carrierAttributes(stretchy), "Anonymous exact carrier attrs; no fake semantic node")
    }
    static func forcedFractionStyle(_ body: M02XMLNode, style: FeatureFractionStyle) throws {
        if style == .display || style == .text {
            try m02Require(body.name == "mfrac" && body.attributes["displaystyle"] == (style == .display ? "true" : "false") && body.attributes["scriptlevel"] == "0", "Exact local forced style on mfrac")
        }
    }
    static func dotlessBindings(_ doc: ValidatedNotationDocument, names: [String]) throws {
        let atoms = doc.draft.nodes.filter { node in
            guard case .atom = node.kind else { return false }
            return node.origin.expansions.contains { dotless[$0.macroName] != nil }
        }
        try m02Require(atoms.count == names.count, "Every literal alias has one real atom")
        for (node, name) in zip(atoms, names) {
            guard let fixed = dotless[name], case .atom(let text, let role, let atomClass, let variant) = node.kind else { throw M02RuleError(description: "Finite dotless atom") }
            let expansions = node.origin.expansions.filter { dotless[$0.macroName] != nil }
            try m02Require(expansions.count == 1, "One finite alias authority per atom")
            let expansion = expansions[0]
            guard let definition = expansion.pinnedDefinition else { throw M02RuleError(description: "Complete pinned dual-output definition") }
            try m02Require(expansion.macroName == name && expansion.definition == nil && definition.recipe == .dualOutputDotless && definition.macroName == name && definition.target == fixed.target && definition.path == "src/macros.ts" && definition.blobSHA == "02532b2d49256c9c55a5c9ad88c2d0735ee1b58f" && definition.line == fixed.line, "Exact finite pinned authority")
            try m02Require(definition.replacement.text.utf8.elementsEqual(("\\html@mathml{" + fixed.target + "}{" + fixed.logical + "}").utf8) && definition.text == fixed.physical && definition.coreText == fixed.logical, "Full pinned expansion, separate physical/logical branches")
            try m02Require(try doc.draft.sources.primary.slice(expansion.invocation).utf8.elementsEqual(name.utf8), "Original invocation spelling, not replacement source coordinates")
            try m02Require(node.origin.spans.contains(expansion.invocation) && text == fixed.physical && role == .identifier && atomClass == .ordinary && variant == .italic, "Original real alias atom/origin")
            if let recipe = node.fontRecipe {
                try m02Require(recipe.source.text == fixed.physical && recipe.source.coreText == fixed.logical && recipe.source.compatibilityFace == .mathItalic && recipe.logicalText == fixed.logical && recipe.physicalFace == .mathItalic && recipe.physicalScalar == fixed.physical.unicodeScalars.first!.value, "Font wrapper preserves pinned physical invariance")
            } else {
                try m02Require(node.compatibilityFace == .mathItalic && node.coreText == fixed.logical, "Pinned physical face and logical Core text")
            }
        }
    }
    static func bundle(_ bundle: CoreExportBundle, expected: ValidatedNotationDocument) throws -> M02XMLNode {
        try m02Require(try InspectionEncoding.encode(bundle.notation) == InspectionEncoding.encode(expected), "Original notation retained byte-exactly")
        let doc = bundle.notation
        try m02Require(doc.schemaVersion == 8 && doc.draft.atomContractRevision == "W16.FEATURES.v1", "Exact feature contract")
        let registry = doc.draft.registry
        try m02Require((registry.revision == "E16.features-primary.v1" && registry.digest.hex == primaryDigest) || (registry.revision == "E16.features-stretch.v1" && registry.digest.hex == stretchDigest) || (registry.revision == "E16.features-primary-dotless.v1" && registry.digest.hex == dotlessDigest), "Exact finite feature registry")
        try m02Require(bundle.stylesheetRevision == producer && bundle.coreSnapshot == .candidate2025 && bundle.css.isEmpty && bundle.resourceDependencies.isEmpty, "Exact Core producer/target/empty closure")
        let root = try syntax(bundle.markup, work: doc.budgets.drawOperations), source = doc.draft.sources.primary
        try m02Require(root.attributes["display"] == (doc.draft.mode == .display ? "block" : "inline") && root.attributes["data-registry"] == registry.revision && root.attributes["data-registry-sha256"] == registry.digest.hex && root.attributes["data-source-profile"] == source.profile.rawValue, "Root source/context binding")
        try m02Require(try root.first("annotation").text.utf8.elementsEqual(source.text.utf8), "Exact source UTF8, not canonical String equality")
        let linked = root.all.filter { $0.attributes["data-node"] != nil }
        try m02Require(linked.count == doc.draft.nodes.count, "Exactly one semantic owner per real typed node")
        let elements = Dictionary(uniqueKeysWithValues: linked.map { ($0.attributes["data-node"]!, $0) })
        func element(_ id: NodeID) throws -> M02XMLNode {
            guard let value = elements[String(id.rawValue)] else { throw M02RuleError(description: "Missing actual node") }; return value
        }
        let features = doc.draft.nodes.filter { $0.decorationIntent != nil || $0.generalizedFractionIntent != nil }
        if !features.isEmpty {
            let warnings = bundle.diagnostics.filter { $0.code == .fidelityLoss && $0.severity == .warning && $0.backend == .core && $0.featureID == "core-features" }
            try m02Require(!warnings.isEmpty, "Required explicit core-features warning, not inherited table warning")
            var remainingSpans = doc.budgets.tokens
            for warning in warnings {
                try m02Require(!warning.spans.isEmpty && warning.spans.count <= remainingSpans && warning.sourceProfile == source.profile, "Budgeted actual feature warning spans/profile")
                remainingSpans -= warning.spans.count
                try doc.draft.sources.validate(.init(spans: warning.spans))
                let message = warning.message.lowercased()
                try m02Require(["logical", "font", "stretch", "skew", "attachment", "native", "browser", "accessibility", "physical", "unverified"].allSatisfy { message.contains($0) }, "Feature warning qualifications")
                try m02Require(warning.message.contains(policy), "Exact finite policy warning")
            }
        }
        for node in doc.draft.nodes {
            let xml = try element(node.id)
            let origin = try JSONDecoder().decode(NotationOrigin.self, from: Data((xml.attributes["data-origin"] ?? "").utf8))
            try m02Require(try InspectionEncoding.encode(origin) == InspectionEncoding.encode(node.origin), "Exact node/origin binding")
            try doc.draft.sources.validate(origin)
            try m02Require(semanticChildren(xml) == node.kind.children.map { String($0.rawValue) }, "Every typed containment edge/order survives anonymous wrappers")
            if let decoration = node.decorationIntent {
                guard case .group(let base) = node.kind else { throw M02RuleError(description: "Decoration has real base") }
                try carrier(xml, kind: decoration.kind)
                try m02Require(xml.children[0] === (try element(base)), "Actual base first, no duplicate/fake child")
            }
            if let fraction = node.generalizedFractionIntent {
                guard case .fraction(let numerator, let denominator, _, _) = node.kind else { throw M02RuleError(description: "Fraction shape") }
                let binomial = [.binom, .dbinom, .tbinom].contains(fraction.command)
                try m02Require(fraction.command.isPrimary, "Stretch fraction needs separate finite policy")
                let body: M02XMLNode
                if binomial {
                    try m02Require(xml.name == "mrow" && xml.children.count == 3, "Binomial owning row")
                    for (fence, text, form) in [(xml.children[0], "(", "prefix"), (xml.children[2], ")", "postfix")] {
                        try m02Require(fence.name == "mo" && fence.text == text && fence.attributes == ["fence":"true", "stretchy":"true", "symmetric":"true", "form":form, "lspace":"0em", "rspace":"0em"], "Anonymous finite binomial fence")
                    }
                    body = xml.children[1]
                    try m02Require(body.attributes["data-node"] == nil && body.attributes["data-origin"] == nil && body.attributes["linethickness"] == "0", "Anonymous no-bar mfrac")
                } else { body = xml; try m02Require(body.attributes["linethickness"] == nil, "Default fraction bar retained") }
                try m02Require(body.name == "mfrac" && body.children.count == 2 && body.children[0] === (try element(numerator)) && body.children[1] === (try element(denominator)), "Exact numerator/denominator order")
                // The adopted E87/Bbb recipe assigns style to mfrac. For a
                // binomial, xml owns semantics while the anonymous body owns style.
                try forcedFractionStyle(body, style: fraction.style)
            }
            if case .scripts(let base, let lower, let upper, let placement) = node.kind, placement != .operatorDefault {
                let tag = placement == .limits ? (lower == nil ? "mover" : upper == nil ? "munder" : "munderover") : (lower == nil ? "msup" : upper == nil ? "msub" : "msubsup")
                let ids = [base] + (lower.map { [$0] } ?? []) + (upper.map { [$0] } ?? [])
                try m02Require(xml.name == tag && xml.children.compactMap { $0.attributes["data-node"] } == ids.map { String($0.rawValue) }, "Real script child order/placement")
                if placement == .limits {
                    if lower != nil { try m02Require(xml.attributes["accentunder"] == "false", "Semantic lower label is not accent") }
                    if upper != nil { try m02Require(xml.attributes["accent"] == "false", "Semantic upper label is not accent") }
                }
            }
            if case .atom(let text, _, _, _) = node.kind, node.operatorIntent == nil, node.operatorNameAtom == nil {
                let logical = node.fontRecipe?.logicalText ?? node.coreText ?? text
                try m02Require(xml.content.utf8.elementsEqual(logical.utf8), "Core retains typed logical atom text, not physical glyph text")
            }
        }
        return root
    }
}

private struct M05FeatureLedger {
    let directory: URL
    let lane: String
    var rows: [[String: Any]] = []
    init(_ lane: String) throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard let path = ProcessInfo.processInfo.environment["RHOE_M05_EVIDENCE_DIR"] else { throw M02RuleError(description: "Set fresh owned RHOE_M05_EVIDENCE_DIR") }
        let base = URL(fileURLWithPath: path).standardizedFileURL
        try m02Require(base.path.hasPrefix(repo.appendingPathComponent("Research/MathML/M05/Evidence").standardizedFileURL.path + "/"), "M05 evidence only")
        self.lane = lane; directory = base.appendingPathComponent(lane)
        try m02Require(!FileManager.default.fileExists(atPath: directory.path), "Preserve every original attempt")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    mutating func record(_ id: String, _ fields: [String: Any], doc: ValidatedNotationDocument? = nil, bundle: CoreExportBundle? = nil, check: (() throws -> Void)? = nil) throws {
        let stem = String(format: "%03d", rows.count)
        var row = fields; row["id"] = id; row["lane"] = lane; row["artifactStem"] = stem
        row["nativeCalls"] = 0; row["browserCalls"] = 0; row["layout"] = "notRun"
        if let doc { let data = try InspectionEncoding.encode(doc); try data.write(to: directory.appendingPathComponent(stem + ".notation.json"), options: .atomic); row["notationSHA256"] = m02SHA(data) }
        if let bundle { let data = try InspectionEncoding.encode(bundle); try data.write(to: directory.appendingPathComponent(stem + ".core-bundle.json"), options: .atomic); row["bundleSHA256"] = m02SHA(data); row["producer"] = bundle.stylesheetRevision }
        if let check { do { try check(); row["assertion"] = "passed" } catch { row["assertion"] = "failed"; row["failure"] = String(describing: error) } }
        else { row["assertion"] = "recorded" }
        rows.append(row)
        try JSONSerialization.data(withJSONObject: ["policy": M05FeatureXML.policy, "rows": rows], options: [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]).write(to: directory.appendingPathComponent("outcomes.json"), options: .atomic)
    }
    func finish() throws { try m02Require(!rows.contains { $0["assertion"] as? String == "failed" }, "M05 failed rows retained in " + directory.path) }
}

private enum M05FeatureManual {
    static func decoration(_ kind: DecorationKind = .hat, registry: RegistrySnapshot, mode: MathMode = .inline, items: Int? = nil, nucleus: DecorationNucleus = .character, recipe: String? = nil) throws -> NotationDraft {
        let source = SourceDocument(key: .init(documentID: "M05.manual." + kind.rawValue, revision: 1), text: "Manual typed provenance only: \\hat{x} 0pt", profile: .katex019)
        let origin = NotationOrigin(spans: [try source.span(0..<source.text.utf8.count)])
        let leaf = NotationNode(id: .init(rawValue: 1), kind: .atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin)
        let root = NotationNode(id: .init(rawValue: 0), kind: .group(leaf.id), origin: .init(spans: origin.spans, recipeID: recipe ?? FeatureContract.decorationRecipeID(kind)), decorationIntent: .init(kind: kind, nucleus: nucleus, wideSourceItems: items))
        return try .init(sources: .init(primary: source), registry: registry.identity, mode: mode, producer: .manualContractFixture(id: "M05.independent.feature"), root: root.id, nodes: [root, leaf], atomContractRevision: FeatureContract.revision)
    }
    static func fraction(_ command: FeatureFractionCommand, registry: RegistrySnapshot, style: FeatureFractionStyle, thickness: FractionThickness, explicitOrigin: Bool = false, left: String? = nil, right: String? = nil) throws -> NotationDraft {
        let base = try decoration(registry: registry), source = base.sources.primary
        let origin = NotationOrigin(spans: [try source.span(0..<source.text.utf8.count)])
        let a = NotationNode(id: .init(rawValue: 1), kind: .atom(text: "a", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin)
        let b = NotationNode(id: .init(rawValue: 2), kind: .atom(text: "b", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin)
        let root = NotationNode(id: .init(rawValue: 0), kind: .fraction(numerator: a.id, denominator: b.id, style: style.legacyStyle, bar: thickness.hasBar), origin: .init(spans: origin.spans, recipeID: FeatureContract.fractionRecipeID(command)), generalizedFractionIntent: .init(command: command, style: style, thickness: thickness, thicknessOrigin: explicitOrigin ? origin : nil, leftDelimiterID: left, rightDelimiterID: right))
        return .init(sources: base.sources, registry: registry.identity, mode: .inline, producer: .manualContractFixture(id: "M05.independent.fraction"), root: root.id, nodes: [root, a, b], atomContractRevision: FeatureContract.revision)
    }
    static func aggregateThickness(registry: RegistrySnapshot) throws -> NotationDraft {
        let seed = try decoration(registry: registry), origin = seed.nodes[1].origin
        let repeated = NotationOrigin(spans: Array(repeating: origin.spans[0], count: 6))
        var nodes = [NotationNode(id: .init(rawValue: 0), kind: .row([.init(rawValue: 1), .init(rawValue: 4)]), origin: origin)]
        for index in [UInt32(1), UInt32(4)] {
            let a = NodeID(rawValue: index + 1), b = NodeID(rawValue: index + 2)
            nodes.append(.init(id: .init(rawValue: index), kind: .fraction(numerator: a, denominator: b, style: .inherited, bar: false), origin: .init(spans: origin.spans, recipeID: FeatureContract.fractionRecipeID(.genfrac)), generalizedFractionIntent: .init(command: .genfrac, style: .inherited, thickness: .explicit(.init(value: 0, unit: .pt)), thicknessOrigin: repeated)))
            for id in [a, b] { nodes.append(.init(id: id, kind: .atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin)) }
        }
        return .init(sources: seed.sources, registry: registry.identity, mode: .inline, producer: .manualContractFixture(id: "M05.aggregate-thickness-origin"), root: .init(rawValue: 0), nodes: nodes, atomContractRevision: FeatureContract.revision)
    }
}

@Suite(.serialized)
struct M05FeatureCoreTargetContractTests {
    private func export(_ id: String, doc: ValidatedNotationDocument, exporter: CoreExporter, ledger: inout M05FeatureLedger, rejection: Diagnostic.Code? = nil) throws -> CoreExportBundle? {
        let outcome: CoreExportOutcome
        do { outcome = try exporter.export(doc, target: .candidate2025) }
        catch { try ledger.record(id, ["sourceCalls":0, "manualTypedAttempts":0, "CoreCalls":1, "thrown":String(describing:error)], doc: doc, check: { throw error }); return nil }
        let bundle: CoreExportBundle?
        if case .exported(let value) = outcome { bundle = value } else { bundle = nil }
        try ledger.record(id, ["sourceCalls":0, "manualTypedAttempts":0, "CoreCalls":1, "outcome":try m02JSON(outcome)], doc: doc, bundle: bundle) {
            if let rejection {
                let diagnostics: [Diagnostic]
                if rejection == .resourceExhausted {
                    guard case .failed(let errors) = outcome else { throw M02RuleError(description: "Expected failed resource bound, no partial bundle") }
                    diagnostics = errors
                } else {
                    guard case .unsupported(let errors) = outcome else { throw M02RuleError(description: "Expected unsupported, no partial bundle") }
                    diagnostics = errors
                }
                try m02Require(diagnostics.contains { $0.backend == .core && $0.severity == .error && $0.code == rejection }, "Exact Core rejection class")
                if rejection == .unsupportedFeature {
                    let errors = diagnostics.filter { $0.code == .unsupportedFeature && $0.severity == .error }
                    try m02Require(errors.allSatisfy { !$0.spans.isEmpty && $0.sourceProfile == doc.draft.sources.primary.profile }, "Unsupported feature keeps original source qualification")
                    for error in errors { try doc.draft.sources.validate(.init(spans: error.spans)) }
                }
            } else {
                guard let bundle else { throw M02RuleError(description: "Expected actual primary export") }
                _ = try M05FeatureXML.bundle(bundle, expected: doc)
            }
        }
        return bundle
    }
    private func source(_ id: String, _ text: String, mode: MathMode, registry: RegistrySnapshot, ledger: inout M05FeatureLedger, kind: DecorationKind? = nil, fraction: FeatureFractionCommand? = nil, mixed: Bool = false, sourceProducer: String = M05FeatureXML.sourceProducer, compiler: TeXCompiler? = nil, additional: ((ValidatedNotationDocument) throws -> Void)? = nil) throws {
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "M05.source." + id + "." + mode.rawValue, revision: 1), text: text, profile: .katex019)), registry: registry.identity, mode: mode)
        let compilation: CompileOutcome
        do { compilation = try (compiler ?? TeXCompiler(registry: registry)).compile(request) }
        catch { try ledger.record(id, ["sourceCalls":1, "manualTypedAttempts":0, "CoreCalls":0, "request":try m02JSON(request), "thrown":String(describing:error)], check: { throw error }); return }
        let doc: ValidatedNotationDocument?
        if case .compiled(let value) = compilation { doc = value } else { doc = nil }
        try ledger.record(id, ["sourceCalls":1, "manualTypedAttempts":0, "CoreCalls":0, "request":try m02JSON(request), "compilation":try m02JSON(compilation)], doc: doc) {
            guard let doc else { throw M02RuleError(description: "Primary source did not compile") }
            try m02Require(doc.draft.sources == request.sources && doc.draft.registry == request.registry && doc.draft.mode == mode && doc.draft.producer == .compatibilityCompiler(revision: sourceProducer), "Actual source/request/compiler binding")
            if let kind {
                let matching = doc.draft.nodes.filter { $0.decorationIntent?.kind == kind }
                try m02Require(matching.count == 1, "Exactly one requested primary decoration")
                guard case .group(let base) = matching[0].kind else { throw M02RuleError(description: "Real source base") }
                try m02Require(M05FeatureXML.atomText(base, in: doc) == "x", "Independent direct-source nucleus text")
            }
            if let fraction {
                let matching = doc.draft.nodes.filter { $0.generalizedFractionIntent?.command == fraction }
                try m02Require(matching.count == 1, "Exactly one requested primary fraction")
                guard case .fraction(let a, let b, _, _) = matching[0].kind else { throw M02RuleError(description: "Real source fraction") }
                try m02Require(M05FeatureXML.atomText(a, in: doc) == "a" && M05FeatureXML.atomText(b, in: doc) == "b", "Independent source numerator/denominator text")
            }
            if ["wide-normalized", "wide-fraction", "wide-six"].contains(id) {
                let expected = id == "wide-normalized" ? 2 : id == "wide-fraction" ? 1 : 6
                try m02Require(doc.draft.nodes.contains { $0.decorationIntent?.kind == .widehat && $0.decorationIntent?.wideSourceItems == expected }, "Source ordgroup cardinality, not flattened glyph count")
            }
            if ["font-nucleus", "style-boundary", "empty"].contains(id) {
                try m02Require(doc.draft.nodes.contains { $0.decorationIntent?.kind == .hat && $0.decorationIntent?.nucleus == (id == "font-nucleus" ? .character : .composite) }, "Font transparency and style/empty nucleus barriers")
            }
            if mixed {
                let byID = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
                let found = doc.draft.nodes.contains { node in
                    guard case .scripts(let base, let lower, let upper, .side) = node.kind, let inner = byID[base], case .scripts(let decorated, let insideLower, let insideUpper, .limits) = inner.kind else { return false }
                    let over = id == "mixed-over"
                    guard byID[decorated]?.decorationIntent?.kind == (over ? .overbrace : .underbrace),
                          let label = over ? insideUpper : insideLower, let side = over ? lower : upper,
                          (over ? upper == nil && insideLower == nil : lower == nil && insideUpper == nil),
                          M05FeatureXML.atomText(label, in: doc) == "n", M05FeatureXML.atomText(side, in: doc) == "i",
                          let range = Data(text.utf8).range(of: Data((over ? "_i" : "^i").utf8)) else { return false }
                    return inner.origin.spans.allSatisfy { $0.source == request.sources.primary.key && ($0.end <= range.lowerBound || $0.start >= range.upperBound) }
                }
                try m02Require(found, "Mixed brace inner limits / outer side, not lost edge")
            }
            try additional?(doc)
        }
        if let doc { _ = try export(id, doc: doc, exporter: .init(registry: registry, middleSpacing: .classlessMiddle), ledger: &ledger) }
    }

    @Test func compilerDerivedPrimaryRecipes() throws {
        var ledger = try M05FeatureLedger("source-primary")
        let registry = try RegistrySnapshot.featuresPrimary()
        for kind in DecorationKind.allCases.filter(\.isPrimary) {
            let suffix = kind == .overbrace ? "^{n}" : kind == .underbrace ? "_{n}" : ""
            for mode in [MathMode.inline, .display] { try source(kind.rawValue, "\\" + kind.rawValue + "{x}" + suffix, mode: mode, registry: registry, ledger: &ledger, kind: kind) }
        }
        for command in FeatureFractionCommand.allCases.filter(\.isPrimary) {
            for mode in [MathMode.inline, .display] { try source(command.rawValue, "\\" + command.rawValue + "{a}{b}", mode: mode, registry: registry, ledger: &ledger, fraction: command) }
        }
        try ledger.finish()
    }
    @Test func nestedStyleAndMixedBraceContexts() throws {
        var ledger = try M05FeatureLedger("source-contexts")
        let registry = try RegistrySnapshot.featuresPrimary()
        let cases: [(String, String)] = [
            ("hat-script", "\\hat{x}_i"), ("wide-composite", "\\widehat{x+y}"), ("line-fraction", "\\overline{\\frac{a}{b}}"),
            ("nested-accents", "\\hat{\\tilde{x}}"), ("dotless", "\\hat{\\imath}+\\vec{\\jmath}"), ("empty", "\\hat{}"),
            ("font-nucleus", "\\hat{\\mathbf{x}}"), ("style-boundary", "\\hat{\\scriptstyle x}"),
            ("wide-normalized", "\\widehat{{xy}}"), ("wide-fraction", "\\widehat{\\frac{a}{b}}"), ("wide-six", "\\widehat{xxxxxx}"),
            ("long-label", "\\overbrace{x+y}^{a+b+c+d}"), ("mixed-over", "\\overbrace{a+b}_i^{n}"),
            ("mixed-under", "\\underbrace{a+b}_{n}^i"), ("opposite-only", "\\overbrace{a+b}_i"),
            ("fraction-script-neighbor", "x_{\\dfrac{a}{b}+z}"), ("text-fraction", "\\displaystyle \\tfrac{a}{b}+z"),
            ("binomial-script", "x^{\\dbinom{a}{b}}+z"), ("table-cell", "\\begin{array}{c}\\hat{x}\\\\\\binom{n}{k}\\end{array}")]
        for (id, text) in cases { for mode in [MathMode.inline, .display] {
            // Same literal and positive expectation; E710 explicitly selects the
            // new companion context. Old e80 results remain failed originals.
            if id == "dotless" {
                try source(id, text, mode: mode, registry: .featuresPrimaryDotless(), ledger: &ledger, sourceProducer: M05FeatureXML.dotlessSourceProducer, additional: { try M05FeatureXML.dotlessBindings($0, names: ["\\imath", "\\jmath"]) })
            } else { try source(id, text, mode: mode, registry: registry, ledger: &ledger, mixed: id.hasPrefix("mixed-")) }
        } }
        try ledger.finish()
    }
    @Test func dotlessCompanionPreservesDualOutputAndOriginalInvocations() throws {
        var ledger = try M05FeatureLedger("source-dotless")
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        try m02Require(registry.identity.revision == "E16.features-primary-dotless.v1" && registry.identity.digest.hex == M05FeatureXML.dotlessDigest, "Exact additive selection")
        let cases: [(String, String, [String])] = [
            ("bare-i", "\\imath", ["\\imath"]), ("bare-j", "\\jmath", ["\\jmath"]),
            ("hat-i", "\\hat{\\imath}", ["\\imath"]), ("vec-j", "\\vec{\\jmath}", ["\\jmath"]),
            ("combined", "\\hat{\\imath}+\\vec{\\jmath}", ["\\imath", "\\jmath"]),
            ("roman-i", "\\mathrm{\\imath}", ["\\imath"]), ("bold-j", "\\mathbf{\\jmath}", ["\\jmath"]),
            ("italic-i", "\\mathit{\\imath}", ["\\imath"]), ("wide-pair", "\\widehat{\\imath+\\jmath}", ["\\imath", "\\jmath"])]
        for (id, text, names) in cases { for mode in [MathMode.inline, .display] {
            try source(id, text, mode: mode, registry: registry, ledger: &ledger, sourceProducer: M05FeatureXML.dotlessSourceProducer, additional: { doc in
                try M05FeatureXML.dotlessBindings(doc, names: names)
                if ["hat-i", "vec-j", "combined"].contains(id) {
                    let accents = doc.draft.nodes.compactMap(\.decorationIntent)
                    try m02Require(accents.count == (id == "combined" ? 2 : 1) && accents.allSatisfy { $0.nucleus == .character }, "Independent dotless character nuclei")
                }
                if id == "wide-pair" { try m02Require(doc.draft.nodes.contains { $0.decorationIntent?.kind == .widehat && $0.decorationIntent?.wideSourceItems == 3 && $0.decorationIntent?.nucleus == .composite }, "Dotless source ordgroup has three real items") }
            })
        } }
        try ledger.finish()
    }
    @Test func dotlessCompanionKeepsOldSelectionsAndFailureBudgetsDistinct() throws {
        var ledger = try M05FeatureLedger("dotless-controls")
        let registry = try RegistrySnapshot.featuresPrimaryDotless(), primary = try RegistrySnapshot.featuresPrimary(), stretch = try RegistrySnapshot.featuresStretch()
        let compiler = TeXCompiler(registry: registry)
        func refused(_ id: String, _ text: String, mode: MathMode = .inline, using: TeXCompiler, requestRegistry: RegistryIdentity, budgets: EngineBudgets = .init(), code: Diagnostic.Code) throws {
            let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "M05.dotless-control." + id, revision: 1), text: text, profile: .katex019)), registry: requestRegistry, mode: mode, budgets: budgets)
            let outcome: CompileOutcome
            do { outcome = try using.compile(request) }
            catch { try ledger.record(id, ["sourceCalls":1, "manualTypedAttempts":0, "CoreCalls":0, "request":try m02JSON(request), "thrown":String(describing:error)], check: { throw error }); return }
            try ledger.record(id, ["sourceCalls":1, "manualTypedAttempts":0, "CoreCalls":0, "request":try m02JSON(request), "compilation":try m02JSON(outcome), "expectedCode":code.rawValue]) {
                guard case .rejected(let errors) = outcome else { throw M02RuleError(description: "Exact negative source outcome, no compiled document") }
                try m02Require(errors.contains { $0.code == code && $0.backend == .source && $0.severity == .error && $0.sourceProfile == .katex019 }, "Exact source rejection class")
                for error in errors { for span in error.spans { try request.sources.primary.validate(span) } }
                if code == .unsupportedFeature { try m02Require(errors.contains { $0.spans.contains { $0.end > $0.start } }, "Unsupported source retains invocation span") }
            }
        }
        for (label, old) in [("primary", primary), ("stretch", stretch)] {
            for name in ["\\imath", "\\jmath"] { for mode in [MathMode.inline, .display] {
                try refused(label + "." + name + "." + mode.rawValue, name, mode: mode, using: .init(registry: old), requestRegistry: old.identity, code: .unsupportedFeature)
            } }
        }
        try refused("new-compiler-old-request", "\\imath", using: compiler, requestRegistry: primary.identity, code: .resourceMismatch)
        try refused("old-compiler-new-request", "\\imath", using: .init(registry: primary), requestRegistry: registry.identity, code: .resourceMismatch)
        try refused("no-general-dual-interpreter", "\\html@mathml{\\@imath}{ı}", using: compiler, requestRegistry: registry.identity, code: .unsupportedFeature)
        let definitionBytes = "\\html@mathml{\\@imath}{ı}".utf8.count
        try refused("definition-byte-budget", "\\imath", using: compiler, requestRegistry: registry.identity, budgets: .init(sourceBytes: "\\imath".utf8.count + definitionBytes - 1), code: .resourceExhausted)
        try refused("alias-plus-feature-budget", "\\hat{\\imath}", using: compiler, requestRegistry: registry.identity, budgets: .init(expansionSteps: 1), code: .resourceExhausted)
        var recovered: ValidatedNotationDocument?
        try source("same-compiler-after-failure", "\\imath", mode: .inline, registry: registry, ledger: &ledger, sourceProducer: M05FeatureXML.dotlessSourceProducer, compiler: compiler, additional: { doc in try M05FeatureXML.dotlessBindings(doc, names: ["\\imath"]); recovered = doc })
        if let recovered {
            _ = try export("dotless-document-old-Core-binding", doc: recovered, exporter: .init(registry: primary), ledger: &ledger, rejection: .resourceMismatch)
        }
        try ledger.finish()
    }
    @Test func malformedManualFeatureContracts() throws {
        var ledger = try M05FeatureLedger("manual-invalid")
        let registry = try RegistrySnapshot.featuresPrimary()
        let controls: [(String, () throws -> NotationDraft)] = [
            ("wrong-nucleus", { try M05FeatureManual.decoration(registry: registry, nucleus: .composite) }),
            ("missing-wide-items", { try M05FeatureManual.decoration(.widehat, registry: registry) }),
            ("negative-wide-items", { try M05FeatureManual.decoration(.widehat, registry: registry, items: -1) }),
            ("excess-wide-items", { try M05FeatureManual.decoration(.widehat, registry: registry, items: 16_385) }),
            ("unexpected-wide-items", { try M05FeatureManual.decoration(registry: registry, items: 1) }),
            ("wrong-recipe", { try M05FeatureManual.decoration(registry: registry, recipe: FeatureContract.decorationRecipeID(.grave)) }),
            ("dfrac-no-bar", { try M05FeatureManual.fraction(.dfrac, registry: registry, style: .display, thickness: .none) }),
            ("tfrac-wrong-style", { try M05FeatureManual.fraction(.tfrac, registry: registry, style: .display, thickness: .defaultRule) }),
            ("binom-no-fences", { try M05FeatureManual.fraction(.binom, registry: registry, style: .inherited, thickness: .none) }),
            ("genfrac-missing-origin", { try M05FeatureManual.fraction(.genfrac, registry: registry, style: .inherited, thickness: .explicit(.init(value: 0, unit: .pt))) }),
            ("nonfinite-thickness", { try M05FeatureManual.fraction(.genfrac, registry: registry, style: .inherited, thickness: .explicit(.init(value: .infinity, unit: .pt)), explicitOrigin: true) }),
            ("choose-forged-rule", { try M05FeatureManual.fraction(.choose, registry: registry, style: .inherited, thickness: .defaultRule) }),
            ("above-no-explicit-rule", { try M05FeatureManual.fraction(.above, registry: registry, style: .inherited, thickness: .defaultRule) })]
        for (id, make) in controls {
            var rejected = false, reason = ""
            do { _ = try ValidatedNotationDocument(make()) } catch { rejected = true; reason = String(describing: error) }
            try ledger.record(id, ["sourceCalls":0, "manualTypedAttempts":1, "CoreCalls":0, "rejected":rejected, "validationError":reason], check: { try m02Require(rejected, "Invalid manual feature contract accepted") })
        }
        let old = try M05FeatureManual.decoration(registry: registry)
        var oldRejected = false
        do { _ = try ValidatedNotationDocument(.init(sources: old.sources, registry: old.registry, mode: old.mode, producer: old.producer, root: old.root, nodes: old.nodes, atomContractRevision: AuthoringContract.revision)) } catch { oldRejected = true }
        try ledger.record("old-contract-new-metadata", ["sourceCalls":0, "manualTypedAttempts":1, "CoreCalls":0, "rejected":oldRejected], check: { try m02Require(oldRejected, "Old contract ignored feature metadata") })
        var aggregateRejected = false, aggregateReason = ""
        do { _ = try ValidatedNotationDocument(M05FeatureManual.aggregateThickness(registry: registry), budgets: .init(tokens: 8)) } catch { aggregateRejected = true; aggregateReason = String(describing: error) }
        try ledger.record("aggregate-thickness-spans", ["sourceCalls":0, "manualTypedAttempts":1, "CoreCalls":0, "rejected":aggregateRejected, "validationError":aggregateReason], check: { try m02Require(aggregateRejected && aggregateReason.contains("fraction thickness"), "Two legal per-origin span counts must hit the actual aggregate thickness guard") })
        try ledger.finish()
    }
    @Test func manualExportsPolicyAndWorkBounds() throws {
        var ledger = try M05FeatureLedger("manual-Core")
        let primary = try RegistrySnapshot.featuresPrimary(), stretch = try RegistrySnapshot.featuresStretch(), old = try RegistrySnapshot.authoringStretch()
        for mode in [MathMode.inline, .display] {
            let doc = try ValidatedNotationDocument(M05FeatureManual.decoration(registry: primary, mode: mode))
            try ledger.record("manual-hat-" + mode.rawValue, ["sourceCalls":0, "manualTypedAttempts":1, "CoreCalls":0], doc: doc)
            if let bundle = try export("manual-hat", doc: doc, exporter: .init(registry: primary, middleSpacing: .classlessMiddle), ledger: &ledger) {
                let missingWarning = CoreExportBundle(notation: bundle.notation, coreSnapshot: bundle.coreSnapshot, markup: bundle.markup, css: bundle.css, stylesheetRevision: bundle.stylesheetRevision, resourceDependencies: bundle.resourceDependencies, diagnostics: bundle.diagnostics.filter { $0.featureID != "core-features" })
                var refused = false, reason = ""
                do { _ = try M05FeatureXML.bundle(missingWarning, expected: doc) } catch { refused = true; reason = String(describing: error) }
                try ledger.record("checker-missing-feature-warning", ["sourceCalls":0, "manualTypedAttempts":0, "CoreCalls":0, "checkerOnly":true, "validationError":reason, "rejected":refused], check: { try m02Require(refused && reason.contains("core-features"), "Inherited warning substituted for feature warning") })
            }
            _ = try export("missing-explicit-policy", doc: doc, exporter: .init(registry: primary), ledger: &ledger, rejection: .resourceMismatch)
            _ = try export("wrong-registry", doc: doc, exporter: .init(registry: old, middleSpacing: .classlessMiddle), ledger: &ledger, rejection: .resourceMismatch)
        }
        let binomial = try ValidatedNotationDocument(M05FeatureManual.fraction(.binom, registry: primary, style: .inherited, thickness: .none, left: "(", right: ")"))
        try ledger.record("manual-valid-binomial", ["sourceCalls":0, "manualTypedAttempts":1, "CoreCalls":0], doc: binomial)
        _ = try export("manual-valid-binomial", doc: binomial, exporter: .init(registry: primary, middleSpacing: .classlessMiddle), ledger: &ledger)
        let wrongTier = try ValidatedNotationDocument(M05FeatureManual.decoration(.overrightarrow, registry: primary))
        try ledger.record("manual-stretch-in-primary", ["sourceCalls":0, "manualTypedAttempts":1, "CoreCalls":0], doc: wrongTier)
        _ = try export("manual-stretch-in-primary", doc: wrongTier, exporter: .init(registry: primary, middleSpacing: .classlessMiddle), ledger: &ledger, rejection: .unsupportedFeature)
        let atomSeed = try M05FeatureManual.decoration(registry: primary), leaf = atomSeed.nodes[1]
        let atomDoc = try ValidatedNotationDocument(.init(sources: atomSeed.sources, registry: primary.identity, mode: .inline, producer: .manualContractFixture(id: "M05.inherited-atom-regression"), root: leaf.id, nodes: [leaf], atomContractRevision: FeatureContract.revision))
        try ledger.record("manual-inherited-atom", ["sourceCalls":0, "manualTypedAttempts":1, "CoreCalls":0], doc: atomDoc)
        if let bundle = try export("manual-inherited-atom", doc: atomDoc, exporter: .init(registry: primary, middleSpacing: .classlessMiddle), ledger: &ledger) {
            try ledger.record("no-invented-feature-warning", ["sourceCalls":0, "manualTypedAttempts":0, "CoreCalls":0, "checkerOnly":true], check: { try m02Require(!bundle.diagnostics.contains { $0.featureID == "core-features" }, "Bare old atom needs no invented feature-instance warning") })
        }
        let bounded = try ValidatedNotationDocument(M05FeatureManual.decoration(registry: primary), budgets: .init(drawOperations: 1))
        try ledger.record("manual-work-bound", ["sourceCalls":0, "manualTypedAttempts":1, "CoreCalls":0], doc: bounded)
        _ = try export("generated-carrier-work", doc: bounded, exporter: .init(registry: primary, middleSpacing: .classlessMiddle), ledger: &ledger, rejection: .resourceExhausted)
        for kind in [DecorationKind.overlinesegment, .underlinesegment] {
            let doc = try ValidatedNotationDocument(M05FeatureManual.decoration(kind, registry: stretch))
            try ledger.record(kind.rawValue, ["sourceCalls":0, "manualTypedAttempts":1, "CoreCalls":0], doc: doc)
            _ = try export(kind.rawValue, doc: doc, exporter: .init(registry: stretch, middleSpacing: .classlessMiddle), ledger: &ledger, rejection: .unsupportedFeature)
        }
        let feature = try M05FeatureManual.decoration(registry: primary), atom = feature.nodes[1]
        let origin = atom.origin
        let zero = NotationNode(id: .init(rawValue: 0), kind: .table(rows: [[atom.id]], intent: .init(environment: .array, columnAlignments: [.center], authoring: .init(rowDistances: [.init(row: 0, length: .init(value: 0, unit: .pt), origin: origin)]))), origin: origin)
        let zeroDoc = try ValidatedNotationDocument(.init(sources: feature.sources, registry: primary.identity, mode: .inline, producer: .manualContractFixture(id: "M05.zero-still-excluded"), root: zero.id, nodes: [zero, atom], atomContractRevision: FeatureContract.revision))
        try ledger.record("manual-zero-still-excluded", ["sourceCalls":0, "manualTypedAttempts":1, "CoreCalls":0], doc: zeroDoc)
        _ = try export("feature-target-no-zero-pilot", doc: zeroDoc, exporter: .init(registry: primary, middleSpacing: .classlessMiddle), ledger: &ledger, rejection: .unsupportedFeature)
        try ledger.finish()
    }
    @Test func syntheticXMLControlsAndOldCheckerIsolation() throws {
        var ledger = try M05FeatureLedger("XML-only")
        let carrier = "<mo stretchy=\"false\" form=\"postfix\" lspace=\"0em\" rspace=\"0em\" largeop=\"false\" movablelimits=\"false\">^</mo>"
        let body = "<mover accent=\"true\"><mi>x</mi>" + carrier + "</mover>"
        func wrap(_ text: String) -> String { "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><semantics>" + text + "<annotation encoding=\"application/x-tex\">x</annotation></semantics></math>" }
        let good = wrap(body)
        let cases: [(String, String, Bool)] = [
            ("finite-carrier-control", good, true), ("wrong-flag", good.replacingOccurrences(of: "accent=\"true\"", with: "accent=\"false\""), false),
            ("wrong-carrier", good.replacingOccurrences(of: ">^<", with: ">n<"), false), ("wrong-stretch", good.replacingOccurrences(of: "stretchy=\"false\"", with: "stretchy=\"true\""), false),
            ("three-children", wrap(body.replacingOccurrences(of: "</mover>", with: "<mi>n</mi></mover>")), false),
            ("fake-carrier-node", good.replacingOccurrences(of: "<mo ", with: "<mo data-node=\"7\" data-origin=\"{}\" "), false),
            ("URL", good.replacingOccurrences(of: "<mo ", with: "<mo href=\"external.svg\" "), false),
            ("CSS", good.replacingOccurrences(of: "<mover ", with: "<mover style=\"transform:translateY(1px)\" "), false),
            ("physical-PUA", good.replacingOccurrences(of: ">^<", with: ">\u{E000}<"), false),
            ("invisible-carrier", good.replacingOccurrences(of: ">^<", with: ">\u{2060}<"), false),
            ("foreign-namespace", good.replacingOccurrences(of: "http://www.w3.org/1998/Math/MathML", with: "urn:foreign"), false),
            ("DTD", "<!DOCTYPE math>" + good, false), ("oversize-before-parser", String(repeating: "x", count: 8_388_609), false)]
        for (id, markup, wanted) in cases {
            var accepted = false, message = ""
            do { let root = try M05FeatureXML.syntax(markup); try M05FeatureXML.carrier(root.first("mover"), kind: .hat); accepted = true } catch { message = String(describing: error) }
            try ledger.record(id, ["sourceCalls":0, "manualTypedAttempts":0, "CoreCalls":0, "XMLCheckerCalls":1, "markupBytes":markup.utf8.count, "markupSHA256":m02SHA(Data(markup.utf8)), "accepted":accepted, "error":message]) {
                try m02Require(accepted == wanted, "Independent XML control disposition")
                if id == "oversize-before-parser" { try m02Require(message.contains("byte ceiling"), "Reject bytes before XML parse") }
            }
        }
        let root = try M02XML.parse(good)
        var refusedByOld = false
        do { try M02XML.validate(root) } catch { refusedByOld = true }
        try ledger.record("old-checker-stays-frozen", ["sourceCalls":0, "manualTypedAttempts":0, "CoreCalls":0, "XMLCheckerCalls":1, "rejected":refusedByOld], check: { try m02Require(refusedByOld, "Old checker must still reject new accent=true") })
        let local = "<mrow><mfrac displaystyle=\"true\" scriptlevel=\"0\" linethickness=\"0\"><mi>a</mi><mi>b</mi></mfrac></mrow>"
        let styleCases: [(String, String, Bool)] = [
            ("binomial-style-on-body", local, true),
            ("style-only-on-owner", local.replacingOccurrences(of: "<mrow>", with: "<mrow displaystyle=\"true\" scriptlevel=\"0\">").replacingOccurrences(of: "<mfrac displaystyle=\"true\" scriptlevel=\"0\"", with: "<mfrac"), false),
            ("wrong-forced-style", local.replacingOccurrences(of: "displaystyle=\"true\"", with: "displaystyle=\"false\""), false),
            ("wrong-forced-level", local.replacingOccurrences(of: "scriptlevel=\"0\"", with: "scriptlevel=\"1\""), false),
            ("missing-forced-style", local.replacingOccurrences(of: " displaystyle=\"true\" scriptlevel=\"0\"", with: ""), false)]
        for (id, body, wanted) in styleCases {
            var accepted = false, message = ""
            do { let xml = try M05FeatureXML.syntax(wrap(body)); try M05FeatureXML.forcedFractionStyle(xml.first("mfrac"), style: .display); accepted = true } catch { message = String(describing: error) }
            try ledger.record(id, ["sourceCalls":0, "manualTypedAttempts":0, "CoreCalls":0, "XMLCheckerCalls":1, "accepted":accepted, "error":message], check: { try m02Require(accepted == wanted, "Exact forced mfrac style, not optional parent-or-child placement") })
        }
        try ledger.finish()
    }
}
