// KaTeX-derived dispatch/control rules: pinned op.ts, operatorname.ts, Parser.ts.
// MIT notice and exact third-party pin: TeXLexer.swift / ThirdParty/KaTeX.
import Foundation
import RhoeMathModel
import RhoeMathCatalog

extension CompatibilityParser {
    /// Retain the actual consumed control token and its real source contributors.
    func applyMacroLimitControl(base: NodeID, token: TextMacroParserCursor.Token, input: TextMacroParserCursor) throws {
        let node = builder.nodes[Int(base.rawValue)]
        guard let intent = node.operatorIntent,
              let kind = OperatorLimitControlKind(rawValue: String(token.spelling.dropFirst())),
              token.spelling == "\\" + kind.rawValue else {
            throw ContractError.invalid("Limit controls require an actual direct operator")
        }
        let contributors = macroPilotSpans(token.location)
        let documents = [request.sources.primary] + request.sources.definitions
        guard let span = contributors.last(where: { span in
                  guard let source = documents.first(where: { $0.key == span.source }),
                        let text = try? source.slice(span) else { return false }
                  return text == token.spelling
              }),
              intent.controls.last.map({ $0.span.source == span.source && $0.span.end <= span.start }) ?? true,
              contributors.count <= request.budgets.tokens - node.origin.spans.count,
              intent.controls.count < request.budgets.tokens else {
            throw ContractError.invalid("Limit control requires ordered real source contributors")
        }
        try input.chargeRetainedSpans(contributors.count + 1)
        let origin = NotationOrigin(spans: node.origin.spans + contributors,
            expansions: node.origin.expansions, recipeID: node.origin.recipeID)
        try builder.replace(.init(id: node.id, kind: node.kind, origin: origin,
            compatibilityFace: node.compatibilityFace, coreText: node.coreText,
            fontScope: node.fontScope, mathStyle: node.mathStyle, atomClassOverride: node.atomClassOverride,
            fontRecipe: node.fontRecipe,
            operatorIntent: .init(definitionID: intent.definitionID, controls: intent.controls + [.init(kind: kind, span: span)]),
            delimiterIntent: node.delimiterIntent, fenceIntent: node.fenceIntent,
            operatorNameAtom: node.operatorNameAtom, glueIntent: node.glueIntent))
        try input.bindLimitControl(node: base, tokenID: token.id)
    }
    func limitControl(base: NodeID) throws {
        let node = builder.nodes[Int(base.rawValue)]
        guard let intent = node.operatorIntent else {
            throw failure(.invalidSyntax, "Limit controls require an operator")
        }
        let token = tokens[cursor]
        let control = OperatorLimitControl(kind: text(at: cursor) == "\\limits" ? .limits : .nolimits,
            span: try request.sources.primary.span(token.spellingRange))
        cursor += 1
        try builder.replace(.init(id: node.id, kind: node.kind,
            origin: .init(spans: [request.sources.primary.span(span(of: base).start..<token.range.upperBound)],
                expansions: node.origin.expansions, recipeID: node.origin.recipeID),
            compatibilityFace: node.compatibilityFace, coreText: node.coreText,
            fontScope: node.fontScope, mathStyle: node.mathStyle, atomClassOverride: node.atomClassOverride,
            fontRecipe: node.fontRecipe, operatorIntent: .init(definitionID: intent.definitionID, controls: intent.controls + [control]),
            delimiterIntent: node.delimiterIntent, fenceIntent: node.fenceIntent,
            operatorNameAtom: node.operatorNameAtom, glueIntent: node.glueIntent))
    }

    func chargeOperatorWork(steps: Int, definition: OperatorBuiltinDefinition?) throws {
        guard steps <= request.budgets.expansionSteps - expansionCount else {
            throw failure(.resourceExhausted, "Finite operator expansion/helper budget exhausted")
        }
        if let definition, !pinnedDefinitions.contains(definition.macroName) {
            let bytes = definition.replacement.text.utf8.count
            guard bytes <= remainingDefinitionBytes else { throw failure(.resourceExhausted, "Finite operator definition byte budget exhausted") }
            remainingDefinitionBytes -= bytes; pinnedDefinitions.insert(definition.macroName)
        }
        expansionCount += steps
    }

    func normalizeNameLeaves(_ body: NodeID, owner: NodeID) throws {
        let bodyNode = builder.nodes[Int(body.rawValue)]
        let ids: [NodeID]
        if case .row(let children) = bodyNode.kind, bodyNode.fontScope == nil, bodyNode.mathStyle == nil,
           bodyNode.operatorIntent == nil, bodyNode.glueIntent == nil { ids = children }
        else { ids = [body] }
        for id in ids {
            let node = builder.nodes[Int(id.rawValue)]
            guard node.negatedRelationIntent == nil else {
                throw TeXFailure(code: .unsupportedFeature,
                    message: "Finite negated relations are outside the selected operator-name text subset",
                    range: span(of: id).start..<span(of: id).end)
            }
            guard case .atom(let physical, _, _, _) = node.kind, node.delimiterIntent == nil else { continue }
            let source = node.fontRecipe?.source.text ?? physical
            let normalized = source.replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "∗", with: "*")
            guard let glyph = registry.operatorNameGlyph(sourceText: source, normalizedText: normalized, face: .mainRegular) else {
                throw TeXFailure(code: .unsupportedFeature, message: "No selected exact operator-name leaf recipe", range: span(of: id).start..<span(of: id).end)
            }
            try builder.replace(.init(id: id, kind: .atom(text: source, role: .text, atomClass: .ordinary, variant: .normal),
                origin: node.origin, operatorNameAtom: .init(sourceText: source, normalizedText: normalized,
                    owner: owner, glyphRecipeID: glyph.id)))
        }
    }

    func appendMacroCompoundOperator(_ definition: OperatorDefinition, token: TextMacroParserCursor.Token,
                                     input: TextMacroParserCursor) throws -> NodeID {
        let builtin = try OperatorBuiltinDefinition(macroName: definition.input)
        let prefix = "\\DOTSB\\operatorname*{"
        guard let replacement = definition.expansion, replacement == builtin.replacement.text,
              (definition.id == "\\plim" || (replacement.hasPrefix(prefix) && replacement.hasSuffix("}"))) else {
            throw ContractError.invalid("Compound operator differs from its pinned replacement")
        }
        if !pinnedDefinitions.contains(builtin.macroName) {
            let bytes = builtin.replacement.text.utf8.count
            guard bytes <= remainingDefinitionBytes else { throw ContractError.limitExceeded("operator definition bytes") }
            try input.chargePinnedDefinitionBytes(bytes)
            remainingDefinitionBytes -= bytes; pinnedDefinitions.insert(builtin.macroName)
        }
        for _ in 0..<(1 + builtin.helpers.count) { try input.chargePinnedMacroExpansion() }
        let spans = macroPilotSpans(token.location)
        let documents = [request.sources.primary] + request.sources.definitions
        guard let invocation = spans.first(where: { span in
            guard let source = documents.first(where: { $0.key == span.source }),
                  let text = try? source.slice(span) else { return false }
            return text == token.spelling
        }) else { throw ContractError.invalid("Compound operator lacks its authored contributor") }
        try input.chargeRetainedSpans(spans.count + 1)
        let origin = NotationOrigin(spans: spans, expansions: [.init(macroName: token.spelling,
            invocation: invocation, definition: nil, operatorDefinition: builtin)], recipeID: "finite-operator:" + definition.id)
        let owner = try builder.reserve(origin: origin)
        if definition.id == "\\plim" {
            guard registry.operatorDefinition(for: "\\operatorname") != nil else {
                throw ContractError.invalid("Compound operator name is absent from registry")
            }
            let inner = try builder.reserve(origin: origin)
            let body = try compoundNameBody(definition.logicalText, owner: inner, origin: origin)
            try input.chargeRetainedSpans(body.count + 1)
            try builder.replace(.init(id: inner, kind: .row(body), origin: origin, fontScope: .roman,
                operatorIntent: .init(definitionID: "\\operatorname")))
            try builder.replace(.init(id: owner, kind: .row([inner]), origin: origin,
                operatorIntent: .init(definitionID: definition.id, controls: [.init(kind: .limits, span: invocation, definitionID: definition.id)])))
        } else {
            let text = String(replacement.dropFirst(prefix.count).dropLast())
            let body = try compoundNameBody(text, owner: owner, origin: origin)
            try input.chargeRetainedSpans(body.count)
            try builder.replace(.init(id: owner, kind: .row(body), origin: origin, fontScope: .roman,
                operatorIntent: .init(definitionID: definition.id)))
        }
        try input.bindCompoundOperator(node: owner, tokenID: token.id)
        return owner
    }

    func compoundOperator(_ definition: OperatorDefinition, token: TeXToken) throws -> NodeID {
        let builtin = try OperatorBuiltinDefinition(macroName: definition.input)
        try chargeOperatorWork(steps: 1 + builtin.helpers.count, definition: builtin)
        let invocation = try request.sources.primary.span(token.spellingRange)
        let origin = NotationOrigin(spans: [invocation], expansions: [.init(macroName: definition.input,
            invocation: invocation, definition: nil, operatorDefinition: builtin)], recipeID: "finite-operator:" + definition.id)
        let owner = try builder.reserve(origin: origin)
        if definition.id == "\\plim" {
            guard registry.operatorDefinition(for: "\\operatorname") != nil else { throw failure(.unsupportedFeature, "Plim inner name is outside selection") }
            let inner = try builder.reserve(origin: origin)
            let body = try compoundNameBody(definition.logicalText, owner: inner, origin: origin)
            try builder.replace(.init(id: inner, kind: .row(body), origin: origin, fontScope: .roman,
                operatorIntent: .init(definitionID: "\\operatorname")))
            try builder.replace(.init(id: owner, kind: .row([inner]), origin: origin,
                operatorIntent: .init(definitionID: definition.id, controls: [.init(kind: .limits, span: invocation, definitionID: definition.id)])))
        } else {
            let prefix = "\\DOTSB\\operatorname*{"
            guard let expansion = definition.expansion, expansion == builtin.replacement.text,
                  expansion.hasPrefix(prefix), expansion.hasSuffix("}") else {
                throw failure(.resourceMismatch, "Finite operator replacement disagrees with authenticated definition")
            }
            let text = String(expansion.dropFirst(prefix.count).dropLast())
            let body = try compoundNameBody(text, owner: owner, origin: origin)
            try builder.replace(.init(id: owner, kind: .row(body), origin: origin, fontScope: .roman,
                operatorIntent: .init(definitionID: definition.id)))
        }
        return owner
    }

    func compoundNameBody(_ text: String, owner: NodeID, origin: NotationOrigin) throws -> [NodeID] {
        let words = text.components(separatedBy: "\\,")
        var ids: [NodeID] = []
        for (index, word) in words.enumerated() {
            if index > 0 { ids.append(try builder.append(.row([]), origin: origin, glueIntent: .thin)) }
            for scalar in word.unicodeScalars {
                let text = String(scalar)
                guard let glyph = registry.operatorNameGlyph(sourceText: text, normalizedText: text, face: .mainRegular) else {
                    throw failure(.unsupportedFeature, "Finite compound name glyph is outside selection")
                }
                ids.append(try builder.append(.atom(text: text, role: .text, atomClass: .ordinary, variant: .normal),
                    origin: origin, operatorNameAtom: .init(sourceText: text, normalizedText: text, owner: owner, glyphRecipeID: glyph.id)))
            }
        }
        return ids
    }
}
