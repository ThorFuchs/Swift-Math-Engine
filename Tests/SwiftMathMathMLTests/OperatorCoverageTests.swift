import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
#if os(Linux)
import Crypto
#else
import CryptoKit
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

enum OperatorCoverage {
    // Explicit development injection of E's closed seam, never a selected/native card.
    static func candidate() throws -> RegistrySnapshot {
        var object = try #require(JSONSerialization.jsonObject(with: RegistrySnapshot.fontsF2DotlessManifestData()) as? [String: Any])
        object["revision"] = "B09.development.S1.direct.v1"
        object["schemaVersion"] = 5
        object["atomContractRevision"] = OperatorDelimiterContract.revision
        object["operatorDelimiter"] = ["operatorIDs": OperatorDelimiterContract.operators.map(\.id),
            "delimiterIDs": OperatorDelimiterContract.delimiters.map(\.id),
            "fixedCommands": OperatorDelimiterContract.fixedCommands.map(\.spelling),
            "glyphRecipeIDs": OperatorDelimiterContract.glyphRecipes.map(\.id)]
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
        return try .init(identity: .init(revision: object["revision"] as! String,
            digest: .init(SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())),
            manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    static func request(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B09.owned.control", revision: 1), text: source, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline) throws -> ValidatedNotationDocument {
        let result = try TeXCompiler(registry: registry).compile(request(source, registry, mode))
        guard case .compiled(let doc) = result else {
            throw ContractError.invalid("Operator control rejected: " + source + "; " + String(describing: result))
        }
        return doc
    }
    static func xml(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> XMLDocument {
        guard case .exported(let core) = try CoreExporter(registry: registry).export(doc, target: .candidate2025) else {
            throw ContractError.invalid("Direct operator Core unsupported")
        }
        #expect(core.stylesheetRevision == CoreExporter.operatorDelimiterRevision)
        #expect(core.css.isEmpty && core.resourceDependencies.isEmpty)
        return try XMLDocument(xmlString: core.markup)
    }
}

@Test func schema5AllDirectOperatorsPreserveIdentityControlsAndCorePlacement() throws {
    let registry = try OperatorCoverage.candidate()
    let direct = OperatorDelimiterContract.operators.filter { $0.expansion == nil && [.symbol, .builtInName].contains($0.kind) }
    #expect(direct.count == 78)
    for definition in direct {
        for mode in [MathMode.inline, .display] {
            for control in ["", "\\limits", "\\nolimits"] {
                let source = definition.input + control + "_{a}^{b} x"
                let doc = try OperatorCoverage.compile(source, registry, mode)
                #expect(doc.schemaVersion == 5)
                #expect(doc.draft.producer == .compatibilityCompiler(revision: TeXCompiler.operatorDelimiterRevision))
                let op = try #require(doc.draft.nodes.first { $0.operatorIntent != nil })
                let intent = try #require(op.operatorIntent)
                #expect(intent.definitionID == definition.id)
                #expect(intent.controls.count == (control.isEmpty ? 0 : 1))
                let xml = try OperatorCoverage.xml(doc, registry)
                let stacked = intent.usesLimits(in: mode == .display ? .display : .text)
                #expect(try xml.nodes(forXPath: "//*[local-name()='" + (stacked ? "munderover" : "msubsup") + "']").count == 1)
                #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue == source)
                #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(doc)) == doc)
            }
        }
    }
}

@Test func schema5OrderedControlsMayFollowScriptsAndRemainPerCall() throws {
    let registry = try OperatorCoverage.candidate(), compiler = TeXCompiler(registry: registry)
    for source in ["\\sum\\nolimits_a\\limits^b", "\\sum_a^b\\nolimits\\limits", "\\sum_a\\limits^b"] {
        let doc = try OperatorCoverage.compile(source, registry)
        let intent = try #require(doc.draft.nodes.compactMap(\.operatorIntent).first)
        #expect(intent.controls.last?.kind == .limits && intent.usesLimits(in: .text))
        for control in intent.controls {
            #expect(try doc.draft.sources.primary.slice(control.span) == "\\" + control.kind.rawValue)
        }
        #expect(try OperatorCoverage.xml(doc, registry).nodes(forXPath: "//*[local-name()='munderover']").count == 1)
    }
    for source in ["a\\limits", "\\limits", "{\\sum}\\limits", "\\sum_a_b", "x^\\sum", "\\sqrt\\sin", "\\mathop"] {
        let result = try compiler.compile(OperatorCoverage.request(source, registry))
        if case .rejected(let errors) = result { #expect(errors.map(\.code) == [.invalidSyntax], "\(source)") }
        else { Issue.record("Expected syntax rejection: \(source)") }
    }
    _ = try compiler.compile(OperatorCoverage.request("\\sum\\limits_a", registry, budgets: .init(nodes: 1)))
    let clean = try OperatorCoverage.compile("\\sum_a^b", registry)
    #expect(clean.draft.nodes.compactMap(\.operatorIntent).first?.controls.isEmpty == true)
    #expect(try OperatorCoverage.xml(clean, registry).nodes(forXPath: "//*[local-name()='msubsup']").count == 1)
    // The allowed integral primitive remains distinct from ordinary op functions.
    _ = try OperatorCoverage.compile("x^\\int", registry)
}

@Test func schema5MathopKeepsStructuredBodyAndOuterOperatorClass() throws {
    let registry = try OperatorCoverage.candidate()
    let doc = try OperatorCoverage.compile("a\\mathop{\\frac{x}{y}+z}\\limits_a^b c", registry)
    let op = try #require(doc.draft.nodes.first { $0.operatorIntent != nil })
    #expect(op.operatorIntent?.definition?.kind == .mathopBody)
    if case .row(let ids) = op.kind { #expect(ids.count == 1) } else { Issue.record("Mathop lost rooted body") }
    let xml = try OperatorCoverage.xml(doc, registry)
    #expect(try xml.nodes(forXPath: "//*[local-name()='munderover']/*[1]//*[local-name()='mfrac']").count == 1)
    #expect(try xml.nodes(forXPath: "//*[local-name()='mspace'][@data-tex-mu='3']").count == 2)
}

@Test func schema5IndependentInlineLimitsIgnoresReferenceSerializerBug() throws {
    let registry = try OperatorCoverage.candidate(), request = try OperatorCoverage.request("\\sum\\limits_a^b", registry)
    let ids: [NodeID] = [91, 3, 44, 700].map { .init(rawValue: $0) }
    let origin = NotationOrigin(spans: [try request.sources.primary.span(0..<request.sources.primary.text.utf8.count)])
    let nodes: [NotationNode] = [
        .init(id: ids[3], kind: .scripts(base: ids[0], lower: ids[1], upper: ids[2], placement: .operatorDefault), origin: origin),
        .init(id: ids[1], kind: .atom(text: "a", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin),
        .init(id: ids[0], kind: .largeOperator(symbolID: "\\sum", text: "∑", limits: .display), origin: origin,
            operatorIntent: .init(definitionID: "\\sum", controls: [.init(kind: .limits, span: try request.sources.primary.span(4..<11))])),
        .init(id: ids[2], kind: .atom(text: "b", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin)]
    let document = try ValidatedNotationDocument(.init(sources: request.sources, registry: registry.identity, mode: .inline,
        producer: .manualContractFixture(id: "B09.independent.inline-limits"), root: ids[3], nodes: nodes,
        atomContractRevision: OperatorDelimiterContract.revision))
    #expect(try OperatorCoverage.xml(document, registry).nodes(forXPath: "//*[local-name()='munderover']").count == 1)
}
