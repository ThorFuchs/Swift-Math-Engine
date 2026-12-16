/// Finite physical-role selection. This declaration is not a native card.
/// Global FontResource.features stays empty; C performs explicit authenticated
/// substitutions, retaining logical text and the original source/IR/Core.
package enum OpenTypeAccentContract {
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
    package static let logicalScalars = OpenTypeStructuralContract.logicalScalars
}
