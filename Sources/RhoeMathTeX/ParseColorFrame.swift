import RhoeMathModel

/// Color arguments use the existing bounded live macro cursor and scanned body.
final class TeXMacroColorFrame: TeXParseFrame {
    let command: TextMacroParserCursor.Token
    let depth: Int
    let declaration: Bool
    let terminator: String?
    let textStyle: TextStyleIntent?
    private var immediateBody: NodeID?
    private var argument: MacroFractionArgument?
    private var color: DisplayColor?
    private var bodyFrame: TeXMacroTransparentColorBody?

    init(command: TextMacroParserCursor.Token, depth: Int, declaration: Bool, terminator: String?, textStyle: TextStyleIntent? = nil) {
        self.command = command; self.depth = depth; self.declaration = declaration; self.terminator = terminator; self.textStyle = textStyle
    }
    func step(_ machine: TeXParseMachine) throws {
        let parser = machine.parser
        try parser.checkDepth(depth)
        guard let input = parser.activeMacroCursor else { throw ContractError.invalid("Missing live color cursor") }
        if argument == nil {
            let arg = try parser.scanMacroFractionArgument(input, textMode: textStyle != nil)
            guard let selected = DisplayColor.parse(arg.text) else {
                throw try parser.macroPilotFailure("Invalid or unsupported color specification", input: input,
                    code: DisplayColor.isValidSyntax(arg.text) ? .unsupportedFeature : .invalidSyntax)
            }
            argument = arg; color = selected
            if declaration {
                try machine.descend(self, TeXSequenceFrame(depth: depth + 1, breakOnInfix: true, macroTerminator: terminator))
            } else if let textStyle {
                guard let next = try input.peekText() else { throw try parser.macroPilotFailure("Missing text color body", input: input, code: .invalidSyntax) }
                if next.spelling == "{" {
                    let origin = try input.openScannedArgument()
                    guard origin.braceTokenIDs.count == 2 else { throw ContractError.invalid("Missing text color body braces") }
                    try input.enterScope(openingTokenID: origin.braceTokenIDs[0])
                    try machine.descend(self, TeXMacroAuthoredTextFrame(group: next, depth: depth + 1, outerStyle: textStyle, origin: origin))
                } else if TextStyleCommand(rawValue: next.spelling) != nil {
                    guard let command = try input.consume() else { throw ContractError.invalid("Missing text color style") }
                    try machine.descend(self, TeXMacroAuthoredTextFrame(command: command, depth: depth + 1, outerStyle: textStyle))
                } else {
                    guard !next.spelling.hasPrefix("\\") || TextControlLiteral.resolve(next.spelling) != nil,
                          let token = try input.consume() else { throw ContractError.invalid("Unsupported text color body") }
                    immediateBody = try parser.appendMacroPilotTextLeaf(token: token, input: input)
                    try machine.push(self)
                }
            } else {
                let frame = TeXMacroTransparentColorBody(depth: depth + 1)
                bodyFrame = frame
                try machine.descend(self, frame)
            }
            return
        }
        let body: NodeID
        if let immediateBody { body = immediateBody } else { body = try machine.takeNode() }
        if declaration, try input.peek()?.spelling == "\\right" {
            throw try parser.macroPilotFailure("A color declaration reaching a right delimiter is not yet selected", input: input, code: .unsupportedFeature)
        }
        guard let argument, let color else { throw ContractError.invalid("Missing scanned color") }
        let braces = bodyFrame?.origin?.braceTokenIDs ?? []
        let prefix = bodyFrame?.origin?.outerBraces.prefix(1).flatMap(parser.macroPilotSpans) ?? []
        let suffix = bodyFrame?.origin?.outerBraces.dropFirst().flatMap(parser.macroPilotSpans) ?? []
        let spans = parser.macroPilotSpans(command.location) + argument.spans + prefix + parser.builder.nodes[Int(body.rawValue)].origin.spans + suffix
        guard !spans.isEmpty, spans.count <= parser.request.budgets.tokens else { throw ContractError.limitExceeded("color provenance") }
        try input.chargeRetainedSpans(spans.count)
        let intent = PresentationIntent(command: command.spelling, specification: argument.text, color: color,
                                        commandTokenID: command.id, argumentTokenIDs: argument.ids, bodyBraceTokenIDs: braces)
        let node = try parser.builder.append(.row([body]), origin: .init(spans: spans, recipeID: "macro-color"), presentationIntent: intent)
        try input.bindStructure(node: node, commandID: command.id)
        machine.finishNode(node)
    }
}

/// Parses the actual scanned group while retaining a transparent math-list body.
final class TeXMacroTransparentColorBody: TeXParseFrame {
    let depth: Int
    private(set) var origin: TextMacroParserCursor.ArgumentOrigin?
    init(depth: Int) { self.depth = depth }
    func step(_ machine: TeXParseMachine) throws {
        let parser = machine.parser
        guard let input = parser.activeMacroCursor else { throw ContractError.invalid("Missing color body cursor") }
        if origin == nil {
            let arg = try input.openScannedArgument()
            if arg.braceTokenIDs.count == 2 { try input.enterScope(openingTokenID: arg.braceTokenIDs[0]) }
            else { try input.enterScope() }
            origin = arg
            try machine.descend(self, TeXSequenceFrame(depth: depth + 1))
            return
        }
        guard let origin, input.isAtArgumentEnd else { throw ContractError.invalid("Color body crossed its argument") }
        let body = try machine.takeNode()
        try input.closeArgument()
        if origin.braceTokenIDs.count == 2 { try input.leaveScope(closingTokenID: origin.braceTokenIDs[1]) }
        else { try input.leaveScope() }
        machine.finishNode(body)
    }
}
