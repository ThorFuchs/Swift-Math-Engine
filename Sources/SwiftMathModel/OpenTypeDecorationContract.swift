/// Separate finite decoration role declaration; no native admission or atom-map expansion.
package enum OpenTypeDecorationContract {
    package static let decorationRolesRevision = "E26.STIXTwoMath.decoration-roles.v1"
    package static let decorationRolesSHA256 = "dca1ab5bff0fbc407926540107d37e7d18761e4957c2530e0cd4117c86150a10"
    package static let decorationPhysicalGlyphCount = 61
    package static let logicalScalars = OpenTypeStructuralContract.logicalScalars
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
