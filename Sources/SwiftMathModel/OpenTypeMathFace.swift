/// The OpenType MATH font a profile draws with. Each face has its own pinned
/// font, MATH table, one resource manifest and two role inventories, derived
/// by Tools/OpenTypeRoles; both faces share one logical map.
package enum OpenTypeMathFace: String, Codable, Hashable, Sendable, CaseIterable {
    case stixTwo, ibmPlex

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

    /// Prefix of this face's packaged manifest and role files.
    package var resourcePrefix: String {
        switch self {
        case .stixTwo: ""
        case .ibmPlex: "IBMPLEXMATH-"
        }
    }

    package static func of(_ font: FontResource) -> OpenTypeMathFace? {
        allCases.first { (try? $0.font()) == font }
    }

    /// The revision of the face's one resource manifest.
    package var resourceRevision: String {
        switch self {
        case .stixTwo: "STIXTwoMath.resources.v1"
        case .ibmPlex: "IBMPlexMath.resources.v1"
        }
    }

    /// SHA-256 of the face's one resource manifest (`<prefix>LAYOUT-MANIFEST.json`).
    package var manifestSHA256: String {
        switch self {
        case .stixTwo: "24d705fb31240f82f1dc738798bdce21c4175f63ab29d5a2d1038643a30583cb"
        case .ibmPlex: "9e86135bbbddd3d81d0b0f5f06388fb324a35901ca96c06f086b9cbecba9d6de"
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

    /// The one resource identity of a face's packaged math font.
    package static func packaged(_ face: OpenTypeMathFace) throws -> Self {
        try Self(revision: face.resourceRevision, font: face.font(), mathSHA256: SHA256Digest(face.mathSHA256),
                 manifestSHA256: SHA256Digest(face.manifestSHA256),
                 decoderRevision: OpenTypeMathContract.decoderRevision, devicePolicy: OpenTypeMathContract.devicePolicy,
                 semanticMap: OpenTypeW26DotlessContract.logicalMapIdentity)
    }

    /// The one resource identity a layout profile is prepared with, for a face.
    package static func selected(for profile: LayoutProfile, face: OpenTypeMathFace) throws -> Self {
        switch profile {
        case .openTypeSharedText: return try packaged(face)
        default: throw ContractError.invalid("Unadmitted OpenType resource profile")
        }
    }
}
