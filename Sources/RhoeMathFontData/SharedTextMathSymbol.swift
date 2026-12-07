import RhoeMathModel

/// Exact STIX Math glyphs for pinned text symbols absent from STIX Two Text.
package enum SharedTextMathSymbol {
    package static func prepare(_ node: NotationNode, metrics: PreparedOpenTypeMetrics,
                                size: DrawingPoints) throws -> PreparedOpenTypeMixedText.Run {
        let scalar: UInt32
        let spans: [SourceSpan]
        if let accent = node.textIntent?.groupedAccent, accent.command == .circled {
            scalar = 0x25ef; spans = accent.contributors
        } else {
            guard let content = node.textIntent?.leafContent,
                  content.logicalText.unicodeScalars.count == 1,
                  let value = content.logicalText.unicodeScalars.first?.value,
                  SharedTextUnicodeV15.openTypeMathSymbols.contains(value) else {
                throw ContractError.invalid("Unselected mathematical text symbol")
            }
            scalar = value; spans = content.spans
        }
        let glyph = try metrics.glyph(for: scalar)
        func points(_ value: FontDesignUnits) throws -> Double { try metrics.data.points(value, at: size).value }
        let observed = PreparedOpenTypeStyledText.Glyph(glyph: glyph.glyph, x: 0, y: 0,
            inkX: try points(glyph.inkX), inkY: try points(glyph.inkY), inkWidth: try points(glyph.inkWidth),
            inkHeight: try points(glyph.inkHeight), nodes: [node.id], spans: spans)
        return .init(owner: node.id, covered: [node.id], face: metrics.identity.font.id,
                     glyphs: [observed], advance: try points(glyph.advance))
    }
}
