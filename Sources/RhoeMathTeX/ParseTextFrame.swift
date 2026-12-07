import RhoeMathModel

/// Braced text on the live macro cursor. Earlier selections keep their authored
/// restrictions; newer selections admit generated owners, styled text,
/// nested mathematical transitions and authenticated accent groups.
final class TeXMacroAuthoredTextFrame: TeXParseFrame {
    let command: TextMacroParserCursor.Token
    let depth: Int
    let outerStyle: TextStyleIntent
    private var argument: TextMacroParserCursor.ArgumentOrigin?
    private var children: [NodeID] = []
    private var awaitingChild = false
    private var accentGroup = false
    private var plainGroup = false
    private var boxScope = false
    private var colors: [(command: TextMacroParserCursor.Token, argument: MacroFractionArgument, color: DisplayColor, start: Int)] = []
    private var pendingMath: (opening: TextMacroParserCursor.Token, closing: String, delimiter: TextNodeIntent.Delimiter, outerAlphabet: MathAlphabet?)?
    init(command: TextMacroParserCursor.Token, depth: Int, outerStyle: TextStyleIntent = .init()) {
        self.command = command; self.depth = depth; self.outerStyle = outerStyle
    }
    init(box: TextMacroParserCursor.Token, depth: Int, outerStyle: TextStyleIntent) {
        self.command = box; self.depth = depth; self.outerStyle = outerStyle; self.boxScope = true
    }
    init(box: TextMacroParserCursor.Token, depth: Int, outerStyle: TextStyleIntent, origin: TextMacroParserCursor.ArgumentOrigin) {
        self.command = box; self.depth = depth; self.outerStyle = outerStyle; self.boxScope = true; self.argument = origin
    }
    init(accent: TextMacroParserCursor.Token, depth: Int, outerStyle: TextStyleIntent,
         origin: TextMacroParserCursor.ArgumentOrigin, children: [NodeID] = []) {
        self.command = accent; self.depth = depth; self.outerStyle = outerStyle
        self.argument = origin; self.children = children; self.accentGroup = true
    }
    init(group: TextMacroParserCursor.Token, depth: Int, outerStyle: TextStyleIntent,
         origin: TextMacroParserCursor.ArgumentOrigin) {
        self.command = group; self.depth = depth; self.outerStyle = outerStyle
        self.argument = origin; self.plainGroup = true
    }
    private var effectiveStyle: TextStyleIntent {
        TextStyleCommand(rawValue: command.spelling).map { outerStyle.applying($0) } ?? outerStyle
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        try p.checkDepth(depth)
        guard let input = p.activeMacroCursor else { throw ContractError.invalid("Missing live macro text cursor") }
        if argument == nil {
            if p.compilerRevision != MacroCompilationContract.sharedV6CompilerProducer && p.compilerRevision != MacroCompilationContract.sharedV7CompilerProducer && p.compilerRevision != MacroCompilationContract.sharedV8CompilerProducer && (p.compilerRevision != MacroCompilationContract.sharedV9CompilerProducer && (p.compilerRevision != MacroCompilationContract.sharedV10CompilerProducer && (p.compilerRevision != MacroCompilationContract.sharedV11CompilerProducer && (p.compilerRevision != MacroCompilationContract.sharedV12CompilerProducer && (p.compilerRevision != MacroCompilationContract.sharedV13CompilerProducer && (p.compilerRevision != MacroCompilationContract.sharedV14CompilerProducer && p.compilerRevision != MacroCompilationContract.sharedV15CompilerProducer)))))) {
                guard case .authored = command.location else { throw ContractError.invalid("Generated text command is outside the authored pilot") }
            }
            let origin = try input.openScannedArgument()
            guard (origin.braceTokenIDs.count == 2 && origin.outerBraces.count == 2) || (boxScope && origin.singleTokenID != nil) else {
                throw ContractError.invalid("Text pilot requires an actual argument")
            }
            if p.compilerRevision != MacroCompilationContract.sharedV6CompilerProducer && p.compilerRevision != MacroCompilationContract.sharedV7CompilerProducer && p.compilerRevision != MacroCompilationContract.sharedV8CompilerProducer && (p.compilerRevision != MacroCompilationContract.sharedV9CompilerProducer && (p.compilerRevision != MacroCompilationContract.sharedV10CompilerProducer && (p.compilerRevision != MacroCompilationContract.sharedV11CompilerProducer && (p.compilerRevision != MacroCompilationContract.sharedV12CompilerProducer && (p.compilerRevision != MacroCompilationContract.sharedV13CompilerProducer && (p.compilerRevision != MacroCompilationContract.sharedV14CompilerProducer && p.compilerRevision != MacroCompilationContract.sharedV15CompilerProducer)))))) {
                guard case .authored = origin.outerBraces[0], case .authored = origin.outerBraces[1] else {
                    throw ContractError.invalid("Text pilot requires actual authored braces")
                }
            }
            if origin.braceTokenIDs.count == 2 { try input.enterScope(openingTokenID: origin.braceTokenIDs[0]) }
            else { try input.enterScope() }
            argument = origin
        }
        if awaitingChild {
            children.append(try m.takeNode()); awaitingChild = false
        }
        if let pending = pendingMath {
            let body = try m.takeNode()
            p.alphabet = pending.outerAlphabet
            guard let closing = try input.consume(), closing.spelling == pending.closing else {
                throw try p.macroPilotFailure("Mismatched text math delimiter", input: input, code: .invalidSyntax)
            }
            let spans = p.macroPilotSpans(pending.opening.location) + p.builder.nodes[Int(body.rawValue)].origin.spans + p.macroPilotSpans(closing.location)
            guard !spans.isEmpty, spans.count <= p.request.budgets.tokens, children.count < p.request.budgets.nodes else {
                throw ContractError.limitExceeded("text math provenance")
            }
            try input.chargeRetainedSpans(spans.count)
            let node = try p.builder.append(.row([body]), origin: .init(spans: spans, recipeID: "macro-text-math-transition"),
                mathStyle: .text, textIntent: .macroMathTransition(delimiter: pending.delimiter, openingID: pending.opening.id,
                                                                  closingID: closing.id, contributors: spans))
            try input.bindTextMathTransition(node: node, openingID: pending.opening.id, closingID: closing.id)
            children.append(node); pendingMath = nil
        }
        while let raw = try (input.hasCachedLookahead ? input.peekText() : input.peekRaw()) {
            // The current selection expands the shared builtins with text
            // semantics; older selections retain their original boundary.
            let token: TextMacroParserCursor.Token
            if p.compilerRevision == MacroCompilationContract.sharedV5CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV6CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV7CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV8CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV9CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV10CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV11CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV12CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer)))))) {
                guard let expanded = try input.peekText() else { break }
                if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                   ["\\let", "\\futurelet", "\\global"].contains(expanded.spelling) {
                    try input.executeAliasAssignment(); continue
                }
                if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                   ["\\def", "\\gdef", "\\edef", "\\xdef", "\\newcommand", "\\renewcommand", "\\providecommand"].contains(expanded.spelling) {
                    try input.executeDefinition(expandedControls: p.macroExpandedDefinitionsEnabled, textMode: true)
                    continue
                }
                if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer, expanded.spelling == "\\sout" {
                    guard let actual = try input.consume() else { throw ContractError.invalid("Missing strikeout command") }
                    awaitingChild = true
                    try m.descend(self, TeXMacroEnclosureFrame(command: actual, depth: depth + 1, textStyle: effectiveStyle))
                    return
                }
                if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer, ["\\colorbox", "\\fcolorbox", "\\fbox"].contains(expanded.spelling) {
                    guard let actual = try input.consume() else { throw ContractError.invalid("Missing text color box") }
                    awaitingChild = true
                    try m.descend(self, TeXMacroColorBoxFrame(command: actual, depth: depth + 1, outerStyle: effectiveStyle, textMode: true))
                    return
                }
                if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer, expanded.spelling == "\\textcolor" {
                    guard let actual = try input.consume() else { throw ContractError.invalid("Missing text color command") }
                    awaitingChild = true
                    try m.descend(self, TeXMacroColorFrame(command: actual, depth: depth + 1, declaration: false, terminator: nil, textStyle: effectiveStyle))
                    return
                }
                if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer, expanded.spelling == "\\color" {
                    guard let actual = try input.consume() else { throw ContractError.invalid("Missing text color declaration") }
                    let arg = try p.scanMacroFractionArgument(input, textMode: true)
                    guard let color = DisplayColor.parse(arg.text) else { throw try p.macroPilotFailure("Invalid or unsupported color specification", input: input,
                    code: DisplayColor.isValidSyntax(arg.text) ? .unsupportedFeature : .invalidSyntax) }
                    try input.setCurrentColor(commandID: actual.id, argumentIDs: arg.ids, specification: arg.text, color: color)
                    colors.append((actual, arg, color, children.count))
                    continue
                }
                if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                   expanded.spelling == "$" || expanded.spelling == "\\(" {
                    guard let opening = try input.consume(), opening.id == expanded.id else { throw ContractError.invalid("Missing text math opening") }
                    let delimiter: TextNodeIntent.Delimiter = opening.spelling == "$" ? .dollar : .parentheses
                    let closing = delimiter == .dollar ? "$" : "\\)"
                    pendingMath = (opening, closing, delimiter, p.alphabet)
                    p.alphabet = nil
                    try m.descend(self, TeXSequenceFrame(depth: depth + 1, macroTerminator: closing))
                    return
                }
                if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer, expanded.spelling == "{" {
                    let origin = try input.openScannedArgument()
                    guard origin.braceTokenIDs.count == 2 else { throw ContractError.invalid("Missing text group braces") }
                    try input.enterScope(openingTokenID: origin.braceTokenIDs[0])
                    awaitingChild = true
                    try m.descend(self, TeXMacroAuthoredTextFrame(group: expanded, depth: depth + 1, outerStyle: effectiveStyle, origin: origin))
                    return
                }
                if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                   let accent = TextAccentCommand(rawValue: expanded.spelling) {
                    guard let accentToken = try input.consume(), accentToken.id == expanded.id else { throw ContractError.invalid("Unsupported text accent") }
                    if let primitive = try input.peekText(), TextStyleCommand(rawValue: primitive.spelling) != nil {
                        guard let actual = try input.consume(), actual.id == primitive.id else { throw ContractError.invalid("Missing primitive text argument") }
                        awaitingChild = true
                        try m.descend(self, TeXMacroTextAccentPrimitiveFrame(accent: accentToken, bodyCommand: actual, depth: depth + 1, style: effectiveStyle))
                        return
                    }
                    let origin = try input.openScannedArgument()
                    if origin.braceTokenIDs.count == 2 { try input.enterScope(openingTokenID: origin.braceTokenIDs[0]) }
                    if origin.braceTokenIDs.count == 2, origin.tokenCount != 1 {
                        awaitingChild = true
                        try m.descend(self, TeXMacroAuthoredTextFrame(accent: accentToken, depth: depth + 1, outerStyle: effectiveStyle, origin: origin))
                        return
                    }
                    guard let base = try input.peekText() else { throw ContractError.invalid("Text accent requires one base") }
                    if origin.braceTokenIDs.count == 2,
                       (TextStyleCommand(rawValue: base.spelling) != nil || TextAccentCommand(rawValue: base.spelling) != nil ||
                        ["{", "$", "\\(", "\\color", "\\textcolor", "\\colorbox", "\\fcolorbox", "\\fbox", "\\sout"].contains(base.spelling)) {
                        awaitingChild = true
                        try m.descend(self, TeXMacroAuthoredTextFrame(accent: accentToken, depth: depth + 1, outerStyle: effectiveStyle, origin: origin))
                        return
                    }
                    guard let consumed = try input.consume(), consumed.id == base.id,
                          children.count < p.request.budgets.nodes else { throw ContractError.invalid("Text accent requires one base") }
                    if origin.braceTokenIDs.count == 2, try input.peekText() != nil {
                        let first = try p.appendMacroPilotTextLeaf(token: consumed, input: input)
                        awaitingChild = true
                        try m.descend(self, TeXMacroAuthoredTextFrame(accent: accentToken, depth: depth + 1, outerStyle: effectiveStyle, origin: origin, children: [first]))
                        return
                    }
                    let node = try p.appendMacroPilotAccent(command: accentToken, base: consumed, accent: accent, input: input)
                    guard input.isAtArgumentEnd else { throw ContractError.invalid("Text accent argument boundary is invalid") }
                    try input.closeArgument()
                    if origin.braceTokenIDs.count == 2 { try input.leaveScope(closingTokenID: origin.braceTokenIDs[1]) }
                    children.append(node)
                    continue
                }
                if (p.compilerRevision == MacroCompilationContract.sharedV6CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV7CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV8CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV9CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV10CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV11CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV12CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer))))))),
                   let style = TextStyleCommand(rawValue: expanded.spelling) {
                    guard let actual = try input.consume(), actual.id == expanded.id,
                          children.count < p.request.budgets.nodes else {
                        throw ContractError.invalid("Missing nested text command")
                    }
                    awaitingChild = true
                    try m.descend(self, TeXMacroAuthoredTextFrame(command: actual, depth: depth + 1, outerStyle: effectiveStyle))
                    return
                }
                guard !expanded.spelling.hasPrefix("\\") ||
                        (p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer && TextControlLiteral.resolve(expanded.spelling) != nil) else {
                    throw ContractError.invalid("Text control is outside the selected user-macro slice")
                }
                token = expanded
            } else {
                guard case .authored = raw.location, !raw.spelling.hasPrefix("\\") else {
                    throw ContractError.invalid("Text controls and generated leaves are outside the authored pilot")
                }
                guard let authored = try input.peek(), authored.id == raw.id else {
                    throw ContractError.invalid("Text cursor changed after raw lookahead")
                }
                token = authored
            }
            guard let actual = try input.consume(), actual.id == token.id else { throw ContractError.invalid("Text cursor changed after lookahead") }
            guard children.count < p.request.budgets.nodes else { throw ContractError.limitExceeded("text nodes") }
            if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
               ["-", "`", "'"].contains(actual.spelling) {
                var tokens = [actual]
                if let next = try input.peekText(), next.spelling == actual.spelling,
                   let consumed = try input.consume() {
                    tokens.append(consumed)
                    if actual.spelling == "-", let third = try input.peekText(), third.spelling == "-",
                       let consumedThird = try input.consume() { tokens.append(consumedThird) }
                }
                if TextControlLiteral.ligature(tokens.map(\.spelling).joined()) != nil {
                    children.append(try p.appendMacroPilotLigature(tokens: tokens, input: input))
                    continue
                }
            }
            children.append(try p.appendMacroPilotTextLeaf(token: actual, input: input))
        }
        guard let origin = argument, input.isAtArgumentEnd else { throw ContractError.invalid("Text argument did not finish at its boundary") }
        for entry in colors.reversed() {
            let body = try p.appendMacroPilotRow(Array(children[entry.start...]), input: input)
            let spans = p.macroPilotSpans(entry.command.location) + entry.argument.spans + p.builder.nodes[Int(body.rawValue)].origin.spans
            guard spans.count <= p.request.budgets.tokens else { throw ContractError.limitExceeded("text color provenance") }
            try input.chargeRetainedSpans(spans.count)
            let intent = PresentationIntent(command: entry.command.spelling, specification: entry.argument.text, color: entry.color,
                                            commandTokenID: entry.command.id, argumentTokenIDs: entry.argument.ids)
            let node = try p.builder.append(.row([body]), origin: .init(spans: spans, recipeID: "macro-color"), presentationIntent: intent)
            try input.bindStructure(node: node, commandID: entry.command.id)
            children.replaceSubrange(entry.start..., with: [node])
        }
        try input.closeArgument()
        if origin.braceTokenIDs.count == 2 { try input.leaveScope(closingTokenID: origin.braceTokenIDs[1]) }
        else { try input.leaveScope() }
        if boxScope {
            m.finishNode(try p.appendMacroBoxTextScope(command: command, origin: origin, children: children, input: input, style: outerStyle))
        } else if plainGroup {
            m.finishNode(try p.appendMacroPilotTextGroup(origin: origin, children: children, input: input))
        } else if accentGroup {
            m.finishNode(try p.appendMacroPilotTextAccentScope(command: command, origin: origin, children: children, input: input, style: outerStyle))
        } else {
            m.finishNode(try p.appendMacroPilotTextScope(command: command, origin: origin, children: children, input: input, outerStyle: outerStyle))
        }
    }
    func unwind(_ m: TeXParseMachine, error: inout any Error) {
        if let pendingMath { m.parser.alphabet = pendingMath.outerAlphabet }
    }
}

/// An unbraced primitive text-style function supplies one authenticated accent body.
final class TeXMacroTextAccentPrimitiveFrame: TeXParseFrame {
    let accent, bodyCommand: TextMacroParserCursor.Token
    let depth: Int
    let style: TextStyleIntent
    private var awaitingBody = false
    init(accent: TextMacroParserCursor.Token, bodyCommand: TextMacroParserCursor.Token, depth: Int, style: TextStyleIntent) {
        self.accent = accent; self.bodyCommand = bodyCommand; self.depth = depth; self.style = style
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let input = p.activeMacroCursor else { throw ContractError.invalid("Missing macro text cursor") }
        if !awaitingBody {
            try p.checkDepth(depth); awaitingBody = true
            try m.descend(self, TeXMacroAuthoredTextFrame(command: bodyCommand, depth: depth + 1, outerStyle: style))
            return
        }
        let body = try m.takeNode()
        m.finishNode(try p.appendMacroPilotAccentPrimitive(command: accent, body: body, input: input, style: style))
    }
    func unwind(_ m: TeXParseMachine, error: inout any Error) {}
}

/// A bounded text-construction slice in the existing flat parse machine.
/// It retains actual owners and embedded math children; it does not choose
/// fonts or claim the full pinned text grammar.
final class TeXTextFrame: TeXParseFrame {
    private enum Pending {
        case nested
        case math(open: Range<Int>, close: Range<Int>, outerLimit: Int, after: Int, delimiter: TextNodeIntent.Delimiter)
    }
    let command: TextStyleCommand
    let outerStyle: TextStyleIntent
    let depth: Int
    private var window: TeXArgumentWindow?
    private var commandRange: Range<Int>?
    private var pending: Pending?
    private var children: [NodeID] = []

    init(command: TextStyleCommand, outerStyle: TextStyleIntent, depth: Int) {
        self.command = command; self.outerStyle = outerStyle; self.depth = depth
    }

    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        let source = p.request.sources.primary
        let style = outerStyle.applying(command)
        if window == nil {
            try p.checkDepth(depth)
            guard p.cursor < p.limit else { throw p.failure(.invalidSyntax, "Missing text command") }
            commandRange = p.tokens[p.cursor].spellingRange
            p.cursor += 1
            window = try p.prepareArgumentWindow(optional: false, depth: depth + 1)
        }
        if let pending {
            let child = try m.takeNode()
            switch pending {
            case .nested:
                try add(child, parser: p)
            case .math(let open, let close, let outerLimit, let after, let delimiter):
                p.limit = outerLimit; p.cursor = after
                let origin = try NotationOrigin(spans: [source.span(open.lowerBound..<close.upperBound)], recipeID: "text-math-transition")
                let transition = try p.builder.append(.row([child]), origin: origin, mathStyle: .text,
                    textIntent: .mathTransition(delimiter: delimiter, opening: source.span(open), closing: source.span(close)))
                try add(transition, parser: p)
            }
            self.pending = nil
        }
        while p.cursor < p.limit {
            let index = p.cursor, token = p.tokens[index], spelling = p.text(at: index)
            if (source.profile == .katex0191TextV3 || source.profile == .katex0191TextV4), let accent = TextAccentCommand(rawValue: spelling) {
                let commandRange = token.spellingRange
                p.cursor += 1
                let argument = try p.prepareArgumentWindow(optional: false, depth: depth + 1)
                guard p.cursor + 1 == p.limit else {
                    throw p.failure(.unsupportedFeature, "Text accent candidate requires one literal ASCII letter")
                }
                let baseToken = p.tokens[p.cursor], baseText = p.text(at: p.cursor)
                guard baseText.unicodeScalars.count == 1, baseText.unicodeScalars.allSatisfy({
                    (65...90).contains($0.value) || (97...122).contains($0.value)
                }) else { throw p.failure(.unsupportedFeature, "Text accent candidate requires one literal ASCII letter") }
                let baseSpan = try source.span(baseToken.spellingRange)
                let leaf = try p.builder.append(.atom(text: baseText, role: .text, atomClass: .ordinary, variant: .normal),
                    origin: .init(spans: [baseSpan], recipeID: "text-accent-base"),
                    textIntent: .leaf(kind: .ordinary, authoredSpan: baseSpan, logicalText: baseText))
                p.limit = argument.outerLimit; p.cursor = argument.after
                let commandSpan = try source.span(commandRange), argumentSpan = try source.span(argument.range)
                let origin = try NotationOrigin(spans: [source.span(commandRange.lowerBound..<argument.range.upperBound)], recipeID: "text-accent-owner")
                let owner = try p.builder.append(.group(leaf), origin: origin,
                    textIntent: .accent(command: accent, commandSpan: commandSpan, argumentSpan: argumentSpan))
                try add(owner, parser: p)
                continue
            }
            if let nested = TextStyleCommand(rawValue: spelling) {
                pending = .nested
                try m.descend(self, TeXTextFrame(command: nested, outerStyle: style, depth: depth + 1))
                return
            }
            if spelling == "$" || spelling == "\\(" {
                let endSpelling = spelling == "$" ? "$" : "\\)"
                var end = index + 1, nesting = 0
                while end < p.limit {
                    let next = p.text(at: end)
                    if nesting == 0 && next == endSpelling { break }
                    if next == "{" { nesting += 1; try p.checkDepth(depth + nesting) }
                    if next == "}" { nesting -= 1; guard nesting >= 0 else { throw p.failure(.invalidSyntax, "Unexpected closing brace in text math") } }
                    end += 1
                }
                guard end < p.limit else { throw p.failure(.invalidSyntax, "Missing closing text math delimiter") }
                let close = p.tokens[end].spellingRange, outerLimit = p.limit
                pending = .math(open: token.spellingRange, close: close, outerLimit: outerLimit,
                                after: end + 1, delimiter: spelling == "$" ? .dollar : .parentheses)
                p.cursor = index + 1; p.limit = end
                try m.descend(self, TeXSequenceFrame(depth: depth + 1))
                return
            }
            let logical: String, kind: TextNodeIntent.LeafKind
            if token.isSpace || spelling == "\\ " || spelling == "\\space" || spelling == "\\nobreakspace" {
                logical = "\u{00a0}"; kind = .space
            } else if ["\\%", "\\$", "\\{", "\\}", "\\_", "\\#", "\\&"].contains(spelling) {
                logical = String(spelling.dropFirst()); kind = .ordinary
            } else {
                let safeASCII = spelling.unicodeScalars.count == 1 && spelling.unicodeScalars.allSatisfy {
                    (48...57).contains($0.value) || (65...90).contains($0.value) || (97...122).contains($0.value)
                        || [33,40,41,43,44,45,46,47,58,59,61,63,91,93].contains($0.value)
                }
                let pairedDash = spelling == "-" && index + 1 < p.limit && p.text(at: index + 1) == "-"
                let selectedUnicode = ((source.profile == .katex0191TextV2 || source.profile == .katex0191TextV3 || source.profile == .katex0191TextV4) && spelling == "£") || (source.profile == .katex0191TextV4 && ["é", "ü", "α"].contains(spelling))
                guard (safeASCII && !pairedDash) || selectedUnicode else {
                    throw p.failure(.unsupportedFeature, "Text token is outside the bounded text selection")
                }
                logical = spelling; kind = .ordinary
            }
            let span = try source.span(token.spellingRange)
            p.cursor += 1
            let leaf = try p.builder.append(.atom(text: logical, role: .text, atomClass: .ordinary, variant: .normal),
                origin: .init(spans: [span], recipeID: "text-leaf"),
                textIntent: .leaf(kind: kind, authoredSpan: span, logicalText: logical))
            try add(leaf, parser: p)
        }
        guard let window, let commandRange else { throw ContractError.invalid("Missing text owner window") }
        p.limit = window.outerLimit; p.cursor = window.after
        let commandSpan = try source.span(commandRange), argumentSpan = try source.span(window.range)
        let origin = try NotationOrigin(spans: [source.span(commandRange.lowerBound..<window.range.upperBound)], recipeID: "text-owner")
        let owner = try p.builder.append(.row(children), origin: origin,
            textIntent: .scope(command: command, commandSpan: commandSpan, argumentSpan: argumentSpan, effectiveStyle: style))
        m.finishNode(owner)
    }

    private func add(_ child: NodeID, parser: CompatibilityParser) throws {
        guard children.count < parser.request.budgets.nodes else { throw ContractError.limitExceeded("nodes") }
        children.append(child)
    }

    func unwind(_ m: TeXParseMachine, error: inout any Error) {
        if let window { m.parser.limit = window.outerLimit }
    }
}
