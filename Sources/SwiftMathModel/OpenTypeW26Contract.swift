/// Explicit additive structural context. Historical W25 v1 remains unchanged.
/// These exact resource bytes are reused; no GSUB, fallback or native card is implied.
package enum OpenTypeW26Contract {
    package static let profile: LayoutProfile = .openTypeW25V2
    package static let projectionProducer = "W26.B.OpenType.structural.v1"
    package static let providerProducer = "W26.C.opentype-provider.structural.v1"
    package static let metricsRevision = "W26.C.opentype-metrics.structural.v1"
    package static let layoutPolicy = "W26.C.opentype-structural.v1"
    package static let layoutProducer = "W26.C.opentype-layout.structural.v1"

    package static let resourceRevision = OpenTypeW25Contract.resourceRevision
    package static let manifestSHA256 = OpenTypeW25Contract.manifestSHA256
    package static let logicalMapRevision = OpenTypeW25Contract.logicalMapRevision
    package static let logicalMapSHA256 = OpenTypeW25Contract.logicalMapSHA256
    package static var logicalMapIdentity: RegistryIdentity {
        get throws { try OpenTypeW25Contract.logicalMapIdentity }
    }
    package static var resources: OpenTypeMathResourceIdentity {
        get throws { try .stixW25() }
    }
    package static let logicalScalars = OpenTypeW25Contract.logicalScalars
    package static let delimiterIDs = OpenTypeW25Contract.delimiterIDs
    /// A later physical feature selection needs its own reviewed resource closure.
    package static let featureSubstitutionsAdmitted = false
}
