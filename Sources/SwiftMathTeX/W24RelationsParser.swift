// Finite pinned source lowering, not a general macro or overlay parser.
// KaTeX attribution and exact source pin: TeXLexer.swift / W24Contract.
import SwiftMathModel
import SwiftMathCatalog

extension CompatibilityParser {
    @inline(never)
    func w24RelationAtom(spelling: String, token: TeXToken) throws -> NodeID? {
        guard registry.isW24EverydaySource,
              registry.manifest.w24Practical?.relationInputs.contains(where: {
                  $0.utf8.elementsEqual(spelling.utf8)
              }) == true else { return nil }
        guard operatorNameBodyDepth == 0 else {
            throw TeXFailure(code: .unsupportedFeature,
                message: "Finite negated relations are outside the selected operator-name text subset",
                range: token.spellingRange)
        }
        let definition = try RelationBuiltinDefinition(macroName: spelling)
        let range = token.spellingRange
        guard definition.expansionSteps <= request.budgets.expansionSteps - expansionCount else {
            throw TeXFailure(code: .resourceExhausted, message: "Finite relation expansion budget exhausted", range: range)
        }
        // Every occurrence charges its complete canonical macro closure. Each
        // independent helper definition's bytes are charged once per call/key.
        // Check all work before mutating state or constructing the source atom.
        var available = remainingDefinitionBytes
        var fresh: [SourceKey] = []
        for source in definition.definitionSources where !relationDefinitionKeys.contains(source.key) {
            guard source.text.utf8.count <= available else {
                throw TeXFailure(code: .resourceExhausted,
                    message: "Finite relation definition byte budget exhausted", range: range)
            }
            available -= source.text.utf8.count
            fresh.append(source.key)
        }
        let invocation = try request.sources.primary.span(range)
        let intent = try NegatedRelationIntent(builtinName: spelling)
        let origin = NotationOrigin(spans: [invocation], expansions: [
            .init(macroName: spelling, invocation: invocation, definition: nil, relationDefinition: definition)
        ], recipeID: definition.recipeID)
        remainingDefinitionBytes = available
        relationDefinitionKeys.formUnion(fresh)
        expansionCount += definition.expansionSteps
        cursor += 1
        return try builder.append(.atom(text: definition.logicalText, role: .symbol, atomClass: .relation, variant: .normal),
                                  origin: origin, negatedRelationIntent: intent)
    }
}
