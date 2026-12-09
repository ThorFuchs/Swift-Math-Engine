import SwiftMathModel

/// A fresh byte-derived W24 record. The physical traversal is shared, while the
/// exact E-selected everyday scalar/map/source tuple stays separate from old1113.
package struct OpenTypeW24FontInventory: Encodable, Sendable {
    package static let revision = "W24.C.raw-logical-font-inventory.everyday.v1"
    package static let maximumPhysicalGlyphs = OpenTypeW23FontInventory.maximumPhysicalGlyphs
    package let stage: String
    package typealias Scalar = OpenTypeW23FontInventory.Scalar
    package let logicalMap, sourceRegistry: RegistryIdentity
    package let font: FontResource
    package let mathSHA256: SHA256Digest
    package let decoderRevision, devicePolicy: String
    package let scalars: [Scalar]
    package let missingScalars: [UInt32]
    package let verticalConstructions: [OpenTypeGlyphConstruction]
    package let inheritedAutomaticDelimiters: OpenTypeConstructionInventory
    package let physicalGlyphs: [GlyphID]
    package let workEntries: Int

    package init(data: OpenTypeFontData) throws {
        self = try FontDerivedCache.shared.value(FontDerivedKey("w24-inventory", data)) { try Self(uncached: data) }
    }

    private init(uncached data: OpenTypeFontData) throws {
        stage = "byteDerivedOnlyNotNativePreparation"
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
