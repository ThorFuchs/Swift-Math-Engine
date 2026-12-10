import Foundation
import SwiftMathDigest
import SwiftMathModel

/// Explicit new source selection. Shared-data admission is not a native execution card.
extension RegistrySnapshot {
    package static var tablesPrimaryIdentity: RegistryIdentity {
        get throws { try .init(revision: "E13.tables-primary.v1", digest: SHA256Digest("ca4eaeab075c62b1052d489846687b00875001950a54b4f6b81d5b4a7c6d6095")) }
    }
    package static var tablesStretchIdentity: RegistryIdentity {
        get throws { try .init(revision: "E13.tables-stretch.v1", digest: SHA256Digest("76e19710ba23b5d9679bc77415f4763b2cd603e1b2815376a5a58fd72ea2dbb4")) }
    }

}
