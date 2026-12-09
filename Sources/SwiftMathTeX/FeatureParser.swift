// Finite schema8 source lowering. Pinned MIT attribution: TeXLexer.swift.
import SwiftMathModel
import SwiftMathCatalog

extension CompatibilityParser {
    func featureDebit(at range: Range<Int>) throws {
        guard expansionCount < request.budgets.expansionSteps else {
            throw TeXFailure(code: .resourceExhausted, message: "Feature built-in work budget exhausted", range: range)
        }
        expansionCount += 1
    }

    /// Top-level items of the actual normalized source ordgroup, not scalar,
    /// token, leaf or measured-glyph count. Do not unwrap font/style boundaries.
    func featureWideItems(_ root: NodeID) -> Int {
        let node = builder.nodes[Int(root.rawValue)]
        func plain(_ n: NotationNode) -> Bool {
            n.decorationIntent == nil && n.generalizedFractionIntent == nil && n.fontScope == nil
                && n.mathStyle == nil && n.atomClassOverride == nil && n.operatorIntent == nil
                && n.fenceIntent == nil && n.delimiterIntent == nil && n.operatorNameAtom == nil
                && n.glueIntent == nil && n.spaceIntent == nil
        }
        guard plain(node) else { return 1 }
        switch node.kind {
        case .row(let children): return children.count
        case .group(let body):
            let content = builder.nodes[Int(body.rawValue)]
            if plain(content), case .row(let children) = content.kind { return children.count }
            return 1
        default: return 1
        }
    }

    func featureBraceScripts(base: NodeID, kind: DecorationKind, lower: NodeID?, upper: NodeID?,
                             lowerInvocation: Range<Int>?, upperInvocation: Range<Int>?,
                             whole: Range<Int>) throws -> NodeID {
        let above = kind.placement == .above
        let label = above ? upper : lower
        let opposite = above ? lower : upper
        guard let label else {
            return try append(.scripts(base: base, lower: lower, upper: upper, placement: .side), whole, recipe: "scripts")
        }
        let invocation = above ? upperInvocation : lowerInvocation
        guard let invocation else { throw failure(.invalidSyntax, "Brace label lacks its original script invocation") }
        // Separate actual spans exclude an intervening opposite script from the
        // inner label's provenance. The outer wrapper owns the full expression.
        let spans = opposite == nil ? [try request.sources.primary.span(whole)]
            : builder.nodes[Int(base.rawValue)].origin.spans + [try request.sources.primary.span(invocation)]
        let labelled = try builder.append(.scripts(base: base, lower: above ? nil : label,
            upper: above ? label : nil, placement: .limits), origin: .init(spans: spans, recipeID: "scripts"))
        guard let opposite else { return labelled }
        return try append(.scripts(base: labelled, lower: above ? opposite : nil,
            upper: above ? nil : opposite, placement: .side), whole, recipe: "scripts")
    }
}
