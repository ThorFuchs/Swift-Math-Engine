/// Finite physical-role selection. This declaration is not a native card.
/// Global FontResource.features stays empty; C performs explicit authenticated
/// substitutions, retaining logical text and the original source/IR/Core.
package enum OpenTypeW26AccentContract {
    package static let profile: LayoutProfile = .openTypeW25V3
    package static let projectionProducer = "W26.B.OpenType.accents.v1"
    package static let providerProducer = "W26.C.opentype-provider.accents.v1"
    package static let metricsRevision = "W26.C.opentype-metrics.accents.v1"
    package static let layoutPolicy = "W26.C.opentype-accents.v1"
    package static let layoutProducer = "W26.C.opentype-layout.accents.v1"
    package static let resourceRevision = "E26.STIXTwoMath.accents.v1"
    package static let manifestSHA256 = "530dfa3e6e1b6ee1d256df4a1fcef4837c844bbd11ae467cdb20ba2d98ba13cd"
    package static let physicalRolesRevision = "E26.STIXTwoMath.accent-roles.v1"
    package static let physicalRolesSHA256 = "a314b051ae9811c69d32cef87af132a57f1ff36e8ffcd281f8df9d0aaf0f0a28"
    package static let gsubSHA256 = "2692052a2b2dd66ef649980eb90ef500adca39d91eabdf7617d2f915a3dcd567"
    package static let physicalClosureCount = 95
    package static let baseHeightPolicy = "W26.E.post-dtls-ink-top.v1"
    /// Compare actual post-dtls nucleus ink top in its font design units strictly
    /// greater than this value, before accent placement and after width selection.
    package static let flattenedAccentBaseHeight: Double = 656
    package enum PhysicalRole: String, Codable, Hashable, Sendable {
        case aboveAccentDotlessBase
        case flattenedAboveAccentChosenMark
    }
    package static var logicalMapIdentity: RegistryIdentity {
        get throws { try OpenTypeW25Contract.logicalMapIdentity }
    }
    package static var resources: OpenTypeMathResourceIdentity {
        get throws { try .stixW26Accents() }
    }
    package static let logicalScalars = OpenTypeW25Contract.logicalScalars
    package static let delimiterIDs = OpenTypeW25Contract.delimiterIDs
}
