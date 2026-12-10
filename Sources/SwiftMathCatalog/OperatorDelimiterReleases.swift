import Foundation
import SwiftMathDigest
import SwiftMathModel

/// Explicit W10 selectors. Calling these does not choose a global/default context;
/// native admission requires the matching actual E card/composition and C profile.
extension RegistrySnapshot {
    package static var operatorsAndFunctionsIdentity: RegistryIdentity {
        get throws { try .init(revision: "E10.operators-functions.v1", digest: SHA256Digest("8c655283b67e9f8e1e52e939b0815f22e23cf5a6f8ac6cdc2ce098db6598fd59")) }
    }
    package static var operatorsAndDelimitersIdentity: RegistryIdentity {
        get throws { try .init(revision: "E10.operators-delimiters.v1", digest: SHA256Digest("53d37d78be3be138bc3710e928828a7fb3be89a3e6ccb6a270ecf73d8d194e2f")) }
    }
}
