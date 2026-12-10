/// The OpenType MATH font a profile draws with. STIX Two Math keeps every
/// historical selection; IBM Plex Math is admitted for the W24-W26 selections
/// the `latest` route uses. Each face has its own pinned font, MATH table,
/// manifests and role inventories, derived by Tools/OpenTypeRoles.
package enum OpenTypeMathFace: String, Codable, Hashable, Sendable, CaseIterable {
    case stixTwo, ibmPlex

    /// The finite resource selections a face can be prepared for.
    package enum Selection: CaseIterable, Sendable { case w24, w25, accents, decorations, dotless }

    package func font() throws -> FontResource {
        switch self {
        case .stixTwo: try OpenTypeMathContract.stixFont()
        case .ibmPlex:
            try FontResource(id: FontID(rawValue: "ibm-plex-math/1.000/regular"),
                binarySHA256: SHA256Digest("55b36d7d83fe8d319c02bb0dc63749e12a96c910c3aab4e7aaa18b7c176e4d2a"),
                faceIndex: 0, postScriptName: "IBMPlexMath-Regular", glyphCount: 7092, unitsPerEm: 1000)
        }
    }

    package var mathSHA256: String {
        switch self {
        case .stixTwo: OpenTypeMathContract.mathSHA256
        case .ibmPlex: "0222fd7d9f4ebe6494c8d04229cc1a273d26bb7b525414f201ddca727f587733"
        }
    }

    /// The packaged font file's base name.
    package var fontResourceName: String {
        switch self {
        case .stixTwo: "STIXTwoMath-Regular"
        case .ibmPlex: "IBMPlexMath-Regular"
        }
    }

    /// Prefix of this face's packaged manifests and role files.
    package var resourcePrefix: String {
        switch self {
        case .stixTwo: ""
        case .ibmPlex: "IBMPLEXMATH-"
        }
    }

    package static func of(_ font: FontResource) -> OpenTypeMathFace? {
        allCases.first { (try? $0.font()) == font }
    }

    package func revision(_ selection: Selection) -> String {
        switch (self, selection) {
        case (.stixTwo, .w24): OpenTypeW24Contract.resourceRevision
        case (.stixTwo, .w25): OpenTypeW25Contract.resourceRevision
        case (.stixTwo, .accents): OpenTypeW26AccentContract.resourceRevision
        case (.stixTwo, .decorations): OpenTypeW26DecorationContract.resourceRevision
        case (.stixTwo, .dotless): OpenTypeW26DotlessContract.resourceRevision
        case (.ibmPlex, .w24): "E24.IBMPlexMath.everyday.v2"
        case (.ibmPlex, .w25): "E25.IBMPlexMath.structural.v1"
        case (.ibmPlex, .accents): "E26.IBMPlexMath.accents.v1"
        case (.ibmPlex, .decorations): "E26.IBMPlexMath.decorations.v1"
        case (.ibmPlex, .dotless): "E26.IBMPlexMath.dotless.v1"
        }
    }

    package func manifestSHA256(_ selection: Selection) -> String {
        switch (self, selection) {
        case (.stixTwo, .w24): OpenTypeW24Contract.manifestSHA256
        case (.stixTwo, .w25): OpenTypeW25Contract.manifestSHA256
        case (.stixTwo, .accents): OpenTypeW26AccentContract.manifestSHA256
        case (.stixTwo, .decorations): OpenTypeW26DecorationContract.manifestSHA256
        case (.stixTwo, .dotless): OpenTypeW26DotlessContract.manifestSHA256
        case (.ibmPlex, .w24): "dff97b530c7e23c70c5eba92f30009d6072e542fa50de57ea57a2159f64d9b0b"
        case (.ibmPlex, .w25): "f7c4f5ec30e29f95e891ea6d961dfead0ea2d42770ad1fd7a28713ba17eb28f6"
        case (.ibmPlex, .accents): "38c7167c3787e7439bfb38020e6ce4781f7fb99041ec56f32e08be685f20a798"
        case (.ibmPlex, .decorations): "f490eda07de900edf87ccd11647bee0e6f694eebcece718c15557467badb211e"
        case (.ibmPlex, .dotless): "a5386f5ade3a331d8564557d3614b8c9c00147144757fc381dda39e8e8e7d8c2"
        }
    }

    package static func logicalMap(_ selection: Selection) throws -> RegistryIdentity {
        switch selection {
        case .w24: try OpenTypeW24Contract.logicalMapIdentity
        case .w25, .accents, .decorations: try OpenTypeW25Contract.logicalMapIdentity
        case .dotless: try OpenTypeW26DotlessContract.logicalMapIdentity
        }
    }

    /// The accent role inventory (GSUB dtls/flac) of this face.
    package struct AccentRoles: Sendable {
        package let revision, sha256, gsubSHA256: String
        package let physicalClosureCount: Int
        package let flattenedAccentBaseHeight: Double
        /// GSUB features the face provides; Plex Math has no flac.
        package let features: Set<String>
    }

    package var accentRoles: AccentRoles {
        switch self {
        case .stixTwo:
            .init(revision: OpenTypeW26AccentContract.physicalRolesRevision,
                  sha256: OpenTypeW26AccentContract.physicalRolesSHA256, gsubSHA256: OpenTypeW26AccentContract.gsubSHA256,
                  physicalClosureCount: OpenTypeW26AccentContract.physicalClosureCount,
                  flattenedAccentBaseHeight: OpenTypeW26AccentContract.flattenedAccentBaseHeight, features: ["dtls", "flac"])
        case .ibmPlex:
            .init(revision: "E26.IBMPlexMath.accent-roles.v1",
                  sha256: "5f6f79bc0887ed09c5de01cc3b9ccd762774f691e5b841574bcf7c623c6b2b7f",
                  gsubSHA256: "e4787fa7d4a196da586cb5f91482f50aedeaeabfc62a4e26da30624c16660901",
                  physicalClosureCount: 60, flattenedAccentBaseHeight: 698, features: ["dtls"])
        }
    }

    /// The decoration role inventory (horizontal constructions) of this face.
    package struct DecorationRoles: Sendable {
        package let revision, sha256: String
        package let physicalGlyphCount: Int
    }

    package var decorationRoles: DecorationRoles {
        switch self {
        case .stixTwo:
            .init(revision: OpenTypeW26DecorationContract.decorationRolesRevision,
                  sha256: OpenTypeW26DecorationContract.decorationRolesSHA256,
                  physicalGlyphCount: OpenTypeW26DecorationContract.decorationPhysicalGlyphCount)
        case .ibmPlex:
            .init(revision: "E26.IBMPlexMath.decoration-roles.v1",
                  sha256: "2a41e48e9d11f0ca4dd3d20be92f3eacdcf085375c9fff0b58af35ca49f04719",
                  physicalGlyphCount: 117)
        }
    }

    /// The face's twelve text faces: its roman family, IBM Plex Sans and IBM Plex Mono.
    package var textFaces: [OpenTypeTextFace] {
        OpenTypeTextFace.allCases.filter { $0.family != .roman || $0.isRoman(for: self) }
    }
}

extension OpenTypeMathResourceIdentity {
    /// The face whose pinned font this identity selects. The initializer has
    /// already rejected any other font.
    package var face: OpenTypeMathFace { OpenTypeMathFace.of(font) ?? .stixTwo }

    package static func selection(_ selection: OpenTypeMathFace.Selection, face: OpenTypeMathFace) throws -> Self {
        try Self(revision: face.revision(selection), font: face.font(), mathSHA256: SHA256Digest(face.mathSHA256),
                 manifestSHA256: SHA256Digest(face.manifestSHA256(selection)),
                 decoderRevision: OpenTypeMathContract.decoderRevision, devicePolicy: OpenTypeMathContract.devicePolicy,
                 semanticMap: OpenTypeMathFace.logicalMap(selection))
    }

    package static func w24(_ face: OpenTypeMathFace) throws -> Self { try selection(.w24, face: face) }
    package static func w25(_ face: OpenTypeMathFace) throws -> Self { try selection(.w25, face: face) }
    package static func w26Accents(_ face: OpenTypeMathFace) throws -> Self { try selection(.accents, face: face) }
    package static func w26Decorations(_ face: OpenTypeMathFace) throws -> Self { try selection(.decorations, face: face) }
    package static func w26Dotless(_ face: OpenTypeMathFace) throws -> Self { try selection(.dotless, face: face) }

    /// The one resource identity a layout profile is prepared with, for a face.
    /// The O1/O3/W23 selections exist only for STIX Two Math.
    package static func selected(for profile: LayoutProfile, face: OpenTypeMathFace) throws -> Self {
        switch profile {
        case .openTypeW25V5, .openTypeRC1BraceLabelsV1, .openTypeMacroSharedV1, .openTypeMacroSharedV2,
             .openTypeMacroSharedV3, .openTypeMacroSharedV4, .openTypeMacroSharedV5, .openTypeMacroSharedV6,
             .openTypeMacroSharedV7, .openTypeMacroSharedV8, .openTypeMacroSharedV9, .openTypeMacroSharedV10,
             .openTypeMacroSharedV11, .openTypeMacroSharedV12, .openTypeMacroSharedV13, .openTypeMacroSharedV14,
             .openTypeMacroSharedV15:
            return try w26Dotless(face)
        case .openTypeW25V4: return try w26Decorations(face)
        case .openTypeW25V3: return try w26Accents(face)
        case .openTypeW25V2, .openTypeW25: return try w25(face)
        case .openTypeW24, .openTypeMacroSymbolsV1, .openTypeMacroScriptsV1, .openTypeMacroStructuresV1,
             .openTypeMacroStructuresV2, .openTypeMacroDefinitionsV1, .openTypeMacroDefinitionsV2, .openTypeMacroBuiltinsV1:
            return try w24(face)
        default:
            guard face == .stixTwo else { throw ContractError.invalid("Profile is selected only for STIX Two Math") }
            if profile == .openTypeW23 { return try .stixW23() }
            return try profile == .openTypeO3 ? .stixO3() : .stixO1()
        }
    }
}
