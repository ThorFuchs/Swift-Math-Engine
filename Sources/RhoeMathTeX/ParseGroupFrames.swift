// Defunctionalized pinned group dispatch. MIT attribution: TeXLexer.swift.
import RhoeMathModel
import RhoeMathCatalog

/// KaTeX's parseFunction permits a function in a primitive argument only when
/// its declaration admits argument context. Scanned groups remain separate:
/// they first restrict the cursor to the original argument window.
private enum TeXFunctionArgumentContext {
    case atom, primitive

    func permits(allowedInArgument: Bool) -> Bool {
        self == .atom || allowedInArgument
    }
}

/// Tail dispatch: this frame retains no suspended group call after selection.
final class TeXGroupFrame: TeXParseFrame {
    let depth: Int
    let primitive: Bool
    private var functionContext: TeXFunctionArgumentContext { primitive ? .primitive : .atom }
    init(depth: Int, asPrimitiveArgument: Bool = false) { self.depth = depth; primitive = asPrimitiveArgument }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        try p.checkDepth(depth)
        if let input = p.activeMacroCursor {
            if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
               let next = try input.peek(), EnclosureKind(rawValue: next.spelling) != nil {
                guard functionContext.permits(allowedInArgument: false), let command = try input.consume() else {
                    throw try p.macroPilotFailure("Enclosure requires a non-primitive argument", input: input, code: .invalidSyntax)
                }
                try m.push(TeXMacroEnclosureFrame(command: command, depth: depth, textStyle: nil))
                return
            }
            if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
               let next = try input.peek(), ["\\colorbox", "\\fcolorbox", "\\fbox"].contains(next.spelling) {
                guard functionContext.permits(allowedInArgument: false), let command = try input.consume() else {
                    throw try p.macroPilotFailure("Color box requires a non-primitive argument", input: input, code: .invalidSyntax)
                }
                try m.push(TeXMacroColorBoxFrame(command: command, depth: depth, outerStyle: .init(), textMode: false))
                return
            }
            if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
               let next = try input.peek(), next.spelling == "\\textcolor" {
                guard functionContext.permits(allowedInArgument: false), let command = try input.consume() else {
                    throw try p.macroPilotFailure("Text color requires a non-primitive argument", input: input, code: .invalidSyntax)
                }
                try m.push(TeXMacroColorFrame(command: command, depth: depth, declaration: false, terminator: nil))
                return
            }
            if let next = try input.peek(), p.macroExpandedStructuralEnabled,
               let fixed = p.registry.fixedDelimiterCommand(for: next.spelling) {
                guard functionContext.permits(allowedInArgument: false), let command = try input.consume() else {
                    throw try p.macroPilotFailure("Fixed delimiter requires a non-primitive argument", input: input, code: .invalidSyntax)
                }
                try m.push(TeXMacroFixedDelimiterFrame(command: command, fixed: fixed, depth: depth))
                return
            }
            if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
               let next = try input.peek(), next.spelling == "\\substack", p.macroMatrixPilotEnabled {
                guard functionContext.permits(allowedInArgument: false), let command = try input.consume() else {
                    throw try p.macroPilotFailure("Substack requires a non-primitive argument", input: input, code: .invalidSyntax)
                }
                try m.push(TeXMacroSubstackFrame(command: command, depth: depth))
                return
            }
            if let next = try input.peek(), next.spelling == "\\begin", p.macroMatrixPilotEnabled {
                guard functionContext.permits(allowedInArgument: false), let command = try input.consume() else {
                    throw try p.macroPilotFailure("Matrix requires a non-primitive argument", input: input, code: .invalidSyntax)
                }
                try m.push(TeXMacroMatrixFrame(command: command, depth: depth))
                return
            }
            if let next = try input.peek(), p.macroFencePilotEnabled, ["\\left", "\\middle"].contains(next.spelling) {
                guard functionContext.permits(allowedInArgument: false), let command = try input.consume() else {
                    throw try p.macroPilotFailure("Fence requires a non-primitive argument", input: input, code: .invalidSyntax)
                }
                try m.push(TeXMacroFenceFrame(command: command, depth: depth))
                return
            }
            // A new explicit selection: preserve the actual consumed/generated token and scope.
            if (p.compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer)),
               let next = try input.peek(), let intent = p.registry.explicitSpace(for: next.spelling), !intent.isNegative {
                guard let token = try input.consume() else { throw ContractError.invalid("Missing explicit spacing token") }
                let spans = p.macroPilotSpans(token.location)
                guard !spans.isEmpty else { throw ContractError.invalid("Spacing token has no source contributors") }
                try input.chargeRetainedSpans(spans.count)
                let node = try p.builder.append(.row([]), origin: .init(spans: spans, recipeID: AuthoringContract.spaceRecipeID), spaceIntent: intent)
                try input.bindDirectSpace(node: node, tokenID: token.id)
                m.finishNode(node)
                return
            }
            if (p.compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer),
               let next = try input.peek(), p.registry.manifest.w24Practical?.relationInputs.contains(next.spelling) == true {
                if case .generated = next.location, p.compilerRevision != MacroCompilationContract.sharedV15CompilerProducer {
                    throw try p.macroPilotFailure("Generated negated relation requires a separate provenance selection", input: input)
                }
                let definition = try RelationBuiltinDefinition(macroName: next.spelling)
                // This bounded lowering implements the pinned relation, not a
                // dynamic expansion of redefined helpers. Refuse that case
                // rather than silently ignoring a request-local definition.
                var dependencies = ["\\html@mathml", "\\mathrel", "\\char"]
                switch definition.kind {
                case .notEqual:
                    dependencies += ["\\not", "\\@not", "\\mathrlap", "\\nobreak", "="]
                    if next.spelling != "\\neq" { dependencies.append("\\neq") }
                case .notElementOf:
                    dependencies += ["\\in", "\\mathllap", "\\mskip", "/", "1", "m", "u"]
                    if next.spelling != "\\notin" { dependencies.append("\\notin") }
                }
                for dependency in dependencies where try input.hasAuthoredDefinition(dependency) {
                    throw try p.macroPilotFailure("Redefined relation helper requires dynamic expansion", input: input)
                }
                var fresh: [SourceKey] = [], bytes = 0
                for source in definition.definitionSources where !p.relationDefinitionKeys.contains(source.key) {
                    guard source.text.utf8.count <= p.remainingDefinitionBytes - bytes else { throw ContractError.limitExceeded("relation definition source bytes") }
                    bytes += source.text.utf8.count; fresh.append(source.key)
                }
                try input.chargePinnedDefinitionBytes(bytes)
                for _ in 0..<definition.expansionSteps { try input.chargePinnedMacroExpansion() }
                guard let token = try input.consume() else { throw ContractError.invalid("Missing actual relation token") }
                let spans = p.macroPilotSpans(token.location)
                guard let first = spans.first, spans.count <= p.request.budgets.tokens else {
                    throw ContractError.invalid("Relation token lacks bounded source contributors")
                }
                try input.chargeRetainedSpans(spans.count + 1)
                let intent = try NegatedRelationIntent(builtinName: token.spelling)
                let expansion: ExpansionOrigin
                switch token.location {
                case .authored:
                    expansion = .init(macroName: token.spelling, invocation: first, definition: nil, relationDefinition: definition)
                case .generated(let id, let eventIndex, _, let contributors):
                    guard p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                          id == token.id, contributors == spans else {
                        throw ContractError.invalid("Generated relation token provenance mismatch")
                    }
                    expansion = .init(macroName: token.spelling, invocation: first, relationDefinition: definition,
                                      generatedRelation: .init(tokenID: id, eventIndex: eventIndex, contributors: contributors))
                }
                let origin = NotationOrigin(spans: spans, expansions: [expansion], recipeID: definition.recipeID)
                let node = try p.builder.append(.atom(text: definition.logicalText, role: .symbol, atomClass: .relation, variant: .normal), origin: origin, negatedRelationIntent: intent)
                try input.bindDirectRelation(node: node, tokenID: token.id)
                p.remainingDefinitionBytes -= bytes; p.relationDefinitionKeys.formUnion(fresh)
                m.finishNode(node); return
            }
            if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
               let next = try input.peek(), let arrow = StretchArrowCommand(rawValue: next.spelling) {
                guard functionContext.permits(allowedInArgument: false), let command = try input.consume() else {
                    throw try p.macroPilotFailure("Stretch arrow requires a non-primitive argument", input: input, code: .invalidSyntax)
                }
                try m.push(TeXMacroStretchArrowFrame(command: command, arrow: arrow, depth: depth))
                return
            }
            if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
               let next = try input.peek(), let attachment = StackedAttachmentCommand(rawValue: next.spelling) {
                guard functionContext.permits(allowedInArgument: false), let command = try input.consume() else {
                    throw try p.macroPilotFailure("Stacked attachment requires a non-primitive argument", input: input, code: .invalidSyntax)
                }
                try m.push(TeXMacroStackedAttachmentFrame(command: command, attachment: attachment, depth: depth))
                return
            }
            if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
               let next = try input.peek(), let definition = p.registry.operatorDefinition(for: next.spelling),
               (definition.kind == .operatorNameBody || definition.id == "\\plim"), definition.expansion != nil {
                guard functionContext.permits(allowedInArgument: definition.allowedInPrimitiveArgument) else {
                    throw try p.macroPilotFailure("Compound operator requires braces in a primitive argument", input: input, code: .invalidSyntax)
                }
                var helpers = ["\\DOTSB", "\\operatorname", "\\@ifstar", "\\@ifnextchar", "\\@firstoftwo", "\\@secondoftwo", "\\operatornamewithlimits", "\\operatorname@"]
                helpers += definition.id == "\\plim" ? ["\\mathop", "\\limits"] : ["\\,"]
                for helper in helpers {
                    if try input.hasAuthoredDefinition(helper) {
                        throw try p.macroPilotFailure("Redefined operator helper requires dynamic expansion", input: input)
                    }
                }
                guard let token = try input.consume() else { throw ContractError.invalid("Missing compound operator token") }
                m.finishNode(try p.appendMacroCompoundOperator(definition, token: token, input: input))
                return
            }
            if let next = try input.peek(), p.macroOperatorPilotEnabled,
               let definition = p.registry.operatorDefinition(for: next.spelling), definition.expansion == nil,
               definition.kind == .symbol || definition.kind == .builtInName {
                guard functionContext.permits(allowedInArgument: definition.allowedInPrimitiveArgument) else {
                    throw try p.macroPilotFailure("Operator requires braces in a primitive argument", input: input, code: .invalidSyntax)
                }
                guard let token = try input.consume() else { throw ContractError.invalid("Missing macro operator command") }
                let spans = p.macroPilotSpans(token.location)
                guard !spans.isEmpty else { throw ContractError.invalid("Macro operator has no source contributors") }
                try input.chargeRetainedSpans(spans.count)
                let node = try p.builder.append(.largeOperator(symbolID: definition.id, text: definition.logicalText,
                    limits: definition.defaultLimits ? .display : .never),
                    origin: .init(spans: spans, recipeID: "operator:" + definition.id),
                    operatorIntent: .init(definitionID: definition.id))
                try input.bindDirectOperator(node: node, tokenID: token.id)
                m.finishNode(node)
                return
            }
            if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
               let next = try input.peek(), ["\\operatorname", "\\operatornamewithlimits"].contains(next.spelling) {
                guard functionContext.permits(allowedInArgument: false), let command = try input.consume() else {
                    throw try p.macroPilotFailure("Named operator requires a non-primitive argument", input: input, code: .invalidSyntax)
                }
                try m.push(TeXMacroNamedOperatorFrame(command: command, depth: depth))
                return
            }
            if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
               let next = try input.peek(), let font = p.registry.fontCommand(for: next.spelling) {
                guard functionContext.permits(allowedInArgument: font.allowedInPrimitiveArgument),
                      let command = try input.consume() else {
                    throw try p.macroPilotFailure("Font command is outside the selected argument context", input: input, code: .invalidSyntax)
                }
                try m.push(TeXMacroFontFrame(command: command, font: font, depth: depth))
                return
            }
            if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
               let next = try input.peek(), next.spelling == "\\genfrac" {
                guard functionContext.permits(allowedInArgument: true),
                      p.featureSelection?.admits(.genfrac) == true,
                      let command = try input.consume() else {
                    throw try p.macroPilotFailure("Generalized fraction is not selected", input: input)
                }
                try m.push(TeXMacroGeneralFractionFrame(command: command, depth: depth))
                return
            }
            if let next = try input.peek(), p.macroAuthoredTextPilotEnabled,
               next.spelling == "\\text" || ((p.compilerRevision == MacroCompilationContract.sharedV6CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV7CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV8CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV9CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV10CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV11CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV12CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer))))))) && TextStyleCommand(rawValue: next.spelling) != nil) {
                // text.ts admits its text functions in argument context. The
                // current shared selection adds that composition while older
                // selections retain their original admission boundaries.
                let argumentTextEnabled = p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer
                guard functionContext.permits(allowedInArgument: argumentTextEnabled), let command = try input.consume() else {
                    throw try p.macroPilotFailure("Text pilot requires a non-primitive authored command", input: input)
                }
                let inherited = p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer ? p.alphabet : nil
                try m.push(TeXMacroAuthoredTextFrame(command: command, depth: depth, outerStyle: .init(inheritedMathFont: inherited)))
                return
            }
            if let next = try input.peek(), next.spelling == "\\cdots", p.macroCenteredDotsPilotEnabled {
                guard let invocation = try input.consume() else { throw ContractError.invalid("Missing actual dots invocation") }
                let future = try input.peekRaw()
                m.finishNode(try p.appendMacroPilotCenteredDots(invocation: invocation, future: future, input: input))
                return
            }
            if let next = try input.peek(), let kind = DecorationKind(rawValue: String(next.spelling.dropFirst())),
               kind.command == next.spelling, kind.recipe == .brace {
                guard p.macroBracePilotEnabled, functionContext.permits(allowedInArgument: false), p.featureSelection?.admits(kind) == true else {
                    throw try p.macroPilotFailure("Brace decoration is outside the selected macro parser pilot", input: input)
                }
                guard let command = try input.consume() else { throw ContractError.invalid("Missing macro brace command") }
                try m.push(TeXMacroBraceFrame(command: command, kind: kind, depth: depth))
                return
            }
            if let next = try input.peek(), let kind = DecorationKind(rawValue: String(next.spelling.dropFirst())),
               kind.command == next.spelling, kind.recipe == .fixedAccent, p.macroAccentPilotEnabled {
                guard functionContext.permits(allowedInArgument: false), p.featureSelection?.admits(kind) == true else {
                    throw try p.macroPilotFailure("Accent is outside the selected macro parser pilot", input: input)
                }
                guard let command = try input.consume() else { throw ContractError.invalid("Missing macro accent command") }
                try m.push(TeXMacroBraceFrame(command: command, kind: kind, depth: depth))
                return
            }
            if let next = try input.peek(), let kind = DecorationKind(rawValue: String(next.spelling.dropFirst())),
               kind.command == next.spelling, [.stretchAccent, .rule].contains(kind.recipe), p.macroExpandedStructuralEnabled {
                guard functionContext.permits(allowedInArgument: false), p.featureSelection?.admits(kind) == true, let command = try input.consume() else {
                    throw try p.macroPilotFailure("Wide decoration is outside the selected macro route", input: input)
                }
                try m.push(TeXMacroBraceFrame(command: command, kind: kind, depth: depth))
                return
            }
            if let next = try input.peek(),
               ["\\frac", "\\sqrt"].contains(where: { next.spelling.utf8.elementsEqual($0.utf8) }) ||
                (p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer &&
                 (FeatureFractionCommand(rawValue: String(next.spelling.dropFirst()))?.isPrimary == true || next.spelling == "\\cfrac") && next.spelling.hasPrefix("\\")) {
                let allowedInArgument = p.macroExtendedStructuresEnabled && next.spelling != "\\sqrt"
                guard p.macroStructuresEnabled, functionContext.permits(allowedInArgument: allowedInArgument) else {
                    throw try p.macroPilotFailure("Macro fraction/root is outside this source selection", input: input)
                }
                guard let command = try input.consume() else { throw ContractError.invalid("Missing macro structure command") }
                try m.push(TeXMacroStructureFrame(command: command, depth: depth))
                return
            }
            if let next = try input.peek(), next.spelling.utf8.elementsEqual("{".utf8) {
                try m.push(TeXScannedGroupFrame(optional: false, depth: depth))
                return
            }
            guard let node = try p.consumeMacroSymbol(from: input) else {
                throw try p.macroPilotFailure("Input is outside the internal macro symbol pilot", input: input)
            }
            m.finishNode(node)
            return
        }
        guard p.cursor < p.limit else { throw p.failure(.invalidSyntax, "Expected math group") }
        let token = p.tokens[p.cursor], spelling = p.text(at: p.cursor)
        if p.textConstructionEnabled, let command = TextStyleCommand(rawValue: spelling) {
            guard p.alphabet == nil else { throw p.failure(.unsupportedFeature, "Text inside a math-font override is not in this text slice") }
            try m.push(TeXTextFrame(command: command, outerStyle: .init(), depth: depth)); return
        }
        if spelling == "{" { try m.push(TeXScannedGroupFrame(optional: false, depth: depth)); return }
        guard !["}", "^", "_"].contains(spelling) else { throw p.failure(.invalidSyntax, "Expected math group") }
        if p.rawDataContext, spelling == RawDataCommand.htmlData.spelling {
            try m.push(TeXRawDataFrame(depth: depth, primitive: primitive)); return
        }
        if p.authoringContext {
            if let space = try p.authoringSpace() { m.finishNode(space); return }
            if spelling == "\\substack" { try m.push(TeXEnvironmentFrame(depth: depth, primitive: primitive, substack: true)); return }
            if ["\\hline", "\\hdashline"].contains(spelling) { throw p.failure(.invalidSyntax, "Table rules require an exposed row boundary") }
            if spelling == "\\cr" {
                if p.authoringSelection?.permitsCr == true {
                    try p.rejectBareCrBracket(at: p.cursor)
                    throw p.failure(.invalidSyntax, "Misplaced table row break")
                }
                throw p.failure(.unsupportedFeature, "Bare cr is reserved to a separate stretch selection")
            }
        }
        if p.featureContext {
            if let kind = DecorationKind(rawValue: String(spelling.dropFirst())), kind.command == spelling {
                try m.push(TeXDecorationFrame(kind: kind, depth: depth, primitive: primitive)); return
            }
            if let command = FeatureFractionCommand(rawValue: String(spelling.dropFirst())), command.command == spelling {
                try m.push(TeXFeatureFractionFrame(command: command, depth: depth)); return
            }
        }
        if p.tableContext, spelling == "\\begin" { try m.push(TeXEnvironmentFrame(depth: depth, primitive: primitive)); return }
        if p.compatibilityDisplayContext, p.environmentStack.last == .equationStar,
           spelling == "\\\\" || spelling == "\\cr" {
            throw p.failure(.unsupportedFeature, "Display-newline strict-warning behavior inside equation* is outside this finite source policy")
        }
        if p.tableContext, ["\\end", "&", "\\\\"].contains(spelling) { throw p.failure(.invalidSyntax, "Misplaced environment separator or end") }
        if p.operatorContext {
            if p.registry.fixedDelimiterCommand(for: spelling) != nil || ["\\left", "\\middle", "\\right"].contains(spelling) {
                try m.push(TeXDelimiterFrame(depth: depth, primitive: primitive)); return
            }
            if ["\\,", "\\limits", "\\nolimits"].contains(spelling) || p.registry.operatorDefinition(for: spelling) != nil {
                try m.push(TeXOperatorFrame(depth: depth, primitive: primitive)); return
            }
        }
        if let result = try p.w24RelationAtom(spelling: spelling, token: token) { m.finishNode(result); return }
        if let result = try p.pinnedFontCompanionGroup(spelling: spelling, token: token) { m.finishNode(result); return }
        if let command = p.registry.fontCommand(for: spelling) {
            try m.push(TeXFontFrame(command: command, token: token, depth: depth, primitive: primitive)); return
        }
        if let command = p.registry.styleCommand(for: spelling) {
            try m.push(TeXStyleFrame(command: command, token: token, depth: depth, primitive: primitive)); return
        }
        if let command = p.commands[spelling] {
            try m.push(TeXStandardCommandFrame(command: command, token: token, spelling: spelling, depth: depth, primitive: primitive)); return
        }
        if let result = try p.symbolAtomGroup(spelling: spelling, token: token) { m.finishNode(result); return }
        throw p.failure(.unsupportedFeature, "Input is outside the released registry/implementation: " + spelling)
    }
}

/// Optional lower label and required upper label share the ordinary macro cursor.
final class TeXMacroStretchArrowFrame: TeXParseFrame {
    let command: TextMacroParserCursor.Token
    let arrow: StretchArrowCommand
    let depth: Int
    private var phase = 0
    private var lower: NodeID?
    init(command: TextMacroParserCursor.Token, arrow: StretchArrowCommand, depth: Int) {
        self.command = command; self.arrow = arrow; self.depth = depth
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let input = p.activeMacroCursor else { throw ContractError.invalid("Missing stretch-arrow cursor") }
        if phase == 0 {
            while let next = try input.peekRaw(), next.spelling == " " { try input.consumeRawSpace() }
            if try input.peekRaw()?.spelling == "[" {
                phase = 1; try m.descend(self, TeXScannedGroupFrame(optional: true, depth: depth + 1)); return
            }
            phase = 2; try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return
        }
        if phase == 1 {
            lower = try m.takeNode(); phase = 2
            try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return
        }
        let upper = try m.takeNode()
        let spans = p.macroPilotSpans(command.location) + (lower.map { p.builder.nodes[Int($0.rawValue)].origin.spans } ?? [])
            + p.builder.nodes[Int(upper.rawValue)].origin.spans
        guard !spans.isEmpty, spans.count <= p.request.budgets.tokens else { throw ContractError.limitExceeded("stretch-arrow provenance") }
        try input.chargeRetainedSpans(spans.count)
        let node = try p.builder.append(.row([upper] + (lower.map { [$0] } ?? [])),
            origin: .init(spans: spans, recipeID: "macro-stretch-arrow"), atomClassOverride: .relation,
            stretchArrowIntent: .init(command: arrow, hasLower: lower != nil))
        try input.bindStretchArrow(node: node, commandID: command.id)
        m.finishNode(node)
    }
}

/// Reuses the normal script and class machinery for the three source functions.
final class TeXMacroStackedAttachmentFrame: TeXParseFrame {
    let command: TextMacroParserCursor.Token
    let attachment: StackedAttachmentCommand
    let depth: Int
    private var phase = 0
    private var label: NodeID?
    init(command: TextMacroParserCursor.Token, attachment: StackedAttachmentCommand, depth: Int) {
        self.command = command; self.attachment = attachment; self.depth = depth
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let input = p.activeMacroCursor else { throw ContractError.invalid("Missing attachment cursor") }
        if phase == 0 { phase = 1; try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return }
        if phase == 1 { label = try m.takeNode(); phase = 2; try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return }
        guard let label else { throw ContractError.invalid("Missing attachment label") }
        let base = try m.takeNode()
        let baseNode = p.builder.nodes[Int(base.rawValue)]
        let classNode: NodeID
        if case .group(let child) = baseNode.kind { classNode = child } else { classNode = base }
        let atomClass: AtomClass = attachment == .stackrel ? .relation : p.binrelClass(classNode)
        let spans = p.macroPilotSpans(command.location) + p.builder.nodes[Int(label.rawValue)].origin.spans + baseNode.origin.spans
        guard !spans.isEmpty, spans.count <= p.request.budgets.tokens else { throw ContractError.limitExceeded("stacked attachment provenance") }
        try input.chargeRetainedSpans(spans.count)
        try input.chargeRetainedSpans(spans.count)
        let intent = StackedAttachmentIntent(command: attachment, atomClass: atomClass)
        let script = try p.builder.append(.scripts(base: base, lower: attachment == .underset ? label : nil,
            upper: attachment == .underset ? nil : label, placement: .limits),
            origin: .init(spans: spans, recipeID: "macro-stacked:" + attachment.rawValue), stackedAttachmentIntent: intent)
        let wrapper = try p.builder.append(.row([script]), origin: .init(spans: spans, recipeID: "macro-stacked-class"), atomClassOverride: atomClass)
        try input.bindStackedAttachment(node: wrapper, commandID: command.id)
        m.finishNode(wrapper)
    }
}

final class TeXMacroNamedOperatorFrame: TeXParseFrame {
    let command: TextMacroParserCursor.Token
    let depth: Int
    private var waiting = false
    private var star: TextMacroParserCursor.Token?
    private var owner: NodeID?
    private var outer: MathAlphabet?
    private var ownsAlphabet = false
    private var ownsNameBody = false

    init(command: TextMacroParserCursor.Token, depth: Int) { self.command = command; self.depth = depth }

    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let input = p.activeMacroCursor else { throw ContractError.invalid("Missing named-operator cursor") }
        if !waiting {
            if command.spelling == "\\operatorname" {
                // The builtin may not ignore caller overrides of its helpers.
                for helper in ["\\@ifstar", "\\@ifnextchar", "\\@firstoftwo", "\\@secondoftwo", "\\operatornamewithlimits", "\\operatorname@"] {
                    if try input.hasAuthoredDefinition(helper) {
                        throw try p.macroPilotFailure("Redefined operator-name helper requires dynamic expansion", input: input)
                    }
                }
                let builtin = try OperatorBuiltinDefinition(macroName: "\\operatorname")
                if !p.pinnedDefinitions.contains(builtin.macroName) {
                    let bytes = builtin.replacement.text.utf8.count
                    guard bytes <= p.remainingDefinitionBytes else { throw ContractError.limitExceeded("operator definition bytes") }
                    try input.chargePinnedDefinitionBytes(bytes)
                    p.remainingDefinitionBytes -= bytes
                    p.pinnedDefinitions.insert(builtin.macroName)
                }
                for _ in 0..<(1 + builtin.helpers.count) { try input.chargePinnedMacroExpansion() }
                while let next = try input.peek(), next.spelling == " " { _ = try input.consume() }
                if let next = try input.peek(), next.spelling == "*" { star = try input.consume() }
            }
            let spans = p.macroPilotSpans(command.location)
            guard !spans.isEmpty else { throw ContractError.invalid("Named operator lacks command provenance") }
            owner = try p.builder.reserve(origin: .init(spans: spans))
            outer = p.alphabet; p.alphabet = .roman; ownsAlphabet = true
            p.operatorNameBodyDepth += 1; ownsNameBody = true; waiting = true
            try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1))
            return
        }
        guard let owner else { throw ContractError.invalid("Missing named operator owner") }
        let body = try m.takeNode()
        let bodyNode = p.builder.nodes[Int(body.rawValue)]
        if case .group(let child) = bodyNode.kind { try p.normalizeNameLeaves(child, owner: owner) }
        else { try p.normalizeNameLeaves(body, owner: owner) }
        let spans = p.macroPilotSpans(command.location) + (star.map { p.macroPilotSpans($0.location) } ?? []) + bodyNode.origin.spans
        guard spans.count <= p.request.budgets.tokens else { throw ContractError.limitExceeded("operator-name provenance") }
        try input.chargeRetainedSpans(spans.count)
        let id = command.spelling == "\\operatornamewithlimits" ? command.spelling : (star == nil ? "\\operatorname" : "\\operatorname*")
        guard p.registry.operatorDefinition(for: id) != nil else { throw ContractError.invalid("Named operator is absent from registry") }
        var expansions: [ExpansionOrigin] = []
        if command.spelling == "\\operatorname" {
            let builtin = try OperatorBuiltinDefinition(macroName: command.spelling)
            let documents = [p.request.sources.primary] + p.request.sources.definitions
            guard let invocation = p.macroPilotSpans(command.location).first(where: { span in
                guard let source = documents.first(where: { $0.key == span.source }),
                      let text = try? source.slice(span) else { return false }
                return text == command.spelling
            }) else { throw ContractError.invalid("Named operator has no authored command contributor") }
            expansions = [.init(macroName: command.spelling, invocation: invocation,
                                definition: nil, operatorDefinition: builtin)]
        }
        try p.builder.replace(.init(id: owner, kind: .row([body]),
            origin: .init(spans: spans, expansions: expansions, recipeID: "operator:" + id), fontScope: .roman,
            operatorIntent: .init(definitionID: id)))
        try input.bindNamedOperator(node: owner, commandID: command.id, starID: star?.id)
        restore(p); m.finishNode(owner)
    }

    private func restore(_ p: CompatibilityParser) {
        if ownsAlphabet { p.alphabet = outer; ownsAlphabet = false }
        if ownsNameBody { p.operatorNameBodyDepth -= 1; ownsNameBody = false }
    }
    func unwind(_ m: TeXParseMachine, error: inout any Error) { restore(m.parser) }
}

final class TeXMacroFontFrame: TeXParseFrame {
    let command: TextMacroParserCursor.Token
    let font: FontCommandDeclaration
    let depth: Int
    private var waiting = false
    private var outer: MathAlphabet?
    private var ownsAlphabet = false

    init(command: TextMacroParserCursor.Token, font: FontCommandDeclaration, depth: Int) {
        self.command = command; self.font = font; self.depth = depth
    }

    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let input = p.activeMacroCursor else { throw ContractError.invalid("Missing live macro font cursor") }
        if !waiting {
            guard font.argumentKind == .scanned else { throw ContractError.invalid("Unsupported font argument form") }
            outer = p.alphabet; p.alphabet = font.alphabet; ownsAlphabet = true; waiting = true
            try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1))
            return
        }
        let body = try m.takeNode()
        let commandSpans = p.macroPilotSpans(command.location)
        let bodySpans = p.builder.nodes[Int(body.rawValue)].origin.spans
        guard !commandSpans.isEmpty, commandSpans.count <= p.request.budgets.tokens,
              bodySpans.count <= p.request.budgets.tokens - commandSpans.count else {
            throw ContractError.limitExceeded("macro font provenance")
        }
        try input.chargeRetainedSpans(commandSpans.count + bodySpans.count)
        let override = font.alphabet == .boldSymbol ? p.binrelClass(body) : nil
        let node = try p.builder.append(.row([body]),
            origin: .init(spans: commandSpans + bodySpans, recipeID: "macro-font:" + font.spelling),
            fontScope: font.alphabet, atomClassOverride: override)
        try input.bindStructure(node: node, commandID: command.id)
        restore(p); m.finishNode(node)
    }

    private func restore(_ parser: CompatibilityParser) {
        if ownsAlphabet { parser.alphabet = outer; ownsAlphabet = false }
    }

    func unwind(_ m: TeXParseMachine, error: inout any Error) { restore(m.parser) }
}

final class TeXFontFrame: TeXParseFrame {
    let command: FontCommandDeclaration
    let token: TeXToken
    let depth: Int
    let primitive: Bool
    private var waiting = false
    private var outer: MathAlphabet?
    private var ownsAlphabet = false
    init(command: FontCommandDeclaration, token: TeXToken, depth: Int, primitive: Bool) {
        self.command = command; self.token = token; self.depth = depth; self.primitive = primitive
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if !waiting {
            guard !primitive || command.allowedInPrimitiveArgument else {
                throw p.failure(.invalidSyntax, "Function " + command.spelling + " requires braces as a primitive/script argument")
            }
            p.cursor += 1; outer = p.alphabet; p.alphabet = command.alphabet; ownsAlphabet = true; waiting = true
            switch command.argumentKind {
            case .scanned: try m.descend(self, TeXScannedBodyFrame(optional: false, depth: depth + 1))
            case .remainder: try m.descend(self, TeXSequenceFrame(depth: depth + 1, breakOnInfix: p.compatibilityStretchContext))
            }
            return
        }
        let body: NodeID, end: Int, override: AtomClass?
        switch command.argumentKind {
        case .scanned:
            let argument = try m.takeBody()
            let parsed = p.builder.nodes[Int(argument.body.rawValue)]
            let retainsGroup: Bool
            if case .row = parsed.kind { retainsGroup = true } else { retainsGroup = false }
            override = command.alphabet == .boldSymbol ? p.binrelClass(argument.body) : nil
            if command.alphabet == .boldSymbol || retainsGroup {
                body = try p.append(.group(argument.body), argument.range, recipe: "font-argument-group")
            } else { body = argument.body }
            end = argument.range.upperBound
        case .remainder:
            body = try m.takeNode(); end = p.span(of: body).end; override = nil
        }
        let result = try p.builder.append(.row([body]), origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<end)],
            recipeID: "font:" + command.spelling), fontScope: command.alphabet, atomClassOverride: override)
        restore(p); m.finishNode(result)
    }
    private func restore(_ p: CompatibilityParser) { if ownsAlphabet { p.alphabet = outer; ownsAlphabet = false } }
    func unwind(_ m: TeXParseMachine, error: inout any Error) { restore(m.parser) }
}

final class TeXStyleFrame: TeXParseFrame {
    let command: MathStyleCommandDeclaration
    let token: TeXToken
    let depth: Int
    let primitive: Bool
    private var waiting = false
    init(command: MathStyleCommandDeclaration, token: TeXToken, depth: Int, primitive: Bool) {
        self.command = command; self.token = token; self.depth = depth; self.primitive = primitive
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if !waiting {
            guard !primitive else { throw p.failure(.invalidSyntax, "Style switch requires braces as a primitive/script argument") }
            p.cursor += 1; waiting = true
            try m.descend(self, TeXSequenceFrame(depth: depth + 1, breakOnInfix: p.compatibilityStretchContext)); return
        }
        let body = try m.takeNode()
        m.finishNode(try p.builder.append(.row([body]), origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<max(token.range.upperBound, p.span(of: body).end))],
            recipeID: "style:" + command.spelling), mathStyle: command.style))
    }
}

final class TeXStandardCommandFrame: TeXParseFrame {
    let command: CommandDeclaration
    let token: TeXToken
    let spelling: String
    let depth: Int
    let primitive: Bool
    private var phase = 0
    private var numerator: NodeID?
    private var index: NodeID?
    init(command: CommandDeclaration, token: TeXToken, spelling: String, depth: Int, primitive: Bool) {
        self.command = command; self.token = token; self.spelling = spelling; self.depth = depth; self.primitive = primitive
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if phase == 0 {
            if primitive && (spelling == "\\sqrt" || spelling == "\\sum") {
                throw p.failure(.invalidSyntax, "Function " + spelling + " requires braces as a primitive/script argument")
            }
            p.cursor += 1
            switch (spelling, command.recipe, command.requiredMathArguments, command.optionalMathArguments) {
            case ("\\frac", .fraction, 2, 0):
                phase = 1; try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return
            case ("\\sqrt", .radical, 1, 1):
                p.skipSpaces()
                if p.cursor < p.limit, p.text(at: p.cursor) == "[" {
                    phase = 3; try m.descend(self, TeXScannedGroupFrame(optional: true, depth: depth + 1)); return
                }
                try radicalBody(m); return
            case ("\\sum", .largeOperator, 0, 0):
                m.finishNode(try p.declaredSum(token: token, spelling: spelling, featureID: command.featureID)); return
            default: throw TeXFailure(code: .unsupportedFeature, message: "Command recipe/arguments not implemented", range: token.range)
            }
        }
        if phase == 1 {
            numerator = try m.takeNode(); phase = 2
            try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return
        }
        if phase == 2 {
            guard let numerator else { throw ContractError.invalid("Missing fraction numerator continuation") }
            m.finishNode(try p.appendOrdinaryFraction(numerator: numerator, denominator: m.takeNode(), start: token.range.lowerBound, featureID: command.featureID)); return
        }
        if phase == 3 { index = try m.takeNode(); try radicalBody(m); return }
        m.finishNode(try p.appendParsedRadical(body: m.takeNode(), index: index, start: token.range.lowerBound, featureID: command.featureID))
    }
    private func radicalBody(_ m: TeXParseMachine) throws {
        m.parser.skipSpaces(); phase = 4
        if index == nil { try m.descend(self, TeXGroupFrame(depth: depth + 1, asPrimitiveArgument: true)) }
        else { try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)) }
    }
}

/// Finite scanned-braced structure arguments in the same parse trampoline.
/// The selected source intentionally rejects unbraced and indexed forms.
final class TeXMacroStructureFrame: TeXParseFrame {
    let command: TextMacroParserCursor.Token
    let depth: Int
    private var children: [NodeID] = []
    private var waiting = false
    private var indexChecked = false
    private var hasIndex = false
    init(command: TextMacroParserCursor.Token, depth: Int) { self.command = command; self.depth = depth }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let input = p.activeMacroCursor, p.macroStructuresEnabled else { throw ContractError.invalid("Missing selected macro structure input") }
        if waiting {
            let child = try m.takeNode()
            try input.chargeRetainedSpans(1)
            children.append(child); waiting = false
        }
        if p.macroExtendedStructuresEnabled {
            if !indexChecked {
                while let space = try input.peekRaw(), space.spelling == " " { try input.consumeRawSpace() }
                indexChecked = true
                if command.spelling == "\\sqrt", let next = try input.peekRaw(), next.spelling == "[" {
                    hasIndex = true; waiting = true
                    try m.descend(self, TeXScannedGroupFrame(optional: true, depth: depth + 1))
                    return
                }
            }
            let required = command.spelling == "\\sqrt" && !hasIndex ? 1 : 2
            if children.count == required {
                m.finishNode(try p.appendMacroPilotStructure(command: command, children: children, input: input)); return
            }
            while let space = try input.peekRaw(), space.spelling == " " { try input.consumeRawSpace() }
            guard try input.peekRaw() != nil else { throw try p.macroPilotFailure("Missing structure argument", input: input, code: .invalidSyntax) }
            waiting = true
            if command.spelling == "\\sqrt" && !hasIndex {
                try m.descend(self, TeXGroupFrame(depth: depth + 1, asPrimitiveArgument: true))
            } else { try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)) }
            return
        }
        let required = command.spelling == "\\frac" ? 2 : 1
        if children.count == required {
            m.finishNode(try p.appendMacroPilotStructure(command: command, children: children, input: input))
            return
        }
        while let space = try input.peek(), space.spelling == " " { _ = try input.consume() }
        guard let next = try input.peek() else { throw try p.macroPilotFailure("Missing structure argument", input: input, code: .invalidSyntax) }
        guard next.spelling == "{" else { throw try p.macroPilotFailure("Only braced, unindexed macro structure arguments are selected", input: input) }
        waiting = true
        try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1))
    }
}
