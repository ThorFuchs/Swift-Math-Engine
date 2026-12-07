import RhoeMathModel

/// The pinned box functions take color arguments followed by a text-mode hbox.
final class TeXMacroColorBoxFrame: TeXParseFrame {
    let command: TextMacroParserCursor.Token
    let depth: Int
    let outerStyle: TextStyleIntent
    let textMode: Bool
    private var started = false
    private var background: MacroFractionArgument?
    private var border: MacroFractionArgument?
    private var fill: DisplayColor?
    private var stroke: DisplayColor?
    init(command: TextMacroParserCursor.Token, depth: Int, outerStyle: TextStyleIntent, textMode: Bool) {
        self.command = command; self.depth = depth; self.outerStyle = outerStyle; self.textMode = textMode
    }
    func step(_ machine: TeXParseMachine) throws {
        let p = machine.parser
        try p.checkDepth(depth)
        guard let input = p.activeMacroCursor else { throw ContractError.invalid("Missing color-box cursor") }
        if !started {
            started = true
            if command.spelling == "\\fbox" {
                fill = DisplayColor.parse("transparent")
                try machine.descend(self, TeXMacroAuthoredTextFrame(box: command, depth: depth + 1, outerStyle: outerStyle))
                return
            }
            if command.spelling == "\\fcolorbox" {
                let value = try p.scanMacroFractionArgument(input, textMode: textMode)
                guard let color = DisplayColor.parse(value.text) else { throw try p.macroPilotFailure("Invalid or unsupported border color", input: input, code: DisplayColor.isValidSyntax(value.text) ? .unsupportedFeature : .invalidSyntax) }
                border = value; stroke = color
            }
            let value = try p.scanMacroFractionArgument(input, textMode: textMode)
            guard let color = DisplayColor.parse(value.text) else { throw try p.macroPilotFailure("Invalid or unsupported background color", input: input, code: DisplayColor.isValidSyntax(value.text) ? .unsupportedFeature : .invalidSyntax) }
            background = value; fill = color
            try machine.descend(self, TeXMacroAuthoredTextFrame(box: command, depth: depth + 1, outerStyle: outerStyle))
            return
        }
        guard let fill, background != nil || command.spelling == "\\fbox" else { throw ContractError.invalid("Missing box background") }
        let body = try machine.takeNode()
        let spans = p.macroPilotSpans(command.location) + (border?.spans ?? []) + (background?.spans ?? []) + p.builder.nodes[Int(body.rawValue)].origin.spans
        guard spans.count <= p.request.budgets.tokens else { throw ContractError.limitExceeded("color-box provenance") }
        try input.chargeRetainedSpans(spans.count)
        let intent = PresentationIntent(command: command.spelling, specification: background?.text ?? "transparent", color: fill,
            commandTokenID: command.id, argumentTokenIDs: background?.ids ?? [], borderSpecification: border?.text,
            borderColor: stroke, borderArgumentTokenIDs: border?.ids ?? [])
        let node = try p.builder.append(.row([body]), origin: .init(spans: spans, recipeID: "macro-color-box"), presentationIntent: intent)
        try input.bindStructure(node: node, commandID: command.id)
        machine.finishNode(node)
    }
}
