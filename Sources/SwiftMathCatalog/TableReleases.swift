import Foundation
import SwiftMathDigest
import SwiftMathModel

/// Explicit new source selection. Shared-data admission is not a native execution card.
extension RegistrySnapshot {
    package static var tablesPrimaryIdentity: RegistryIdentity {
        get throws { try .init(revision: "E13.tables-primary.v1", digest: SHA256Digest("ca4eaeab075c62b1052d489846687b00875001950a54b4f6b81d5b4a7c6d6095")) }
    }

}
