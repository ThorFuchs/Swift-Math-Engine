import RhoeMathModel

/// The selected enclosures use an actual math argument, or a text argument for
/// strikeout in text mode. Both remain ordinary authenticated notation children.
final class TeXMacroEnclosureFrame: TeXParseFrame {
    let command: TextMacroParserCursor.Token
    let depth: Int
    let textStyle: TextStyleIntent?
    private var waiting = false
    init(command: TextMacroParserCursor.Token, depth: Int, textStyle: TextStyleIntent?) {
        self.command = command; self.depth = depth; self.textStyle = textStyle
    }
    func step(_ machine: TeXParseMachine) throws {
        let parser = machine.parser
        guard let input = parser.activeMacroCursor else { throw ContractError.invalid("Missing enclosure cursor") }
        if !waiting {
            waiting = true
            if textStyle != nil || command.spelling == "\\angl" {
                try machine.descend(self, TeXMacroAuthoredTextFrame(box: command, depth: depth + 1, outerStyle: textStyle ?? .init()))
            } else {
                // A reference math argument is a primitive group: eligible
                // unbraced functions consume their own arguments, while the
                // enclosing expression retains following tokens and scripts.
                try machine.descend(self, TeXGroupFrame(depth: depth + 1, asPrimitiveArgument: true))
            }
            return
        }
        let body = try machine.takeNode()
        let spans = parser.macroPilotSpans(command.location) + parser.builder.nodes[Int(body.rawValue)].origin.spans
        guard !spans.isEmpty, spans.count <= parser.request.budgets.tokens else { throw ContractError.limitExceeded("Enclosure provenance") }
        try input.chargeRetainedSpans(spans.count)
        guard let clear = DisplayColor.parse("transparent") else { throw ContractError.invalid("Missing transparent color") }
        let intent = PresentationIntent(command: command.spelling, specification: "transparent", color: clear,
                                        commandTokenID: command.id, argumentTokenIDs: [])
        let node = try parser.builder.append(.row([body]), origin: .init(spans: spans, recipeID: "macro-enclosure"), presentationIntent: intent)
        try input.bindStructure(node: node, commandID: command.id)
        machine.finishNode(node)
    }
}
