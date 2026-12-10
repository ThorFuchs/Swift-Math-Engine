import Foundation
import SwiftMathDigest
import SwiftMathModel

extension RegistrySnapshot {
    package static var authoringPrimaryIdentity: RegistryIdentity {
        get throws { try .init(revision: "E14.authoring-primary.v1", digest: SHA256Digest("4d2fc525df96125b79a0e26985c965deeea4cb79dee7aefa17e2137551eb7fcb")) }
    }
}

extension RegistrySnapshot {
}
