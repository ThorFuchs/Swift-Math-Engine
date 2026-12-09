import Foundation
import SwiftMathDigest
import SwiftMathModel

extension RegistrySnapshot {
    /// Explicit W19 silent ignored-equation-break policy; old e727 stays frozen.
    package static var featuresConvergenceDotlessIdentity: RegistryIdentity {
        get throws { try FeatureContract.convergenceSourceRegistry }
    }
    package static func featuresConvergenceDotlessManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e19-features-display-dotless-v1", withExtension: "json") else {
            throw ContractError.invalid("Missing explicit W19 convergence registry")
        }
        return try Data(contentsOf: url)
    }
    package static func featuresConvergenceDotless() throws -> Self {
        let data = try featuresConvergenceDotlessManifestData(), identity = try featuresConvergenceDotlessIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("Changed W19 convergence registry")
        }
        return try Self(identity:identity, manifest:JSONDecoder().decode(RegistryManifest.self,from:data))
    }
}
