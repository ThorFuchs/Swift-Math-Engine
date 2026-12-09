import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog

@Test func featureDotlessSelectionConservesOriginalPrimaryAndAddsOnlyTwoPinnedAliases() throws {
    let old = try RegistrySnapshot.featuresPrimary(), next = try RegistrySnapshot.featuresPrimaryDotless()
    #expect(old.identity == (try RegistrySnapshot.featuresPrimaryIdentity))
    #expect(next.identity == (try RegistrySnapshot.featuresPrimaryDotlessIdentity))
    #expect(old.identity != next.identity)
    #expect(next.manifest.commands == old.manifest.commands)
    #expect(next.manifest.symbols.count == old.manifest.symbols.count + 2)
    #expect(Array(next.manifest.symbols.prefix(old.manifest.symbols.count)) == old.manifest.symbols)
    #expect(next.manifest.fontStyle == old.manifest.fontStyle)
    #expect(next.manifest.featureFamily == old.manifest.featureFamily)
    #expect(PinnedBuiltinDefinition.names.count == 25)
    for name in PinnedBuiltinDefinition.names {
        let bytes = try InspectionEncoding.encode(PinnedBuiltinDefinition(macroName: name))
        let object = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        #expect(object["coreText"] == nil)
    }
    for name in PinnedBuiltinDefinition.featureDotlessNames {
        #expect(!old.manifest.symbols.contains { $0.input == name })
        let symbol = try #require(next.manifest.symbols.first { $0.input == name })
        let definition = try #require(symbol.builtinAlias)
        #expect(definition.recipe == .dualOutputDotless)
        #expect(symbol.coreText == definition.coreText)
        #expect(symbol.text != symbol.coreText)
        #expect(definition.replacement.text == "\\html@mathml{" + definition.target + "}{" + definition.coreText! + "}")
        var edited = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(definition)) as? [String: Any])
        edited["coreText"] = definition.text
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(PinnedBuiltinDefinition.self, from: JSONSerialization.data(withJSONObject: edited))
        }
    }
}

@Test func featureDotlessProvenanceRequiresActualInvocationAndRejectsOldContract() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    for name in PinnedBuiltinDefinition.featureDotlessNames {
        let definition = try PinnedBuiltinDefinition(macroName: name)
        let source = SourceDocument(key: .init(documentID: "E16.dotless-contract", revision: 1), text: name, profile: .katex019)
        let span = try source.span(0..<name.utf8.count)
        let node = NotationNode(id: .init(rawValue: 0),
            kind: .atom(text: definition.text, role: .identifier, atomClass: .ordinary, variant: definition.variant),
            origin: .init(spans: [span], expansions: [.init(macroName: name, invocation: span, definition: nil, pinnedDefinition: definition)]),
            compatibilityFace: definition.compatibilityFace, coreText: definition.coreText)
        let draft = NotationDraft(sources: .init(primary: source), registry: registry.identity, mode: .inline,
            producer: .manualContractFixture(id: "E16.dotless-contract"), root: node.id, nodes: [node], atomContractRevision: FeatureContract.revision)
        let document = try ValidatedNotationDocument(draft)
        #expect(document.schemaVersion == 8)
        #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(document)) == document)
        let old = NotationDraft(sources: draft.sources, registry: draft.registry, mode: draft.mode, producer: draft.producer,
            root: draft.root, nodes: draft.nodes, atomContractRevision: AuthoringContract.revision)
        #expect(throws: (any Error).self) { try ValidatedNotationDocument(old) }
        let wrong = SourceDocument(key: source.key, text: String(repeating: "x", count: name.utf8.count), profile: .katex019)
        #expect(throws: (any Error).self) { try SourceArchive(primary: wrong).validate(node.origin) }
        let exactBytes = source.text.utf8.count + definition.replacement.text.utf8.count
        let budget = EngineBudgets(sourceBytes: exactBytes - 1)
        #expect(throws: (any Error).self) { try ValidatedNotationDocument(draft, budgets: budget) }
    }
}
