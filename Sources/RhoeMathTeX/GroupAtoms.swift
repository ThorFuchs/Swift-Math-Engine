// Pinned nonrecursive atom lowering, shared by the explicit parse machine.
// MIT attribution and exact KaTeX pin: TeXLexer.swift. No grammar/recipe changes.
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathNotation

extension CompatibilityParser {
    // Leaf lowering uses the caller's existing executor and exact selected recipes.
    @inline(never)
    func pinnedFontCompanionGroup(spelling: String, token: TeXToken) throws -> NodeID? {
        guard registry.manifest.fontStyle?.builtinNames.contains(where: { $0.utf8.elementsEqual(spelling.utf8) }) == true else { return nil }
        let definition = try FontBuiltinDefinition(macroName: spelling)
        let range = token.spellingRange
        guard let target = symbols[Array(definition.target.utf8)], target.limits == nil else {
            throw TeXFailure(code: .resourceMismatch, message: "Finite font companion target is not in this registry", range: range)
        }
        let source = FontSourceAtom(text: target.text, role: target.role, atomClass: target.atomClass,
            variant: target.variant, compatibilityFace: target.compatibilityFace, coreText: target.coreText)
        guard let recipe = try fontRecipes[FontRecipeKey(source: source, alphabet: definition.alphabet)] else {
            throw TeXFailure(code: .unsupportedFeature, message: "No selected finite recipe for the pinned font companion", range: range)
        }
        guard expansionCount < request.budgets.expansionSteps else {
            throw TeXFailure(code: .resourceExhausted, message: "Pinned built-in expansion budget exhausted", range: range)
        }
        if !pinnedDefinitions.contains(definition.macroName) {
            let bytes = definition.replacement.text.utf8.count
            guard bytes <= remainingDefinitionBytes else {
                throw TeXFailure(code: .resourceExhausted, message: "Pinned built-in definition byte budget exhausted", range: range)
            }
            remainingDefinitionBytes -= bytes; pinnedDefinitions.insert(definition.macroName)
        }
        expansionCount += 1; cursor += 1
        let span = try request.sources.primary.span(range)
        let atom = try builder.append(.atom(text: recipe.physicalText, role: source.role, atomClass: source.atomClass, variant: source.variant),
            origin: .init(spans: [span], expansions: [.init(macroName: definition.macroName, invocation: span,
                definition: nil, fontDefinition: definition)], recipeID: "pinned-font-companion"), fontRecipe: recipe)
        return try builder.append(.row([atom]), origin: .init(spans: [span], recipeID: "pinned-font-scope"), fontScope: definition.alphabet)
    }

    @inline(never)
    func symbolAtomGroup(spelling: String, token: TeXToken) throws -> NodeID? {
        guard let symbol = symbols[Array(spelling.utf8)], symbol.limits == nil else { return nil }
        try validateIntrinsicSymbol(symbol, spelling: spelling, range: token.spellingRange)
        let range: Range<Int>
        let expansions: [ExpansionOrigin]
        if let definition = symbol.builtinAlias {
            guard definition.recipe != .dualOutputDotless || (featureContext
                && (registry.identity == (try? RegistrySnapshot.featuresPrimaryDotlessIdentity) || compatibilityStretchContext)) else {
                throw TeXFailure(code: .resourceMismatch, message: "Dotless alias requires its exact additive feature selection", range: token.spellingRange)
            }
            // Registry admission validated the exact finite definition/target.
            // Lower its declared atom, never reparse arbitrary wrapper text.
            // Invocation excludes the control word's consumed whitespace;
            // definition coordinates belong to the independent pinned source.
            range = token.spellingRange
            guard expansionCount < request.budgets.expansionSteps else {
                throw TeXFailure(code: .resourceExhausted, message: "Pinned built-in expansion budget exhausted", range: range)
            }
            if !pinnedDefinitions.contains(definition.macroName) {
                let bytes = definition.replacement.text.utf8.count
                guard bytes <= remainingDefinitionBytes else {
                    throw TeXFailure(code: .resourceExhausted, message: "Pinned built-in definition byte budget exhausted", range: range)
                }
                remainingDefinitionBytes -= bytes
                pinnedDefinitions.insert(definition.macroName)
            }
            expansionCount += 1
            expansions = [.init(macroName: definition.macroName, invocation: try request.sources.primary.span(range),
                                definition: nil, pinnedDefinition: definition)]
        } else {
            range = token.range
            expansions = []
        }
        cursor += 1
        let origin = NotationOrigin(spans: [try request.sources.primary.span(range)], expansions: expansions,
                                    recipeID: "symbol:" + symbol.id)
        return try lowerSymbol(symbol, origin: origin, diagnosticRange: range)
    }

    /// Internal migration seam: consume from this parser's request-owned cursor
    /// and reuse its actual symbol lowering. This does not finalize a document,
    /// activate a compiler selection, or grant backend authority.
    func consumeMacroSymbol(from macroCursor: TextMacroParserCursor) throws -> NodeID? {
        guard ownsMacroCursor(macroCursor) else { throw ContractError.invalid("Macro cursor belongs to another parser") }
        guard let head = try macroCursor.peek(), let symbol = symbols[Array(head.spelling.utf8)], symbol.limits == nil else { return nil }
        guard symbol.builtinAlias == nil else {
            throw ContractError.invalid("Macro symbol seam does not yet admit finite alias expansion")
        }
        guard let token = try macroCursor.consume() else { throw ContractError.invalid("Missing macro symbol") }
        let spans: [SourceSpan]
        switch token.location {
        case .authored(let span): spans = [span]
        case .generated(_, _, _, let contributors): spans = contributors
        }
        guard let first = spans.first, first.source == request.sources.primary.key else {
            throw ContractError.invalid("Macro symbol lacks actual primary-source contributors")
        }
        let range = first.start..<first.end
        try validateIntrinsicSymbol(symbol, spelling: token.spelling, range: range)
        let origin = NotationOrigin(spans: spans, recipeID: "symbol:" + symbol.id)
        let node = try lowerSymbol(symbol, origin: origin, diagnosticRange: range)
        try recordMacroPilotSymbol(node, tokenID: token.id, spelling: token.spelling, input: macroCursor)
        return node
    }

    func validateIntrinsicSymbol(_ symbol: SymbolDeclaration, spelling: String, range: Range<Int>) throws {
        if registry.isW24EverydaySource, spelling.utf8.elementsEqual(W24Contract.intrinsicAlphaInput.utf8) {
            guard alphabet == nil || alphabet == .normal else {
                throw TeXFailure(code: .unsupportedFeature,
                    message: "Intrinsic mathematical alpha permits only its selected normal alphabet",
                    range: range)
            }
            guard symbol.id == W24Contract.intrinsicAlphaSymbolID,
                  symbol.fontRecipeID == W24Contract.intrinsicAlphaRecipeID else {
                throw TeXFailure(code: .resourceMismatch, message: "Intrinsic alpha lost its exact selected recipe",
                                 range: range)
            }
        }
    }

    /// Resolve the selected font without allocating a notation node. This
    /// also lets scanned metadata validate the same symbol contract.
    func selectedSymbolFont(_ symbol: SymbolDeclaration, diagnosticRange range: Range<Int>) throws -> (FontSourceAtom, FontAtomRecipe, MathAlphabet?)? {
        if atomContractRevision == FontStyleContract.revision || operatorContext {
            let source = FontSourceAtom(text: symbol.text, role: symbol.role, atomClass: symbol.atomClass,
                variant: symbol.variant, compatibilityFace: symbol.compatibilityFace, coreText: symbol.coreText)
            // The historical finite aliases carry an implicit inner font.
            // This replaces an enclosing font just as their pinned expansion does.
            let implicit: MathAlphabet?
            switch symbol.builtinAlias?.recipe {
            case .mathItalicCapital: implicit = .textItalic
            case .uprightCapital: implicit = .roman
            default: implicit = nil
            }
            let requested = implicit ?? alphabet
            let declared = symbol.fontRecipeID.flatMap { registry.fontRecipe(id: $0) }
            let recipe: FontAtomRecipe?
            if let declared, declared.sourceKind == .wideLiteral || requested == nil {
                // Intrinsic styled Unicode wins over an outer wrapper only
                // through the selected, typed wideLiteral recipe authority.
                recipe = declared
            } else { recipe = try fontRecipes[FontRecipeKey(source: source, alphabet: requested)] }
            if requested != nil || symbol.fontRecipeID != nil {
                guard let recipe else {
                    throw TeXFailure(code: .unsupportedFeature, message: "No selected finite font recipe for this source atom/alphabet", range: range)
                }
                return (source, recipe, implicit)
            }
        }
        return nil
    }

    func lowerSymbol(_ symbol: SymbolDeclaration, origin: NotationOrigin,
                             diagnosticRange range: Range<Int>) throws -> NodeID {
        if let (source, recipe, implicit) = try selectedSymbolFont(symbol, diagnosticRange: range) {
            let atom = try builder.append(.atom(text: recipe.physicalText, role: source.role,
                atomClass: source.atomClass, variant: source.variant), origin: origin, fontRecipe: recipe)
            if let implicit {
                return try builder.append(.row([atom]), origin: .init(spans: origin.spans, recipeID: "pinned-font-scope"), fontScope: implicit)
            }
            return atom
        }
        return try builder.append(.atom(text: symbol.text, role: symbol.role, atomClass: symbol.atomClass,
                                        variant: symbol.variant),
            origin: origin,
            compatibilityFace: symbol.compatibilityFace, coreText: symbol.coreText)
    }

    @inline(never)
    func declaredSum(token: TeXToken, spelling: String, featureID: String) throws -> NodeID {
        guard let symbol = symbols[Array(spelling.utf8)], let limits = symbol.limits else {
            throw failure(.resourceMismatch, "Missing admitted sum declaration")
        }
        return try append(.largeOperator(symbolID: symbol.id, text: symbol.text, limits: limits),
                          token.range, recipe: featureID)
    }
}
