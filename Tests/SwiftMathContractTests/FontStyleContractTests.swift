import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog

@Test func fontStyleScopeSchemaIsExplicitAndHistoricalEncodingOmitsNewFields() throws {
    let source = SourceDocument(key: .init(documentID: "E09.scope-structure", revision: 1), text: "", profile: .katex019)
    let node = NotationNode(id: .init(rawValue: 0), kind: .row([]), origin: .init(spans: [try source.span(0..<0)]), fontScope: .boldSymbol,
        mathStyle: .script, atomClassOverride: .relation)
    let draft = NotationDraft(sources: .init(primary: source), registry: try RegistrySnapshot.symbolsAllIdentity,
        mode: .display, producer: .manualContractFixture(id: "E09 empty typed scope; no source/native claim"), root: node.id,
        nodes: [node], atomContractRevision: FontStyleContract.revision)
    let document = try ValidatedNotationDocument(draft)
    #expect(document.schemaVersion == 4)
    #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(document)) == document)
    let legacy = NotationNode(id: node.id, kind: .row([]), origin: .init(spans: [try source.span(0..<0)]))
    let json = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(legacy)) as? [String: Any])
    #expect(json["fontRecipe"] == nil && json["fontScope"] == nil && json["mathStyle"] == nil && json["atomClassOverride"] == nil)
    #expect(throws: (any Error).self) {
        try ValidatedNotationDocument(.init(sources: draft.sources, registry: draft.registry, mode: draft.mode,
            producer: draft.producer, root: draft.root, nodes: draft.nodes, atomContractRevision: SymbolAtomContract.revision))
    }
}

@Test func fontRecipeCannotBeForgedByNamingARealPhysicalFont() throws {
    let recipe = FontAtomRecipe(id: "unreviewed", requestedAlphabet: .fraktur,
        source: .init(text: "A", role: .identifier, atomClass: .ordinary, variant: .normal),
        logicalText: "𝔄", physicalFace: .frakturBold, physicalScalar: 65,
        metricFace: .frakturRegular, metricScalar: 65, metricPolicy: .boldFrakturRegularMetrics,
        evidencePath: "not-authority", evidenceBlobSHA: String(repeating: "0", count: 40))
    #expect(!FontStyleContract.admits(recipe))
    #expect(KaTeXFontFace.allCases.count == 20)
    #expect(FontStyleContract.revision != SymbolAtomContract.revision)
}

@Test func finiteFontCompanionsKeepOriginalBytesAndRejectChangedDefinitions() throws {
    let definition = try FontBuiltinDefinition(macroName: "ℬ")
    #expect(definition.line == 257 && definition.replacement.text == "\\mathscr{B}")
    let source = SourceDocument(key: .init(documentID: "E09.font-provenance", revision: 1), text: "ℬ", profile: .katex019)
    let expansion = ExpansionOrigin(macroName: "ℬ", invocation: try source.span(0..<3), definition: nil, fontDefinition: definition)
    try SourceArchive(primary: source).validate(.init(spans: [try source.span(0..<3)], expansions: [expansion]))
    var json = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(definition)) as? [String: Any])
    json["line"] = 258
    #expect(throws: (any Error).self) { try JSONDecoder().decode(FontBuiltinDefinition.self, from: JSONSerialization.data(withJSONObject: json)) }
    #expect(throws: (any Error).self) { try FontBuiltinDefinition(macroName: "\\mathbf") }
    #expect(FontStyleRegistry.fontCommands.count == 16 && FontStyleRegistry.styleCommands.count == 4)
}



