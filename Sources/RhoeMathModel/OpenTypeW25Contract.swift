/// Explicit structural selection. No new source grammar, native capability or font fallback.
public enum OpenTypeW25Contract {
    public static let resourceRevision = "E25.STIXTwoMath.structural.v1"
    public static let manifestSHA256 = "d96dea0835c562d310025acef9613d30e4363b228f668104b7d122b4618a58e1"
    public static let projectionProducer = "W25.B.OpenType.structural.v1"
    public static let providerProducer = "W25.C.opentype-provider.structural.v1"
    public static let metricsRevision = "W25.C.opentype-metrics.structural.v1"
    public static let layoutPolicy = "W25.C.opentype-structural.v1"
    public static let layoutProducer = "W25.C.opentype-layout.structural.v1"
    public static let logicalMapRevision = "W25.E.logical-structural-envelope.v1"
    public static let logicalMapSHA256 = "6e736b74b8573bc7e2ee8d3f8345035ec1a584077a28358b2ef3908b2ec5657e"
    public static var logicalMapIdentity: RegistryIdentity {
        get throws { try .init(revision: logicalMapRevision, digest: SHA256Digest(logicalMapSHA256)) }
    }
    public static let accentScalars: Set<UInt32> = [0x0300,0x0301,0x0302,0x0303,0x0304,0x0306,0x0307,0x0308,0x030A,0x030C,0x20D7]
    public static let logicalScalars = OpenTypeW24Contract.logicalScalars.union(accentScalars)
    public static let delimiterIDs = OpenTypeW24Contract.delimiterIDs
}
