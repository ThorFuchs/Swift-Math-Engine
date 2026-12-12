import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog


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

