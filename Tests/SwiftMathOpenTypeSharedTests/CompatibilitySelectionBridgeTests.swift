import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFontData
#if os(macOS)
import SwiftMathAppleFonts
#endif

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

#if os(macOS)
@Test func w18CompatibilityBridgeCreatesOneRealVerifiedOwnerAndConservesOldProfile() throws {
    let registry = try RegistrySnapshot.featuresStretchDotless()
    let owner = try KaTeXFontProvider(context: .featuresStretchDotless, selection: registry.fontStyleSelection(),
        operatorSelection: registry.operatorDelimiterSelection(), tableSelection: registry.tableSelection(),
        authoringSelection: registry.authoringSelection(), featureSelection: registry.featureSelection())
    defer { try? owner.close() }
    #expect(owner.context == .featuresStretchDotless)
    #expect(owner.producerRevision == "W18.C.katex-provider.features-stretch-dotless.v1")
    #expect(owner.metrics.producerRevision == "W18.C.katex-metrics.features-stretch-dotless.v1")
    #expect(owner.closure.stage == .observed)
    #expect(owner.context.layoutProfile == .rhoeTeXFeaturesV2)
    #expect(KaTeXPreparationContext.featuresPrimaryDotless.layoutProfile == .rhoeTeXFeaturesV1)
}
#endif
