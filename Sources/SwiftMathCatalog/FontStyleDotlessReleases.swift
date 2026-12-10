import Foundation
import SwiftMathDigest
import SwiftMathModel

extension RegistrySnapshot {
    package static var fontsF1DotlessIdentity: RegistryIdentity {
        get throws { try .init(revision: "E09.fonts-f1-dotless.v1", digest: SHA256Digest("56e04a7c7540c7b8bd12a6f7560c1eb4ee0abe28a0f8e36ccd667c3a97d804d1")) }
    }
    package static var fontsF2DotlessIdentity: RegistryIdentity {
        get throws { try .init(revision: "E09.fonts-f2-dotless.v1", digest: SHA256Digest("5057d7da1e06523d6e88060c05a14efa2f68fecfa319e20c1af8de12d5dfcb6f")) }
    }
}
