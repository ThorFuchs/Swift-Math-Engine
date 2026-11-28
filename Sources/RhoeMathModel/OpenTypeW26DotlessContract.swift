/// Explicit additive successor to v4; frozen contexts retain their own map.
/// Logical dotless characters are not physical dtls substitutions or fallback.
public enum OpenTypeW26DotlessContract {
    public static let profile: LayoutProfile = .openTypeW25V5
    public static let projectionProducer = "W26.B.OpenType.dotless.v1"
    public static let providerProducer = "W26.C.opentype-provider.dotless.v1"
    public static let metricsRevision = "W26.C.opentype-metrics.dotless.v1"
    public static let layoutPolicy = "W26.C.opentype-dotless.v1"
    public static let layoutProducer = "W26.C.opentype-layout.dotless.v1"
    public static let resourceRevision = "E26.STIXTwoMath.dotless.v1"
    public static let manifestSHA256 = "561172ccdac2fbe79fab5dcb5341e8b2096397b042990827f6228eb422ccc463"
    public static let logicalMapRevision = "W26.E.logical-dotless-envelope.v1"
    public static let logicalMapSHA256 = "ffa0e6e653cef149d263a93f2a5825d2ea1d0dd3814bcd94edd177dd80dff8e2"
    public static var logicalMapIdentity: RegistryIdentity {
        get throws { try .init(revision: logicalMapRevision, digest: SHA256Digest(logicalMapSHA256)) }
    }
    public static let logicalScalars = OpenTypeW25Contract.logicalScalars.union([0x1D6A4, 0x1D6A5])
    public static let delimiterIDs = OpenTypeW25Contract.delimiterIDs
    public static var resources: OpenTypeMathResourceIdentity {
        get throws { try .stixW26Dotless() }
    }
}
