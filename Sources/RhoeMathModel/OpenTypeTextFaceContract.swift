/// Exact pinned STIX text and KaTeX sans/typewriter face identities. A descriptor
/// is not an observed font, a shaping result, or native-output admission.
public enum OpenTypeTextFace: String, CaseIterable, Codable, Hashable, Sendable {
    case regular, bold, italic, boldItalic
    case sansRegular, sansBold, sansItalic, monospaceRegular

    /// The original STIX-only contract remains available to historical consumers.
    public static let stixFaces: [Self] = [.regular, .bold, .italic, .boldItalic]
    package static let sharedFaces: [Self] = stixFaces + [.sansRegular, .sansBold, .sansItalic, .monospaceRegular]

    /// Maps only explicitly bundled faces; unavailable combinations are refused.
    package static func sharedFace(for style: TextStyleIntent) -> Self? {
        if let inherited = style.inheritedMathFont {
            switch inherited { case .roman: return .regular; case .bold: return .bold; case .textItalic: return .italic; case .sans: return .sansRegular; case .sansItalic: return .sansItalic; case .typewriter: return .monospaceRegular; default: return nil }
        }
        switch style.family {
        case .sans:
            if style.weight == .bold && style.shape == .italic { return nil }
            return style.weight == .bold ? .sansBold : style.shape == .italic ? .sansItalic : .sansRegular
        case .monospace:
            guard style.weight != .bold && style.shape != .italic else { return nil }
            return .monospaceRegular
        case .roman, nil: break
        }
        return style.weight == .bold ? (style.shape == .italic ? .boldItalic : .bold) : (style.shape == .italic ? .italic : .regular)
    }

    public var fileName: String {
        switch self {
        case .regular: "STIXTwoText-Regular.otf"
        case .bold: "STIXTwoText-Bold.otf"
        case .italic: "STIXTwoText-Italic.otf"
        case .boldItalic: "STIXTwoText-BoldItalic.otf"
        case .sansRegular: "KaTeX_SansSerif-Regular.ttf"
        case .sansBold: "KaTeX_SansSerif-Bold.ttf"
        case .sansItalic: "KaTeX_SansSerif-Italic.ttf"
        case .monospaceRegular: "KaTeX_Typewriter-Regular.ttf"
        }
    }

    public var upstreamGitBlob: String {
        switch self {
        case .regular: "630bf714c11899702dae297fb320b1c97484f3c3"
        case .bold: "e617a64192ad144f772abe64028526044c21ec67"
        case .italic: "19599296e920420d942ba5327d704c17119a1f14"
        case .boldItalic: "a64f1a9057a4a61acd1412f43cfb181ad71ddca1"
        case .sansRegular: "537279f6bd2184ed32f1a5168850609147d58ee6"
        case .sansBold: "2f65a8a3a6d3628d11ea9c26c9077cef672fe427"
        case .sansItalic: "d5850df98ec19de2eee9ff922ef59586efe471d0"
        case .monospaceRegular: "c83252c5714c71a3e0ec62195884167339a0129b"
        }
    }

    public func resource() throws -> FontResource {
        let sha: String, name: String, count: UInt32
        let id: String
        switch self {
        case .regular:
            id = "stix-two-text/2.13b171/" + rawValue
            sha = "c4864ca6ec071c2d31d0d8309001faa1ee3517fffb53a31a405a697b71f52ca1"
            name = "STIXTwoText-Regular"; count = 2221
        case .bold:
            id = "stix-two-text/2.13b171/" + rawValue
            sha = "7ef76c666a6704f76ed3fa27bcdda55b36e558b5c2c93b49b03d854db96bdeb5"
            name = "STIXTwoText-Bold"; count = 2221
        case .italic:
            id = "stix-two-text/2.13b171/" + rawValue
            sha = "cd64481fd10b69469074a3a8172fb5a22cb4116941d8aceafb8c77756b563df8"
            name = "STIXTwoText-Italic"; count = 2238
        case .boldItalic:
            id = "stix-two-text/2.13b171/" + rawValue
            sha = "90e88f2ac79d6c00a5ce2d8446bfdf9457aed6afc1159cde33262979d82c8586"
            name = "STIXTwoText-BoldItalic"; count = 2238
        case .sansRegular:
            id = "katex-0.19.0/SansSerif-Regular"; sha = "f36ea897e19f4a2e571d1e900e4e3710e438deb05a842486045ba0a3e616a4ad"; name = "KaTeX_SansSerif-Regular"; count = 124
        case .sansBold:
            id = "katex-0.19.0/SansSerif-Bold"; sha = "1ece03f79f95277d57dc7f6b435a74e1379b0d46104a8530286b60ff49369ea0"; name = "KaTeX_SansSerif-Bold"; count = 123
        case .sansItalic:
            id = "katex-0.19.0/SansSerif-Italic"; sha = "3931dd81faed86ba021bb2bbdc36f5bed9a38d6b4f4077aca59b265aa1b02083"; name = "KaTeX_SansSerif-Italic"; count = 124
        case .monospaceRegular:
            id = "katex-0.19.0/Typewriter-Regular"; sha = "f01f3e87d9c6a61c0c081ceb577abd864eb00a612f7ac1620dd6915fad2ef5aa"; name = "KaTeX_Typewriter-Regular"; count = 130
        }
        return try FontResource(id: FontID(rawValue: id),
                                binarySHA256: SHA256Digest(sha), faceIndex: 0,
                                postScriptName: name, glyphCount: count, unitsPerEm: 1000)
    }
}

public enum OpenTypeTextFaceContract {
    public static let revision = "E26.STIXTwoText.candidate.v1"
    public static let upstreamCommit = "744a22a4dd626cd14d75728aef34fc8ad7c85db0"
    public static let oflGitBlob = "11b7b8e8892a6ec8fbe709cc10fa7a12d53a4501"
}
