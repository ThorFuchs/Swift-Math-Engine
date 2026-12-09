import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog

/// Shared contract/data checks only: no parser/native/browser admission.
@Test func w24ExactSelectionPreservesHistoricalSource() throws {
    let old = try RegistrySnapshot.w23CommonSource(), current = try RegistrySnapshot.w24EverydaySource()
    #expect(old.identity == (try W23Contract.sourceRegistry))
    #expect(current.identity == (try W24Contract.sourceRegistry))
    #expect(current.manifest.symbols.count == old.manifest.symbols.count + 1)
    #expect(Array(current.manifest.symbols.dropLast()) == old.manifest.symbols)
    #expect(old.symbol(for:"𝛼") == nil)
    let literal = try #require(current.symbol(for:"𝛼"))
    #expect(literal.fontRecipeID == W24Contract.intrinsicAlphaRecipeID)
    let recipe = try #require(FontStyleContract.recipe(id:W24Contract.intrinsicAlphaRecipeID))
    #expect(recipe.logicalText == "𝛼")
    #expect(recipe.physicalScalar == 0x03B1 && recipe.metricScalar == 0x03B1)
    #expect(recipe.requestedAlphabet == .normal && recipe.correction == .raw)
    #expect(current.manifest.w24Practical == W24SourceSelection())
    #expect(!old.isW24EverydaySource)
    _ = try current.featureSelection()
    _ = try current.operatorDelimiterSelection()
}

@Test func w24PinnedRelationChargesAndIndependentDefinitions() throws {
    for (name,charge) in [("\\neq",4),("\\ne",5),("≠",5),("\\notin",2),("∉",3)] {
        let value = try RelationBuiltinDefinition(macroName:name)
        try value.validate()
        #expect(value.expansionSteps == charge && value.expansionHops.count == charge)
        #expect(Set(value.definitionSources.map(\.key)).count == value.definitionSources.count)
        #expect(value.definitionSources.first == value.replacement)
        let bytes = try JSONEncoder().encode(value)
        #expect(try JSONDecoder().decode(RelationBuiltinDefinition.self,from:bytes) == value)
    }
}

@Test func w24RelationMetadataRejectsChangedChargesAndCanonicalLookalikes() throws {
    #expect(throws:(any Error).self) { try RelationBuiltinDefinition(macroName:"=\u{0338}") }
    #expect(throws:(any Error).self) { try RelationBuiltinDefinition(macroName:"\\def") }
    let value = try RelationBuiltinDefinition(macroName:"\\neq")
    var object = try #require(JSONSerialization.jsonObject(with:JSONEncoder().encode(value)) as? [String:Any])
    object["expansionSteps"] = 1
    let corrupt = try JSONSerialization.data(withJSONObject:object)
    #expect(throws:(any Error).self) { try JSONDecoder().decode(RelationBuiltinDefinition.self,from:corrupt) }
    let intent = try NegatedRelationIntent(builtinName:"\\notin")
    var bad = try #require(JSONSerialization.jsonObject(with:JSONEncoder().encode(intent)) as? [String:Any])
    bad["kind"] = "notEqual"
    let wrong = try JSONSerialization.data(withJSONObject:bad)
    #expect(throws:(any Error).self) { try JSONDecoder().decode(NegatedRelationIntent.self,from:wrong) }
}

@Test func w24SelectionCannotBeSmuggledIntoFrozenMain9() throws {
    var old = try #require(JSONSerialization.jsonObject(with:RegistrySnapshot.w23CommonSourceManifestData()) as? [String:Any])
    old["w24Practical"] = try JSONSerialization.jsonObject(with:JSONEncoder().encode(W24SourceSelection()))
    let manifest = try JSONDecoder().decode(RegistryManifest.self,from:JSONSerialization.data(withJSONObject:old))
    #expect(throws:(any Error).self) { try RegistrySnapshot(identity:W23Contract.sourceRegistry,manifest:manifest) }
}
