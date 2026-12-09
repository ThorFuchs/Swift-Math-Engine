/// Exact new source/resource selection; no native capability or glyph fallback is implied.
public enum OpenTypeW24Contract {
    public static let resourceRevision = "E24.STIXTwoMath.everyday.v2"
    public static let manifestSHA256 = "19797958f73743842d0eccc00405d4545151c4ec866111ecda51ce95b710e8a2"
    public static let metricsRevision = "W24.C.opentype-metrics.everyday.v1"
    public static let layoutPolicy = "W24.C.opentype-everyday.v1"
    public static let logicalMapRevision = "W24.E.logical-everyday-envelope.v2"
    public static let logicalMapSHA256 = "dd620d6383a0111efad4cf848fdfb45dab8fd22249467fd3fac6860f9126a313"
    public static var logicalMapIdentity:RegistryIdentity {
        get throws { try .init(revision:logicalMapRevision,digest:SHA256Digest(logicalMapSHA256)) }
    }
    public static let logicalScalars:Set<UInt32> = OpenTypeW23Contract.logicalScalars.union([0x2A,0x2D,0x2209,0x2260])
    public static let delimiterIDs = OpenTypeW23Contract.delimiterIDs
}
