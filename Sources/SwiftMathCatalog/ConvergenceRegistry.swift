import Foundation
import SwiftMathDigest
import SwiftMathModel

extension RegistrySnapshot {
    /// Explicit W19 silent ignored-equation-break policy; old e727 stays frozen.
    package static var featuresConvergenceDotlessIdentity: RegistryIdentity {
        get throws { try FeatureContract.convergenceSourceRegistry }
    }
}
