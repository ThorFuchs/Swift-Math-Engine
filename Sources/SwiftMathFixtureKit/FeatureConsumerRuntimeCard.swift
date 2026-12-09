import Foundation
import SwiftMathModel

/// Finite staging bridge to E16's released engine. Parsing this card proves
/// identity only; current-ID, report and GUI outcomes require separate evidence.
package struct FeatureConsumerRuntimeCard: Sendable {
    package static let context = "features-primary-dotless-v1"
    package static let implementationSHA = "00586a992ab5c599f33202712e30743325657009"
    package static let cardSHA256 = "e4b9e468eb01af4604e47d078825c1d7e08bc014026f9c29b856fc68e62b0c12"
    package let resources: FontClosure
    package let registry: RegistryIdentity
    package let budgets: EngineBudgets
    private struct Payload: Decodable {
        let schemaRevision, runtimeContext, implementationSHA, operationCheckpointSHA: String
        let catalogSHA256, preparationContext, notationContract: String
        let notationSchemaVersion: Int
        let registry: RegistryIdentity
        let budgets: EngineBudgets
        let layoutProfile: LayoutProfile
        let compilerProducer, providerProducer, metricsProducer, layoutProducer: String
        let coreProducer, corePolicy, rendererRevision, engineAdmission, engineCardSHA256: String
        let resources: FontClosure
    }
    package static func validate(_ data: Data) throws -> Self {
        guard NativeEvidenceDigest.bytes(data) == cardSHA256 else {
            throw CatalogError.invalid("Feature consumer card bytes differ from the released staging binding")
        }
        let p = try JSONDecoder().decode(Payload.self, from: data)
        guard p.schemaRevision == "E17.feature-consumer-runtime.v1", p.runtimeContext == context,
              p.implementationSHA == implementationSHA, p.operationCheckpointSHA == implementationSHA,
              p.preparationContext == "W16.C.features-primary-dotless.v1",
              p.registry.revision == "E16.features-primary-dotless.v1",
              p.registry.digest.hex == "cebd4fe1d6a8631ac0daa31597683a6358f765cf4f0a4e0d98d24bb7ef0e19f2",
              p.budgets == EngineBudgets(), p.layoutProfile == .rhoeTeXFeaturesV1,
              p.notationSchemaVersion == 8, p.notationContract == "W16.FEATURES.v1",
              p.compilerProducer == "W16.B.TeX.features-dotless.v1",
              p.providerProducer == "W16.C.katex-provider.features-dotless.v1",
              p.metricsProducer == "W16.C.katex-metrics.features-dotless.v1",
              p.layoutProducer == "W16.C.katex-layout.features-dotless.v1",
              p.coreProducer == "W16.B.Core.features.v1", p.corePolicy == "W16.Core.features.target.v1",
              p.rendererRevision == "W01.D.quartz.v1",
              p.engineAdmission == "ef4270669985303f57b2592694c58ef4f8cb160f",
              p.engineCardSHA256 == "7c744502754067f62948bf308fe34c4d1fae05ffa2b681302eeba5bf5d9a2ff7",
              p.catalogSHA256 == (try FixtureCatalogAdmission.current()).catalogSHA256,
              p.resources.stage == .observed, p.resources.fonts.count == 19 else {
            throw CatalogError.invalid("Feature consumer staging tuple differs from the released engine")
        }
        return Self(resources: p.resources, registry: p.registry, budgets: p.budgets)
    }
}
