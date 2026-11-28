/// Explicit additive structural context. Historical W25 v1 remains unchanged.
/// These exact resource bytes are reused; no GSUB, fallback or native card is implied.
public enum OpenTypeW26Contract {
    public static let profile: LayoutProfile = .openTypeW25V2
    public static let projectionProducer = "W26.B.OpenType.structural.v1"
    public static let providerProducer = "W26.C.opentype-provider.structural.v1"
    public static let metricsRevision = "W26.C.opentype-metrics.structural.v1"
    public static let layoutPolicy = "W26.C.opentype-structural.v1"
    public static let layoutProducer = "W26.C.opentype-layout.structural.v1"

    public static let resourceRevision = OpenTypeW25Contract.resourceRevision
    public static let manifestSHA256 = OpenTypeW25Contract.manifestSHA256
    public static let logicalMapRevision = OpenTypeW25Contract.logicalMapRevision
    public static let logicalMapSHA256 = OpenTypeW25Contract.logicalMapSHA256
    public static var logicalMapIdentity: RegistryIdentity {
        get throws { try OpenTypeW25Contract.logicalMapIdentity }
    }
    public static var resources: OpenTypeMathResourceIdentity {
        get throws { try .stixW25() }
    }
    public static let logicalScalars = OpenTypeW25Contract.logicalScalars
    public static let delimiterIDs = OpenTypeW25Contract.delimiterIDs
    /// A later physical feature selection needs its own reviewed resource closure.
    public static let featureSubstitutionsAdmitted = false
}
