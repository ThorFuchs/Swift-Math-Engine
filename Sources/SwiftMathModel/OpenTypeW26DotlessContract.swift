/// Explicit additive successor to v4; frozen contexts retain their own map.
/// Logical dotless characters are not physical dtls substitutions or fallback.
package enum OpenTypeW26DotlessContract {
    package static let profile: LayoutProfile = .openTypeW25V5
    package static let projectionProducer = "W26.B.OpenType.dotless.v1"
    package static let providerProducer = "W26.C.opentype-provider.dotless.v1"
    package static let metricsRevision = "W26.C.opentype-metrics.dotless.v1"
    package static let layoutPolicy = "W26.C.opentype-dotless.v1"
    package static let layoutProducer = "W26.C.opentype-layout.dotless.v1"
    package static let resourceRevision = "E26.STIXTwoMath.dotless.v1"
    package static let manifestSHA256 = "561172ccdac2fbe79fab5dcb5341e8b2096397b042990827f6228eb422ccc463"
    package static let logicalMapRevision = "W26.E.logical-dotless-envelope.v1"
    package static let logicalMapSHA256 = "ffa0e6e653cef149d263a93f2a5825d2ea1d0dd3814bcd94edd177dd80dff8e2"
    package static var logicalMapIdentity: RegistryIdentity {
        get throws { try .init(revision: logicalMapRevision, digest: SHA256Digest(logicalMapSHA256)) }
    }
    package static let logicalScalars = OpenTypeW25Contract.logicalScalars.union([0x1D6A4, 0x1D6A5])
    package static let delimiterIDs = OpenTypeW25Contract.delimiterIDs
    package static var resources: OpenTypeMathResourceIdentity {
        get throws { try .stixW26Dotless() }
    }
}
