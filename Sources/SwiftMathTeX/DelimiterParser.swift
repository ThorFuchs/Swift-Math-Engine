// Pinned delimsizing.ts/Parser.ts source intent. Geometry belongs to Layout.
// MIT notice: TeXLexer.swift. No delimiter glyph or size is inferred from a font.
import SwiftMathModel

struct ParserFence { let id: NodeID; let limit: Int }

extension CompatibilityParser {
    func delimiterArgument(normalize: Bool, depth: Int) throws -> (DelimiterDefinition, Range<Int>) {
        try checkDepth(depth); skipSpaces()
        guard cursor < limit else { throw failure(.invalidSyntax, "Missing delimiter argument") }
        let start = currentRange.lowerBound
        let grouped = text(at: cursor) == "{"
        if grouped {
            guard normalize else { throw failure(.invalidSyntax, "Automatic delimiter requires a primitive token") }
            cursor += 1; skipSpaces()
            guard cursor < limit else { throw failure(.invalidSyntax, "Unterminated delimiter argument") }
        }
        guard let definition = registry.delimiterDefinition(for: text(at: cursor)) else {
            throw failure(.invalidSyntax, "Invalid delimiter token")
        }
        var end = tokens[cursor].range.upperBound
        cursor += 1
        if grouped {
            skipSpaces()
            guard cursor < limit, text(at: cursor) == "}" else {
                throw failure(.invalidSyntax, "Fixed delimiter argument must normalize to exactly one primitive")
            }
            end = tokens[cursor].range.upperBound; cursor += 1
        }
        return (definition, start..<end)
    }

    func delimiterAtom(_ definition: DelimiterDefinition, _ range: Range<Int>, side: DelimiterSide,
                       atomClass: AtomClass, size: DelimiterSizeIntent) throws -> NodeID {
        try builder.append(.atom(text: definition.logicalText.isEmpty ? "." : definition.logicalText,
            role: .symbol, atomClass: atomClass, variant: .normal),
            origin: .init(spans: [request.sources.primary.span(range)], recipeID: "delimiter:" + definition.id),
            delimiterIntent: .init(definitionID: definition.id, side: side, atomClass: atomClass, size: size))
    }

    /// The pinned HTML fence only resizes exposed markers, not markers inside
    /// authored ordinary groups/structures. Font/style fragments remain transparent.
    func exposeMiddles(_ body: NodeID, owner: NodeID) throws {
        var stack = [body]
        while let id = stack.popLast() {
            let node = builder.nodes[Int(id.rawValue)]
            if let intent = node.delimiterIntent, intent.side == .middle {
                try builder.replace(.init(id: id, kind: node.kind, origin: node.origin,
                    delimiterIntent: .init(definitionID: intent.definitionID, side: .middle, atomClass: intent.atomClass,
                        size: .automatic(fence: owner, participatesInSizing: true))))
            } else if node.fenceIntent == nil, node.operatorIntent == nil, node.atomClassOverride == nil {
                switch node.kind {
                case .row(let children): stack.append(contentsOf: children)
                case .group(let child) where node.fontScope != nil || node.mathStyle != nil: stack.append(child)
                default: break
                }
            }
        }
    }
}
