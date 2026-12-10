/// Exact static text faces paired with the pinned STIX Two Math release:
/// STIX Two Text for the roman family, IBM Plex Sans for \textsf and IBM
/// Plex Mono for \texttt. A descriptor is not an observed font, a selected
/// combined closure, a shaping result, or native-output admission.
package enum OpenTypeTextFace: String, CaseIterable, Codable, Hashable, Sendable {
    case regular, bold, italic, boldItalic
    case sansRegular, sansBold, sansItalic, sansBoldItalic
    case monoRegular, monoBold, monoItalic, monoBoldItalic
    /// IBM Plex Serif: the roman family of the IBM Plex Math profile.
    case serifRegular, serifBold, serifItalic, serifBoldItalic

    package var family: TextStyleIntent.Family {
        switch self {
        case .regular, .bold, .italic, .boldItalic, .serifRegular, .serifBold, .serifItalic, .serifBoldItalic: .roman
        case .sansRegular, .sansBold, .sansItalic, .sansBoldItalic: .sans
        case .monoRegular, .monoBold, .monoItalic, .monoBoldItalic: .monospace
        }
    }

    private var isBold: Bool { [.bold, .boldItalic, .sansBold, .sansBoldItalic, .monoBold, .monoBoldItalic, .serifBold, .serifBoldItalic].contains(self) }
    private var isItalic: Bool { [.italic, .boldItalic, .sansItalic, .sansBoldItalic, .monoItalic, .monoBoldItalic, .serifItalic, .serifBoldItalic].contains(self) }
    private var isPlexSerif: Bool { [.serifRegular, .serifBold, .serifItalic, .serifBoldItalic].contains(self) }

    /// Whether this is a roman face of the math face's profile: STIX Two Text
    /// next to STIX Two Math, IBM Plex Serif next to IBM Plex Math.
    package func isRoman(for math: OpenTypeMathFace) -> Bool {
        family == .roman && isPlexSerif == (math == .ibmPlex)
    }

    /// The one face for a text style: family nil or roman is the math face's
    /// roman family. An inherited math alphabet is never a text face.
    package static func selecting(_ style: TextStyleIntent, math: OpenTypeMathFace = .stixTwo) throws -> OpenTypeTextFace {
        guard style.inheritedMathFont == nil else { throw ContractError.invalid("Unselected text family") }
        let family = style.family ?? .roman
        let bold = style.weight == .bold, italic = style.shape == .italic
        guard let face = math.textFaces.first(where: { $0.family == family && $0.isBold == bold && $0.isItalic == italic }) else {
            throw ContractError.invalid("Unselected text family")
        }
        return face
    }

    private var styleName: String {
        isBold ? (isItalic ? "BoldItalic" : "Bold") : (isItalic ? "Italic" : "Regular")
    }

    package var fileName: String {
        if isPlexSerif { return "IBMPlexSerif-\(styleName).otf" }
        return switch family {
        case .roman: "STIXTwoText-\(styleName).otf"
        case .sans: "IBMPlexSans-\(styleName).otf"
        case .monospace: "IBMPlexMono-\(styleName).otf"
        }
    }

    /// STIX faces only; the Plex faces are pinned by `plexCommit`.
    package var upstreamGitBlob: String? {
        switch self {
        case .regular: "630bf714c11899702dae297fb320b1c97484f3c3"
        case .bold: "e617a64192ad144f772abe64028526044c21ec67"
        case .italic: "19599296e920420d942ba5327d704c17119a1f14"
        case .boldItalic: "a64f1a9057a4a61acd1412f43cfb181ad71ddca1"
        default: nil
        }
    }

    package func resource() throws -> FontResource {
        let sha: String, name: String, count: UInt32
        switch self {
        case .regular:
            sha = "c4864ca6ec071c2d31d0d8309001faa1ee3517fffb53a31a405a697b71f52ca1"
            name = "STIXTwoText-Regular"; count = 2221
        case .bold:
            sha = "7ef76c666a6704f76ed3fa27bcdda55b36e558b5c2c93b49b03d854db96bdeb5"
            name = "STIXTwoText-Bold"; count = 2221
        case .italic:
            sha = "cd64481fd10b69469074a3a8172fb5a22cb4116941d8aceafb8c77756b563df8"
            name = "STIXTwoText-Italic"; count = 2238
        case .boldItalic:
            sha = "90e88f2ac79d6c00a5ce2d8446bfdf9457aed6afc1159cde33262979d82c8586"
            name = "STIXTwoText-BoldItalic"; count = 2238
        case .sansRegular:
            sha = "ddbbb4cf24c2d4297cb9ba36dd00c27cea3e9065bfb1777809c49ae18809da93"
            name = "IBMPlexSans"; count = 1074
        case .sansBold:
            sha = "ccc611754dfd57859d66e75cd530e3d23aa94bba1a6ce34913ee6d98818b4899"
            name = "IBMPlexSans-Bold"; count = 1074
        case .sansItalic:
            sha = "d53c7dd829098aba22956eb51d502d5df459b3b241827fc6c05ecfa3c4578f35"
            name = "IBMPlexSans-Italic"; count = 1066
        case .sansBoldItalic:
            sha = "ca79a477072cd68cfd97977929a12b469b4db01f523a479da80202e3a80df2eb"
            name = "IBMPlexSans-BoldItalic"; count = 1066
        case .monoRegular:
            sha = "372fe8f8a459baef84ee346b0a478084e80c46bd299a0c27bcb0f3412f5a9d28"
            name = "IBMPlexMono"; count = 1205
        case .monoBold:
            sha = "27a69e26eb871f52431f45fef5e938acd45e752d9132faaf38aa4a045168b3b6"
            name = "IBMPlexMono-Bold"; count = 1205
        case .monoItalic:
            sha = "71a52792168111d6ed4263151fee8a2de652bd3623846ac14ad9d4234294d119"
            name = "IBMPlexMono-Italic"; count = 1185
        case .monoBoldItalic:
            sha = "f94a7d994e5aed3364744a9f9b047f1151a5bf69e380d2ff9abd4da51412f726"
            name = "IBMPlexMono-BoldItalic"; count = 1185
        case .serifRegular:
            sha = "7c4b1adfb874ac4190cc8cb68c2dd282e7a73f8ac6c7822d98bd89b9a534633e"
            name = "IBMPlexSerif-Regular"; count = 1052
        case .serifBold:
            sha = "d1f84bef08b08400c45db0bd937e6014953f2561e8f140ec7a747484d8b1e56c"
            name = "IBMPlexSerif-Bold"; count = 1052
        case .serifItalic:
            sha = "cf47ee3d19497d67f73a20578a8ab915cbfc107b68c07197b8bf4e1f0af47df0"
            name = "IBMPlexSerif-Italic"; count = 1039
        case .serifBoldItalic:
            sha = "977d902a36ad0ddd0e363241115a5da0ce807177b2a40d3430b870592583b7ca"
            name = "IBMPlexSerif-BoldItalic"; count = 1039
        }
        let prefix: String = switch family {
        case .roman: isPlexSerif ? "ibm-plex-serif/3.006/" + styleName.lowercased()
            : "stix-two-text/2.13b171/" + rawValue
        case .sans: "ibm-plex-sans/3.006/" + styleName.lowercased()
        case .monospace: "ibm-plex-mono/2.005/" + styleName.lowercased()
        }
        return try FontResource(id: FontID(rawValue: prefix),
                                binarySHA256: SHA256Digest(sha), faceIndex: 0,
                                postScriptName: name, glyphCount: count, unitsPerEm: 1000)
    }
}

package enum OpenTypeTextFaceContract {
    package static let revision = "E26.STIXTwoText.candidate.v1"
    package static let upstreamCommit = "744a22a4dd626cd14d75728aef34fc8ad7c85db0"
    package static let oflGitBlob = "11b7b8e8892a6ec8fbe709cc10fa7a12d53a4501"
    /// IBM Plex Sans 3.006 and IBM Plex Mono 2.005 OTFs, unmodified, from
    /// github.com/IBM/plex packages/plex-{sans,mono}/fonts/complete/otf.
    package static let plexCommit = "ba3013d72a8419a22c758cc51c44e04ac7ea565b"
}
