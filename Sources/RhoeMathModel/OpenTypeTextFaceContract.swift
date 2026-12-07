/// Exact candidate STIX Two Text static faces paired with the existing pinned
/// STIX Two Math release. A descriptor is not an observed font, a selected
/// combined closure, a shaping result, or native-output admission.
public enum OpenTypeTextFace: String, CaseIterable, Codable, Hashable, Sendable {
    case regular, bold, italic, boldItalic

    /// Maps only styles represented by the admitted four STIX text faces.
    package static func sharedFace(for style: TextStyleIntent) -> Self? {
        if let inherited = style.inheritedMathFont {
            switch inherited { case .roman: return .regular; case .bold: return .bold; case .textItalic: return .italic; default: return nil }
        }
        guard style.family == nil || style.family == .roman else { return nil }
        return style.weight == .bold ? (style.shape == .italic ? .boldItalic : .bold) : (style.shape == .italic ? .italic : .regular)
    }

    public var fileName: String {
        switch self {
        case .regular: "STIXTwoText-Regular.otf"
        case .bold: "STIXTwoText-Bold.otf"
        case .italic: "STIXTwoText-Italic.otf"
        case .boldItalic: "STIXTwoText-BoldItalic.otf"
        }
    }

    public var upstreamGitBlob: String {
        switch self {
        case .regular: "630bf714c11899702dae297fb320b1c97484f3c3"
        case .bold: "e617a64192ad144f772abe64028526044c21ec67"
        case .italic: "19599296e920420d942ba5327d704c17119a1f14"
        case .boldItalic: "a64f1a9057a4a61acd1412f43cfb181ad71ddca1"
        }
    }

    public func resource() throws -> FontResource {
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
        }
        return try FontResource(id: FontID(rawValue: "stix-two-text/2.13b171/" + rawValue),
                                binarySHA256: SHA256Digest(sha), faceIndex: 0,
                                postScriptName: name, glyphCount: count, unitsPerEm: 1000)
    }
}

public enum OpenTypeTextFaceContract {
    public static let revision = "E26.STIXTwoText.candidate.v1"
    public static let upstreamCommit = "744a22a4dd626cd14d75728aef34fc8ad7c85db0"
    public static let oflGitBlob = "11b7b8e8892a6ec8fbe709cc10fa7a12d53a4501"
}
