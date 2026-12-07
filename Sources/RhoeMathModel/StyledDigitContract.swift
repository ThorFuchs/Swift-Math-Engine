/// The exact KaTeX 0.19.1 font recipes whose mathematical digits have no
/// single-STIX styled scalar. This selection does not authorize other fallback.
package enum StyledDigitContract {
    package static func admits(_ recipe: FontAtomRecipe) -> Bool {
        guard W24Contract.admitsSelectedFontRecipe(recipe), recipe.nativeGap == nil,
              recipe.source.role == .number, recipe.source.variant == .normal,
              recipe.source.text.unicodeScalars.count == 1,
              let scalar = recipe.source.text.unicodeScalars.first?.value, (48...57).contains(scalar),
              recipe.logicalText == recipe.source.text, recipe.physicalScalar == scalar,
              recipe.metricScalar == scalar, recipe.physicalFace == recipe.metricFace else { return false }
        switch (recipe.requestedAlphabet, recipe.physicalFace) {
        case (.textItalic, .mainItalic), (.sansItalic, .sansItalic), (.fraktur, .frakturRegular): return true
        default: return false
        }
    }
    package static func resources() throws -> [FontResource] {
        try [
            resource("Main-Italic", "0d85ae7cc30f23790a7f1a58c4a112fdca8aae769b6ba11429af1d98b1b6cb3a", 131),
            resource("SansSerif-Italic", "3931dd81faed86ba021bb2bbdc36f5bed9a38d6b4f4077aca59b265aa1b02083", 124),
            resource("Fraktur-Regular", "1e6f9579e90e2cac37f8f60a597c436e075c114385652b7cbeb0dec0421291b3", 96)
        ]
    }
    private static func resource(_ face: String, _ sha: String, _ count: UInt32) throws -> FontResource {
        try FontResource(id: .init(rawValue: "katex-0.19.0/" + face), binarySHA256: SHA256Digest(sha), faceIndex: 0,
                         postScriptName: "KaTeX_" + face, glyphCount: count, unitsPerEm: 1000)
    }
}
