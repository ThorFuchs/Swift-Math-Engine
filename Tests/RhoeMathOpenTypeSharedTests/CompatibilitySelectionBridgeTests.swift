import Testing
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathFontData

@Test func w18CompatibilityPreparationRequiresItsExactNewSelection() throws {
    let registry = try RegistrySnapshot.featuresStretchDotless()
    let selection = try registry.featureSelection()
    let context = KaTeXPreparationContext.featuresStretchDotless
    #expect(context.usesCompatibilityStretchContract)
    #expect(context.usesFeatureDotlessContract)
    #expect(context.layoutProfile == .rhoeTeXFeaturesV2)
    try context.validateFeatureSelection(selection, registry: registry.identity)
    #expect(throws: (any Error).self) { try context.validateFeatureSelection(nil, registry: registry.identity) }
    #expect(throws: (any Error).self) {
        try context.validateFeatureSelection(.init(registry: registry.identity, tier: .primary), registry: registry.identity)
    }
    for old in [KaTeXPreparationContext.featuresPrimary, .featuresPrimaryDotless, .authoringStretch, .legacy] {
        #expect(throws: (any Error).self) { try old.validateFeatureSelection(selection, registry: registry.identity) }
    }
    let primary = try RegistrySnapshot.featuresPrimaryDotless()
    #expect(throws: (any Error).self) {
        try context.validateFeatureSelection(primary.featureSelection(), registry: primary.identity)
    }
    try KaTeXPreparationContext.featuresPrimaryDotless.validateFeatureSelection(primary.featureSelection(), registry: primary.identity)
}
