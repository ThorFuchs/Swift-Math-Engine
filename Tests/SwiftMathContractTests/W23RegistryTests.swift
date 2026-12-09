import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog

@Test func w23RegistryUsesNewPinAndPreservesTheLegacySelection() throws {
    let old = try RegistrySnapshot.featuresConvergenceDotless()
    let selected = try RegistrySnapshot.w23CommonSource()
    #expect(selected.isW23CommonSource)
    #expect(!old.isW23CommonSource)
    #expect(selected.identity == (try W23Contract.sourceRegistry))
    #expect(old.manifest.sourceProfile == .katex019)
    #expect(old.manifest.upstreamCommit == EngineContract.katexCommit)
    #expect(selected.manifest.symbols == old.manifest.symbols)
    #expect(selected.manifest.commands == old.manifest.commands)
    #expect(try selected.fontStyleSelection().registry == selected.identity)
    #expect(try selected.operatorDelimiterSelection().registry == selected.identity)
    #expect(try selected.tableSelection().registry == selected.identity)
    #expect(try selected.authoringSelection().registry == selected.identity)
    #expect(try selected.featureSelection().registry == selected.identity)
}

@Test func w23RegistryRejectsForgedSourceAndChangedPayloadWithAValidIdentity() throws {
    let data = try RegistrySnapshot.w23CommonSourceManifestData()
    let original = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    for key in ["sourceProfile", "upstreamCommit", "revision", "symbols"] {
        var changed = original
        switch key {
        case "sourceProfile": changed[key] = SourceProfile.katex019.rawValue
        case "upstreamCommit": changed[key] = EngineContract.katexCommit
        case "revision": changed[key] = "forged.W23"
        default: changed[key] = Array((original[key] as! [[String: Any]]).dropLast())
        }
        let manifest = try JSONDecoder().decode(RegistryManifest.self,
            from: JSONSerialization.data(withJSONObject: changed))
        #expect(throws: (any Error).self) {
            try RegistrySnapshot(identity: W23Contract.sourceRegistry, manifest: manifest)
        }
    }
    var changedLegacy = try #require(JSONSerialization.jsonObject(with:
        RegistrySnapshot.featuresConvergenceDotlessManifestData()) as? [String: Any])
    changedLegacy["sourceProfile"] = SourceProfile.katex0191.rawValue
    let legacyManifest = try JSONDecoder().decode(RegistryManifest.self,
        from: JSONSerialization.data(withJSONObject: changedLegacy))
    #expect(throws: (any Error).self) {
        try RegistrySnapshot(identity: RegistrySnapshot.featuresConvergenceDotless().identity,
            manifest: legacyManifest)
    }
}

@Test func w23SelectedFontMembershipMatchesExactRegistryAndRejectsSupersededRecipes() throws {
    let registry = try RegistrySnapshot.w23CommonSource()
    let selected = try #require(registry.manifest.fontStyle).recipeIDs
    #expect(Set(selected) == W23Contract.selectedFontRecipeIDs)
    #expect(selected.count == 6611)
    for id in selected {
        #expect(try W23Contract.admitsSelectedFontRecipe(#require(FontStyleContract.recipe(id: id))))
    }
    let excluded = FontStyleContract.recipes.filter { !W23Contract.selectedFontRecipeIDs.contains($0.id) }
    #expect(excluded.count == 24)
    #expect(excluded.allSatisfy { !W23Contract.admitsSelectedFontRecipe($0) })
    #expect(try Set(RegistrySnapshot.w23RawDataLiteral().manifest.fontStyle!.recipeIDs) == Set(selected))
}
