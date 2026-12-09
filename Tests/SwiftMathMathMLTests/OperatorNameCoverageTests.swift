import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

@Test func schema5OperatorNameFlagsControlsAndSubstitutionsAreExact() throws {
    let registry = try OperatorCoverage.candidate()
    for name in ["\\operatorname", "\\operatorname*", "\\operatornamewithlimits"] {
        for mode in [MathMode.inline, .display] {
            for control in ["", "\\limits", "\\nolimits"] {
                let source = name + "{a-b*c}" + control + "_a^b"
                let doc = try OperatorCoverage.compile(source, registry, mode)
                let owner = try #require(doc.draft.nodes.first { $0.operatorIntent != nil })
                let intent = try #require(owner.operatorIntent)
                #expect(intent.definitionID == name)
                let atoms = doc.draft.nodes.compactMap(\.operatorNameAtom)
                #expect(atoms.map(\.normalizedText) == ["a", "-", "b", "*", "c"])
                #expect(atoms.map(\.sourceText) == ["a", "−", "b", "∗", "c"])
                #expect(atoms.allSatisfy { $0.owner == owner.id })
                let substitutions = atoms.compactMap { OperatorDelimiterContract.glyphRecipe(id: $0.glyphRecipeID) }
                    .filter { $0.metricPolicy == .operatorNameSubstitution }
                #expect(substitutions.map(\.metricScalar) == [0x2212, 0x2217])
                #expect(substitutions.map(\.physicalScalar) == [45, 42])
                let xml = try OperatorCoverage.xml(doc, registry)
                let stack = intent.usesLimits(in: mode == .display ? .display : .text)
                #expect(try xml.nodes(forXPath: "//*[local-name()='" + (stack ? "munderover" : "msubsup") + "']").count == 1)
                #expect(try xml.nodes(forXPath: "//*[local-name()='mo']").map(\.stringValue).compactMap { $0 }.contains("\u{2061}"))
            }
        }
    }
}

@Test func schema5OperatorNamesKeepStructuredAndNestedOrdinaryGroups() throws {
    let registry = try OperatorCoverage.candidate()
    let doc = try OperatorCoverage.compile("\\mathbf{\\operatorname{a{b-c}\\frac{x}{y}d\\,e}}", registry)
    #expect(doc.draft.nodes.compactMap(\.operatorNameAtom).map(\.sourceText) == ["a", "d", "e"])
    #expect(doc.draft.nodes.filter { if case .fraction = $0.kind { true } else { false } }.count == 1)
    let xml = try OperatorCoverage.xml(doc, registry)
    #expect(try xml.nodes(forXPath: "//*[local-name()='mfrac']").count == 1)
    #expect(try xml.nodes(forXPath: "//*[local-name()='mspace'][@data-tex-mu='3']").count == 1)
    #expect(try xml.nodes(forXPath: "//*[local-name()='mi']/*[local-name()='mfrac']").isEmpty)
}

@Test func schema5SevenCompoundsCarryAuthenticatedOriginsAndBoundedWork() throws {
    let registry = try OperatorCoverage.candidate(), compiler = TeXCompiler(registry: registry)
    for name in ["\\limsup", "\\liminf", "\\injlim", "\\projlim", "\\argmin", "\\argmax", "\\plim"] {
        let doc = try OperatorCoverage.compile(name + "_a^b", registry)
        let owner = try #require(doc.draft.nodes.first { $0.operatorIntent?.definitionID == name })
        let builtin = try OperatorBuiltinDefinition(macroName: name)
        #expect(owner.origin.expansions.first?.operatorDefinition == builtin)
        #expect(try doc.draft.sources.primary.slice(owner.origin.expansions[0].invocation) == name)
        #expect(doc.draft.nodes.compactMap(\.glueIntent).count == (name == "\\plim" ? 0 : 1))
        if name == "\\plim" {
            #expect(owner.operatorIntent?.controls.first?.definitionID == name)
            #expect(owner.operatorIntent?.usesLimits(in: .text) == true)
        }
        _ = try OperatorCoverage.xml(doc, registry)
        if case .rejected(let errors) = try compiler.compile(OperatorCoverage.request(name, registry, budgets: .init(expansionSteps: 1))) {
            #expect(errors.map(\.code) == [.resourceExhausted])
        } else { Issue.record("Finite compound ignored expansion budget") }
    }
    let clean = try OperatorCoverage.compile("\\operatorname{}x", registry)
    #expect(clean.draft.nodes.compactMap(\.operatorNameAtom).isEmpty)
    _ = try OperatorCoverage.xml(clean, registry)
}
