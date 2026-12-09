/// Separate finite decoration role declaration; no native admission or atom-map expansion.
package enum OpenTypeW26DecorationContract {
    package static let profile: LayoutProfile = .openTypeW25V4
    package static let projectionProducer = "W26.B.OpenType.decorations.v1"
    package static let providerProducer = "W26.C.opentype-provider.decorations.v1"
    package static let metricsRevision = "W26.C.opentype-metrics.decorations.v1"
    package static let layoutPolicy = "W26.C.opentype-decorations.v1"
    package static let layoutProducer = "W26.C.opentype-layout.decorations.v1"
    package static let resourceRevision = "E26.STIXTwoMath.decorations.v1"
    package static let manifestSHA256 = "546f2e6c0c73872c2c041af5c76509b6995b5ac1d210fa75c09a758541e19ea7"
    package static let decorationRolesRevision = "E26.STIXTwoMath.decoration-roles.v1"
    package static let decorationRolesSHA256 = "dca1ab5bff0fbc407926540107d37e7d18761e4957c2530e0cd4117c86150a10"
    package static let decorationPhysicalGlyphCount = 61
    package static var logicalMapIdentity: RegistryIdentity {
        get throws { try OpenTypeW25Contract.logicalMapIdentity }
    }
    package static var resources: OpenTypeMathResourceIdentity {
        get throws { try .stixW26Decorations() }
    }
    package static let logicalScalars = OpenTypeW25Contract.logicalScalars
    package static let delimiterIDs = OpenTypeW25Contract.delimiterIDs
    /// Physical construction keys only; not new logical atom scalar authority.
    package static let decorationScalars: [DecorationKind: UInt32] = [
        .overbrace: 9182,
        .underbrace: 9183,
        .overbracket: 9140,
        .underbracket: 9141,
        .overgroup: 9184,
        .undergroup: 9185,
        .overleftarrow: 8592,
        .underleftarrow: 8592,
        .overrightarrow: 8594,
        .underrightarrow: 8594,
        .overleftrightarrow: 8596,
        .underleftrightarrow: 8596,
        .Overrightarrow: 8658,
        .overleftharpoon: 8636,
        .overrightharpoon: 8640,
    ]
}
