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

@Test func fontSelectionsBindClosedRecipesAndPreserveIntrinsicWideIntent() throws {
    let f1 = try RegistrySnapshot.fontsF1(), f2 = try RegistrySnapshot.fontsF2()
    #expect(f1.manifest.symbols.count == 865 && f2.manifest.symbols.count == 1438)
    #expect(f1.manifest.fontStyle?.commands.count == 16 && f1.manifest.fontStyle?.styles.count == 4)
    #expect(f1.symbol(for: "𝐀") == nil && f2.symbol(for: "𝐀")?.fontRecipeID != nil)
    #expect(f1.symbol(for: "(")?.atomClass == .open && f1.symbol(for: ")")?.atomClass == .close)
    #expect(try RegistrySnapshot.symbolsAll().symbol(for: "(") == nil)
    let selection = try f2.fontStyleSelection()
    #expect(selection.registry == f2.identity && selection.recipes.count == 6611)
    #expect(Set(selection.recipeIDs).isSubset(of: Set(FontStyleContract.recipes.map(\.id))))
    #expect(throws: (any Error).self) { try FontStyleSelection(registry: f2.identity, recipeIDs: ["unknown"]) }
    let literal = try #require(f2.symbol(for: "𝐀")?.fontRecipeID.flatMap { f2.fontRecipe(id: $0) })
    #expect(literal.sourceKind == .wideLiteral && literal.requestedAlphabet == nil && literal.logicalText == "𝐀")
    let source = SourceDocument(key: .init(documentID: "E09.structural-wide", revision: 1), text: "𝐀", profile: .katex019)
    let atom = NotationNode(id: .init(rawValue: 1), kind: .atom(text: literal.physicalText,
        role: literal.source.role, atomClass: literal.source.atomClass, variant: literal.source.variant),
        origin: .init(spans: [try source.span(0..<4)]), fontRecipe: literal)
    let row = NotationNode(id: .init(rawValue: 0), kind: .row([atom.id]), origin: atom.origin, fontScope: .roman)
    let doc = try ValidatedNotationDocument(.init(sources: .init(primary: source), registry: f2.identity,
        mode: .inline, producer: .manualContractFixture(id: "E09 exact intrinsic typed fixture; no source/native execution"),
        root: row.id, nodes: [row, atom], atomContractRevision: FontStyleContract.revision))
    #expect(doc.schemaVersion == 4)
    #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(doc)) == doc)
    let missing = try FontBuiltinDefinition(macroName: "\\Bbbk")
    #expect(missing.alphabet == .doubleStruck && missing.target == "k")
}

@Test func refinedDotlessContextPreservesOldRecipesAndRejectsMixedAuthorities() throws {
    let old = try RegistrySnapshot.fontsF2(), refined = try RegistrySnapshot.fontsF2Dotless()
    #expect(old.identity != refined.identity && old.manifest.symbols == refined.manifest.symbols)
    let oldValues = try old.fontStyleSelection().recipes
    let refinedValues = try refined.fontStyleSelection().recipes
    let previous = try #require(oldValues.first { $0.nativeGap == .unpinnedFallback && $0.physicalScalar == 305 })
    let current = try #require(refined.fontRecipe(source: previous.source, requestedAlphabet: previous.requestedAlphabet))
    #expect(current.nativeGap == nil && current.id != previous.id)
    #expect(current.physicalFace == previous.physicalFace && current.metricFace == previous.metricFace)
    #expect(FontStyleContract.admits(previous) && FontStyleContract.admits(current))
    #expect(FontStyleContract.recipe(source: previous.source, requestedAlphabet: previous.requestedAlphabet) == nil)
    #expect(old.fontRecipe(source: previous.source, requestedAlphabet: previous.requestedAlphabet) == previous)
    #expect(refinedValues.filter { $0.nativeGap != nil }.count == 9)
    #expect(oldValues.filter { $0.nativeGap != nil }.count == 33)
    #expect(throws: (any Error).self) {
        try FontStyleSelection(registry: refined.identity, recipeIDs: [previous.id, current.id])
    }
    let mixed = FontStyleRegistry(commands: [], styles: [], recipeIDs: [previous.id, current.id], builtinNames: [])
    #expect(throws: (any Error).self) { try mixed.validate() }
}

@Test func selectedFontSourceKeysHaveOneMeaningAndUprightAliasesDoNotOverrideLiteralItalic() throws {
    let registry = try RegistrySnapshot.fontsF2()
    let recipes = try registry.fontStyleSelection().recipes
    let keys = try recipes.map { try FontStyleContract.resolutionKey(source: $0.source, requestedAlphabet: $0.requestedAlphabet) }
    #expect(Set(keys).count == keys.count)
    let input = try #require(registry.symbol(for: "Κ"))
    let source = FontSourceAtom(text: input.text, role: input.role, atomClass: input.atomClass,
        variant: input.variant, compatibilityFace: input.compatibilityFace, coreText: input.coreText)
    let italic = try #require(registry.fontRecipe(source: source, requestedAlphabet: .textItalic))
    let roman = try #require(registry.fontRecipe(source: source, requestedAlphabet: .roman))
    #expect(italic.physicalFace == .mainItalic && italic.logicalText == "𝐾")
    #expect(roman.physicalFace == .mainRegular && roman.logicalText == "K")
}
