// Flat original-body continuation for E23's literal htmlData-only selection.
// Derived from pinned0.19.1 html.ts and Parser.ts; MIT notice: TeXLexer.swift.
import SwiftMathModel
import SwiftMathCatalog

final class TeXRawDataFrame: TeXParseFrame {
    let depth: Int
    let primitive: Bool
    private var invocation: Range<Int>?
    private var rawRange: Range<Int>?
    private var rawContents: Range<Int>?
    private var value: String?

    init(depth: Int, primitive: Bool) { self.depth = depth; self.primitive = primitive }

    func step(_ machine: TeXParseMachine) throws {
        let p = machine.parser
        if invocation == nil {
            guard p.rawDataContext, p.registry.manifest.rawDataPilot == RawDataContract.declaration else {
                throw p.failure(.resourceMismatch, "Raw continuation requires the exact literal source declaration")
            }
            guard !primitive else {
                throw p.failure(.invalidSyntax, "Function htmlData requires braces as a primitive/script argument")
            }
            let command = p.tokens[p.cursor]
            invocation = command.spellingRange
            p.cursor += 1
            guard p.cursor < p.limit else { throw p.failure(.invalidSyntax, "Missing raw data argument") }
            let marker = p.tokens[p.cursor]
            // The lexer charged the complete raw token work. Re-derive the
            // original window once at its real semantic depth, with the same
            // immutable source and finite token cap, never a rewritten string.
            let raw = try RawArgumentSyntax.scan(p.lexer, at: marker.range.lowerBound,
                maximumDepth: max(0, min(p.request.budgets.depth, 128) - depth))
            guard raw.range == marker.range, raw.next == marker.range.upperBound else {
                throw p.failure(.invalidNotation, "Raw lexical window differs from its original source")
            }
            rawRange = raw.range; rawContents = raw.contents; value = raw.text
            try p.chargeOperatorWork(steps: 1, definition: nil)
            p.cursor += 1
            // Original argument consumes its outer braces; internal groups and
            // the real body's scoped math intent remain. No .group barrier.
            try machine.descend(self, TeXScannedBodyFrame(optional: false, depth: depth + 1))
            return
        }
        let body = try machine.takeBody()
        guard let invocation, let rawRange, let rawContents, let value else {
            throw ContractError.invalid("Missing original raw continuation metadata")
        }
        // Upstream interprets pairs only after the original math argument has
        // parsed. Preserve that error order; names are the pilot's explicit
        // additional DOM-name boundary, not an invalidNotation side effect.
        let pairs = try RawArgumentSyntax.htmlData(value, range: rawRange)
        var attributes: [RawDataAttribute] = []
        for pair in pairs {
            guard RawDataContract.admitsAttributeName(pair.key) else {
                throw TeXFailure(code: .unsupportedFeature, message: "Raw data name is outside the literal DOM-name surface", range: rawRange)
            }
            attributes.append(try .init(name: pair.key, value: pair.value))
        }
        try p.chargeRawMetadata(value: value, attributes: attributes, range: rawRange)
        let source = p.request.sources.primary
        let annotation = try RawDataAnnotation(invocation: source.span(invocation), rawArgument: source.span(rawRange),
            rawContent: source.span(rawContents), value: value, attributes: attributes)
        let id = try p.builder.append(.row([body.body]),
            origin: .init(spans: [source.span(invocation.lowerBound..<body.range.upperBound)], recipeID: RawDataContract.wrapperRecipeID),
            rawDataAnnotation: annotation)
        machine.finishNode(id)
    }
}

extension CompatibilityParser {
    /// Same three aggregate metadata accounts enforced again by E's Model.
    /// These counters are request-owned and cannot alter historical selectors.
    func chargeRawMetadata(value: String, attributes: [RawDataAttribute], range: Range<Int>) throws {
        guard 3 <= request.budgets.tokens - rawMetadataSpansAndPairs else {
            throw TeXFailure(code: .resourceExhausted, message: "Raw metadata span budget exhausted", range: range)
        }
        rawMetadataSpansAndPairs += 3
        guard attributes.count <= request.budgets.tokens - rawMetadataSpansAndPairs else {
            throw TeXFailure(code: .resourceExhausted, message: "Raw metadata pair budget exhausted", range: range)
        }
        rawMetadataSpansAndPairs += attributes.count
        for text in [value] + attributes.flatMap({ [$0.name, $0.value] }) {
            guard text.utf8.count <= request.budgets.sourceBytes - rawMetadataBytes else {
                throw TeXFailure(code: .resourceExhausted, message: "Raw retained metadata byte budget exhausted", range: range)
            }
            rawMetadataBytes += text.utf8.count
        }
    }
}
