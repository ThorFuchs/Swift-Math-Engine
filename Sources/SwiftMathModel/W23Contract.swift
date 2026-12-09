import Foundation

/// Versioned candidate identifiers, not evidence of implementation or admission.
/// Historical EngineContract, selectors, wire keys and producers stay unchanged.
package enum W23Contract {
    package static let revision = "W23.CommonSource.v1"
    package static let schemaVersion = 9
    package static let katexVersion = "0.19.1"
    package static let katexCommit = "8000fbd4e29cca2c0cb1e88b745af3ed2f436b66"
    package static let rawPercentFixCommit = "6971e5ccf27581e768e8353d94ccc7b6f6553d4a"
    package static let sourceProfile = SourceProfile.katex0191
    package static let registryRevision = "E23.common-source.v1"
    package static let registryDigest = "b5d5946c413a2c650b76164f6fb745adaca57b14cc6c7d662b46d3d7acae7624"
    package static var sourceRegistry: RegistryIdentity {
        get throws { try .init(revision: registryRevision, digest: SHA256Digest(registryDigest)) }
    }
    package static let compilerProducer = "W23.B.TeX.common.v1"
    package static let openTypeProjectionProducer = "W23.B.OpenType.common.v1"
    package static let mathMLTarget = CoreTarget.presentationW23
    package static let rc1Admitted = false
}
