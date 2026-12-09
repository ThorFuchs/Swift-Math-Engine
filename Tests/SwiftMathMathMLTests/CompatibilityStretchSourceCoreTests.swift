// B17 owned source/Core controls. M owns its separately named target checker.
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum StretchSource {
    static let decorations: [(DecorationKind, String?)] = [
        (.overrightarrow, "\u{2192}"), (.overleftarrow, "\u{2190}"), (.Overrightarrow, "\u{21d2}"),
        (.overleftrightarrow, "\u{2194}"), (.overgroup, "\u{23e0}"), (.overlinesegment, nil),
        (.overleftharpoon, "\u{21bc}"), (.overrightharpoon, "\u{21c0}"),
        (.underleftarrow, "\u{2190}"), (.underrightarrow, "\u{2192}"), (.underleftrightarrow, "\u{2194}"),
        (.undergroup, "\u{23e1}"), (.underlinesegment, nil), (.utilde, "~"),
        (.overbracket, "\u{23b4}"), (.underbracket, "\u{23b5}")
    ]
    static func request(_ text: String, _ registry: RegistrySnapshot, budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B17.K1", revision: 1), text: text, profile: .katex019)),
            registry: registry.identity, mode: .display, budgets: budgets)
    }
    static func compile(_ text: String, _ registry: RegistrySnapshot, budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        guard case .compiled(let doc) = try TeXCompiler(registry: registry).compile(request(text, registry, budgets: budgets)) else {
            throw ContractError.invalid("Expected actual stretch source compilation: " + text)
        }
        #expect(doc.draft.producer == .compatibilityCompiler(revision: "W18.B.TeX.features-stretch.v2"))
        #expect(doc.draft.registry == registry.identity && doc.schemaVersion == 8)
        for node in doc.draft.nodes { try doc.draft.sources.validate(node.origin) }
        return doc
    }
    static func core(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> CoreExportBundle {
        guard case .exported(let core) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025) else {
            throw ContractError.invalid("Expected stretch logical Core")
        }
        #expect(core.notation == doc && core.resourceDependencies.isEmpty && core.css.isEmpty)
        #expect(core.stylesheetRevision == "W18.B.Core.features-stretch.v2")
        let xml = try XMLDocument(xmlString: core.markup)
        #expect(try xml.nodes(forXPath: "//*[@data-node]").count == doc.draft.nodes.count)
        for node in doc.draft.nodes {
            #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").count == 1)
        }
        return core
    }
}

@Test func k1AllSixteenDecorationSourcesKeepDeclaredCoreDisposition() throws {
    let registry = try RegistrySnapshot.featuresStretchDotlessV2()
    #expect(StretchSource.decorations.count == 16)
    for (kind, carrier) in StretchSource.decorations {
        for body in ["x", "xy", "", "{xy}", "α+x", #"\imath"#] {
            let source = kind.command + "{" + body + "}"
            let doc = try StretchSource.compile(source, registry)
            let owner = try #require(doc.draft.nodes.first { $0.decorationIntent?.kind == kind })
            #expect(owner.origin.spans[0].start == 0 && owner.origin.spans[0].end == source.utf8.count)
            #expect(owner.origin.recipeID == FeatureContract.decorationRecipeID(kind))
            #expect(owner.decorationIntent?.wideSourceItems == nil || kind == .utilde)
            guard let carrier else {
                guard case .unsupported(let diagnostics) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025) else {
                    Issue.record("A missing pinned segment carrier must remain explicit Core unsupported"); continue
                }
                #expect(diagnostics.first?.code == .unsupportedFeature)
                #expect(diagnostics.first?.spans == owner.origin.spans)
                continue
            }
            let core = try StretchSource.core(doc, registry)
            let xml = try XMLDocument(xmlString: core.markup)
            let element = try #require(xml.nodes(forXPath: "//*[@data-node='\(owner.id.rawValue)']").first as? XMLElement)
            #expect(element.name == (kind.placement == .above ? "mover" : "munder"))
            #expect(element.children?.last?.stringValue == carrier)
            #expect(core.diagnostics.contains { $0.code == .fidelityLoss && $0.featureID == "core-features" && !$0.spans.isEmpty })
            let tokens = try xml.nodes(forXPath: "//*[local-name()='mi' or local-name()='mo' or local-name()='mn' or local-name()='mtext']")
            #expect(tokens.allSatisfy { !($0.stringValue ?? "").unicodeScalars.contains { (0xE000...0xF8FF).contains($0.value) } })
        }
    }
}

@Test func k1DecorationOldContextsRejectAndNewPrimitiveArgumentsRemainInvalid() throws {
    for registry in [try RegistrySnapshot.featuresPrimary(), try .featuresPrimaryDotless(), try .featuresStretch()] {
        for (kind, _) in StretchSource.decorations {
            guard case .rejected(let errors) = try TeXCompiler(registry: registry).compile(StretchSource.request(kind.command + "{x}", registry)) else {
                Issue.record("Old selection must not acquire stretch source behavior"); continue
            }
            #expect(errors.first?.code == .unsupportedFeature)
        }
    }
    let registry = try RegistrySnapshot.featuresStretchDotlessV2()
    for (kind, _) in StretchSource.decorations {
        guard case .rejected(let errors) = try TeXCompiler(registry: registry).compile(StretchSource.request("x^" + kind.command + "{x}", registry)) else {
            Issue.record("Decoration primitive arguments require authored braces"); continue
        }
        #expect(errors.first?.code == .invalidSyntax)
    }
}

@Test func k1BracketLabelsCardinalityAliasesAndAggregateWorkStayOwnedOnce() throws {
    let registry = try RegistrySnapshot.featuresStretchDotlessV2()
    for source in [#"\overbracket{x}_a^b"#, #"\underbracket{x}^a_b"#,
                   #"\overbracket{\underbracket{x}_a}_b^c"#] {
        let doc = try StretchSource.compile(source, registry)
        _ = try StretchSource.core(doc, registry)
        #expect(doc.draft.nodes.contains { if case .scripts(_, _, _, .limits) = $0.kind { true } else { false } })
        #expect(Set(doc.draft.nodes.map(\.id)).count == doc.draft.nodes.count)
    }
    for (body, count) in [("", 0), ("x", 1), ("xy", 2), ("{xy}", 1)] {
        let doc = try StretchSource.compile(#"\utilde{"# + body + "}", registry)
        #expect(doc.draft.nodes.first { $0.decorationIntent?.kind == .utilde }?.decorationIntent?.wideSourceItems == count)
    }
    for source in [#"\imath"#, #"\jmath"#, #"\hat{\imath}"#, #"\underbracket{\jmath}_x"#] {
        _ = try StretchSource.core(StretchSource.compile(source, registry), registry)
    }
    for source in [#"\overrightarrow{\underleftarrow{x}}"#, #"\overrightarrow{x}\underleftarrow{y}"#] {
        guard case .rejected(let errors) = try TeXCompiler(registry: registry).compile(
            StretchSource.request(source, registry, budgets: .init(expansionSteps: 1))) else {
            Issue.record("Feature work is shared across nested/sibling decorations"); continue
        }
        #expect(errors.first?.code == .resourceExhausted)
    }
}
