// Pinned Parser.handleInfixNodes/genfrac.ts. MIT attribution: TeXLexer.swift.
import Foundation
import SwiftMathModel
import SwiftMathCatalog

// Internal token-window state only. Published semantics/provenance use Model.
struct FeatureInfixScan {
    let command: FeatureFractionCommand
    let token: SourceSpan
    let pivot: Int
    let denominatorStart: Int
    let thickness: (value: FeatureLength, origin: NotationOrigin)?
}

extension CompatibilityParser {
    func featureInfixCommand() -> FeatureFractionCommand? {
        guard featureContext, cursor < limit,
              let command = FeatureFractionCommand(rawValue: String(text(at: cursor).dropFirst())),
              command.command == text(at: cursor), [.over, .choose, .atop, .brace, .brack, .above].contains(command) else { return nil }
        return command
    }

    func scanFeatureInfix(_ command: FeatureFractionCommand, pivot: Int, depth: Int) throws -> FeatureInfixScan {
        let range = tokens[cursor].spellingRange
        try featureDebit(at: range)
        cursor += 1
        let thickness: (value: FeatureLength, origin: NotationOrigin)?
        if command == .above {
            let size = try featureSizeArgument(depth: depth + 1)
            thickness = (size.value, size.origin) // Blank above is explicit0pt, not defaultRule.
        } else { thickness = nil }
        return .init(command: command, token: try request.sources.primary.span(range), pivot: pivot,
            denominatorStart: currentRange.lowerBound, thickness: thickness)
    }

    func finishFeatureInfix(_ scan: FeatureInfixScan, children: [NodeID], scope: Range<Int>) throws -> NodeID {
        let numeratorRange = scope.lowerBound..<scan.token.start
        let denominatorRange = min(scan.denominatorStart, scope.upperBound)..<scope.upperBound
        let numerator = try featureOrdgroup(Array(children[..<scan.pivot]), range: numeratorRange)
        let denominator = try featureOrdgroup(Array(children[scan.pivot...]), range: denominatorRange)
        var arguments: [FractionArgumentSource] = []
        let thickness: FractionThickness
        if let explicit = scan.thickness {
            thickness = .explicit(explicit.value)
            arguments.append(.init(role: .thickness, origin: explicit.origin))
        } else { thickness = scan.command == .over ? .defaultRule : .none }
        arguments += [try featureArgument(.numerator, numeratorRange), try featureArgument(.denominator, denominatorRange)]
        let left: String? = scan.command == .choose ? "(" : scan.command == .brace ? "\\{" : scan.command == .brack ? "[" : nil
        let right: String? = scan.command == .choose ? ")" : scan.command == .brace ? "\\}" : scan.command == .brack ? "]" : nil
        let provenance = try FractionSourceProvenance(command: scan.token,
            scope: request.sources.primary.span(scope), arguments: arguments)
        let intent = GeneralizedFractionIntent(command: scan.command, style: .inherited, thickness: thickness,
            thicknessOrigin: scan.thickness?.origin, leftDelimiterID: left, rightDelimiterID: right, provenance: provenance)
        return try builder.append(.fraction(numerator: numerator, denominator: denominator, style: .inherited, bar: thickness.hasBar),
            origin: .init(spans: [request.sources.primary.span(scope)], recipeID: FeatureContract.fractionRecipeID(scan.command)),
            generalizedFractionIntent: intent)
    }

    func featureArgument(_ role: FractionArgumentRole, _ range: Range<Int>) throws -> FractionArgumentSource {
        .init(role: role, origin: try .init(spans: [request.sources.primary.span(range)]))
    }

    /// Reuse only an actual plain ordgroup; accents/fonts/fences also use typed
    /// group/row nodes and must not be mistaken for the pin's original ordgroup.
    private func featureOrdgroup(_ children: [NodeID], range: Range<Int>) throws -> NodeID {
        if children.count == 1 {
            let node = builder.nodes[Int(children[0].rawValue)]
            if case .group = node.kind, node.origin.recipeID == "math-group", node.decorationIntent == nil,
               node.fontScope == nil, node.mathStyle == nil, node.operatorIntent == nil, node.fenceIntent == nil {
                return children[0]
            }
        }
        let body = try children.count == 1 ? children[0] : append(.row(children), range, recipe: "W18.infix-items")
        return try append(.group(body), range, recipe: "W18.infix-ordgroup")
    }

    func featureDelimiter(_ node: NotationNode, atomClass: AtomClass) throws -> String? {
        guard case .atom(let text, let role, let cls, let variant) = node.kind, cls == atomClass,
              node.delimiterIntent == nil else { return nil }
        let logical: String
        if let recipe = node.fontRecipe {
            // Only the two explicit v2 selections recover a plain registered
            // source atom from its exact selected intrinsic recipe. An authored
            // font/style wrapper remains a row/group and cannot enter this path.
            let source = recipe.source
            guard featureContext, registry.fontRecipe(id: recipe.id) == recipe,
                  FontStyleContract.admits(recipe), recipe.requestedAlphabet == nil,
                  recipe.sourceKind == nil || recipe.sourceKind == .registered,
                  source.role == .symbol, source.atomClass == atomClass, source.variant == .normal,
                  role == source.role, variant == source.variant,
                  text.utf8.elementsEqual(recipe.physicalText.utf8),
                  node.compatibilityFace == nil, node.coreText == nil,
                  node.fontScope == nil, node.mathStyle == nil, node.atomClassOverride == nil,
                  node.operatorIntent == nil, node.fenceIntent == nil, node.operatorNameAtom == nil,
                  node.glueIntent == nil, node.spaceIntent == nil, node.decorationIntent == nil,
                  node.generalizedFractionIntent == nil,
                  recipe.logicalText.utf8.elementsEqual((source.coreText ?? source.text).utf8) else { return nil }
            logical = source.coreText ?? source.text
        } else {
            logical = node.coreText ?? text
        }
        let selected = Set(registry.manifest.operatorDelimiter?.delimiterIDs ?? [])
        let choices = OperatorDelimiterContract.delimiters.filter { selected.contains($0.id) && $0.logicalText == logical }
        let original = try node.origin.spans.first.map { try request.sources.primary.slice($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        if let original, let exact = choices.first(where: { $0.input == original }) { return exact.id }
        if let exact = choices.first(where: { $0.input == logical }) { return exact.id }
        guard let canonical = choices.sorted(by: { $0.id.utf8.lexicographicallyPrecedes($1.id.utf8) }).first else {
            throw TeXFailure(code: .unsupportedFeature, message: "genfrac delimiter is outside the finite selected inventory",
                range: node.origin.spans[0].start..<node.origin.spans[0].end)
        }
        return canonical.id
    }

    func featureRawArgument(depth: Int) throws -> (text: String, range: Range<Int>) {
        skipSpaces()
        guard cursor < limit else { throw failure(.invalidSyntax, "Missing literal fraction argument") }
        let start = cursor
        var first = cursor, end = cursor + 1, after = end
        if text(at: cursor) == "{" {
            first += 1
            var index = first, nesting = 0
            while index < limit {
                let token = text(at: index)
                if nesting == 0 && token == "}" { break }
                if token == "{" { nesting += 1; try checkDepth(depth + nesting) }
                else if token == "}" { nesting -= 1 }
                index += 1
            }
            guard index < limit else { throw failure(.invalidSyntax, "Unterminated literal fraction argument") }
            end = index; after = index + 1
        } else if text(at: cursor) == "}" { throw failure(.invalidSyntax, "Unexpected closing fraction argument") }
        var value = ""
        for index in first..<end { value += text(at: index) }
        cursor = after
        return (value, tokens[start].range.lowerBound..<tokens[after - 1].range.upperBound)
    }

    func featureSizeArgument(depth: Int) throws -> (value: FeatureLength, isBlank: Bool, origin: NotationOrigin) {
        skipSpaces()
        guard cursor < limit else { throw failure(.invalidSyntax, "Missing fraction dimension") }
        let text: String, range: Range<Int>
        if self.text(at: cursor) == "{" {
            let raw = try featureRawArgument(depth: depth)
            text = raw.text; range = raw.range
        } else {
            let start = cursor
            var state = FeatureSizeSyntax.PrefixState.start, value = ""
            while cursor < limit, let next = FeatureSizeSyntax.appending(self.text(at: cursor), to: state) {
                value += self.text(at: cursor); state = next; cursor += 1
            }
            guard cursor > start else { throw failure(.invalidSyntax, "Invalid fraction dimension") }
            text = value; range = tokens[start].range.lowerBound..<tokens[cursor - 1].range.upperBound
        }
        let parsed = try FeatureSizeSyntax.parse(text, range: range)
        return (parsed.value, parsed.isBlank, try .init(spans: [request.sources.primary.span(range)]))
    }
}

extension CompatibilityParser {
    /// A bracketed size, as \rule's optional shift; nil when no bracket follows.
    func optionalSizeArgument() throws -> FeatureLength? {
        skipSpaces()
        guard cursor < limit, text(at: cursor) == "[" else { return nil }
        let start = cursor
        cursor += 1
        var value = ""
        while cursor < limit, text(at: cursor) != "]" { value += text(at: cursor); cursor += 1 }
        guard cursor < limit else { throw failure(.invalidSyntax, "Unterminated optional size") }
        cursor += 1
        return try FeatureSizeSyntax.parse(value, range: tokens[start].range.lowerBound..<tokens[cursor - 1].range.upperBound).value
    }
}
