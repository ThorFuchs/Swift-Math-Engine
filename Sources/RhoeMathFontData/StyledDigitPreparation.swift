import RhoeMathModel

/// Bind one authenticated styled-digit recipe to its verified KaTeX glyph.
package enum StyledDigitPreparation {
    package static func prepare(node: NotationNode, recipe: FontAtomRecipe,
                                metrics: PreparedKaTeXMetrics, size: DrawingPoints) throws -> PreparedOpenTypeMixedText.Run {
        guard StyledDigitContract.admits(recipe), node.fontRecipe == recipe, !node.origin.spans.isEmpty else {
            throw ContractError.invalid("Invalid styled-digit recipe or source")
        }
        let face = KaTeXFace(fontFace: recipe.physicalFace)
        guard let glyph = metrics.glyph(recipe.physicalScalar, face: face) else {
            throw SharedTextShapingFailure("Selected styled-digit face has no verified glyph")
        }
        let m = try KaTeXMetrics.fontStyleCharacter(recipe)
        let em = size.value
        let prepared = PreparedOpenTypeStyledText.Glyph(glyph: glyph.glyph, x: 0, y: 0,
            inkX: glyph.inkX * em, inkY: glyph.inkY * em, inkWidth: glyph.inkWidth * em,
            inkHeight: glyph.inkHeight * em, nodes: [node.id], spans: node.origin.spans)
        return .init(owner: node.id, covered: [node.id], face: face.fontID, glyphs: [prepared],
                     advance: (m.advance + m.italic) * em)
    }
}
