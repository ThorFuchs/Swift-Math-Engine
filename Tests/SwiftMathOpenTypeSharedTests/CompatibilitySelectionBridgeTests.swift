import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFontData
#if os(macOS)
import SwiftMathAppleFonts
#endif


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
