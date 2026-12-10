import Foundation
import SwiftMathDigest
import SwiftMathModel

extension RegistrySnapshot {
    package static var fontsF2DotlessIdentity: RegistryIdentity {
        get throws { try .init(revision: "E09.fonts-f2-dotless.v1", digest: SHA256Digest("5057d7da1e06523d6e88060c05a14efa2f68fecfa319e20c1af8de12d5dfcb6f")) }
    }
}
