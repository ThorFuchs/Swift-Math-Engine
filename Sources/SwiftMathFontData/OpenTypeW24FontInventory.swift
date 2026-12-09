import SwiftMathModel

/// A fresh byte-derived W24 record. The physical traversal is shared, while the
/// exact E-selected everyday scalar/map/source tuple stays separate from old1113.
public struct OpenTypeW24FontInventory: Encodable, Sendable {
    public static let revision = "W24.C.raw-logical-font-inventory.everyday.v1"
    public static let maximumPhysicalGlyphs = OpenTypeW23FontInventory.maximumPhysicalGlyphs
    public let stage = "byteDerivedOnlyNotNativePreparation"
    public typealias Scalar = OpenTypeW23FontInventory.Scalar
    public let logicalMap, sourceRegistry: RegistryIdentity
    public let font: FontResource
    public let mathSHA256: SHA256Digest
    public let decoderRevision, devicePolicy: String
    public let scalars: [Scalar]
    public let missingScalars: [UInt32]
    public let verticalConstructions: [OpenTypeGlyphConstruction]
    public let inheritedAutomaticDelimiters: OpenTypeConstructionInventory
    public let physicalGlyphs: [GlyphID]
    public let workEntries: Int

    public init(data: OpenTypeFontData) throws {
        let raw = try OpenTypeW23FontInventory(data:data,profile:.openTypeW24)
        logicalMap = raw.logicalMap; sourceRegistry = raw.sourceRegistry
        font = raw.font; mathSHA256 = raw.mathSHA256
        decoderRevision = raw.decoderRevision; devicePolicy = raw.devicePolicy
        scalars = raw.scalars; missingScalars = raw.missingScalars
        verticalConstructions = raw.verticalConstructions
        inheritedAutomaticDelimiters = raw.inheritedAutomaticDelimiters
        physicalGlyphs = raw.physicalGlyphs; workEntries = raw.workEntries
    }
}
