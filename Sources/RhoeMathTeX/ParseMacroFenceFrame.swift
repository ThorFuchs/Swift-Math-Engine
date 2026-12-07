// Cursor-backed fence prototype. It has no public selection or backend authority.
import RhoeMathModel

final class TeXMacroFixedDelimiterFrame: TeXParseFrame {
    let command: TextMacroParserCursor.Token
    let fixed: FixedDelimiterCommand
    let depth: Int
    init(command: TextMacroParserCursor.Token, fixed: FixedDelimiterCommand, depth: Int) {
        self.command = command; self.fixed = fixed; self.depth = depth
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let input = p.activeMacroCursor, p.macroExpandedStructuralEnabled else {
            throw ContractError.invalid("Missing selected fixed-delimiter cursor")
        }
        try p.checkDepth(depth + 1)
        try input.beginDelimiter(commandID: command.id)
        while let next = try input.peek(), next.spelling == " " { _ = try input.consume() }
        if (p.compilerRevision == MacroCompilationContract.sharedV4CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV5CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV6CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV7CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV8CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV9CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV10CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV11CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV12CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (p.compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer))))))),
           let next = try input.peek(), next.spelling == "{" {
            guard let opening = try input.consume() else { throw ContractError.invalid("Missing grouped delimiter opening") }
            try input.beginGroupedDelimiter(openingID: opening.id)
            try input.enterScope(openingTokenID: opening.id)
            while let space = try input.peek(), space.spelling == " " { _ = try input.consume() }
            guard let next = try input.peek(), let definition = p.registry.delimiterDefinition(for: next.spelling),
                  let token = try input.consume() else {
                throw try p.macroPilotFailure("Invalid grouped fixed delimiter", input: input, code: .invalidSyntax)
            }
            try input.noteGroupedDelimiter(tokenID: token.id)
            while let space = try input.peek(), space.spelling == " " { _ = try input.consume() }
            guard let next = try input.peek(), next.spelling == "}", let closing = try input.consume() else {
                throw try p.macroPilotFailure("Grouped fixed delimiter must contain one delimiter", input: input, code: .invalidSyntax)
            }
            let spans = [command.location, opening.location, token.location, closing.location].flatMap(p.macroPilotSpans)
            guard !spans.isEmpty, spans.count <= p.request.budgets.tokens else { throw ContractError.limitExceeded("grouped delimiter provenance") }
            try input.chargeRetainedSpans(spans.count)
            let node = try p.builder.append(.atom(text: definition.logicalText.isEmpty ? "." : definition.logicalText,
                role: .symbol, atomClass: fixed.atomClass, variant: .normal),
                origin: .init(spans: spans, recipeID: "delimiter:" + definition.id),
                delimiterIntent: .init(definitionID: definition.id, side: .fixed, atomClass: fixed.atomClass,
                    size: .fixed(command: command.spelling, size: fixed.size)))
            try input.bindGroupedDelimiter(node: node, openingID: opening.id, delimiterID: token.id, closingID: closing.id)
            try input.leaveScope(closingTokenID: closing.id)
            m.finishNode(node); return
        }
        guard let next = try input.peek(), let definition = p.registry.delimiterDefinition(for: next.spelling),
              let token = try input.consume() else {
            throw try p.macroPilotFailure("Invalid fixed delimiter token", input: input, code: .invalidSyntax)
        }
        let spans = p.macroPilotSpans(command.location) + p.macroPilotSpans(token.location)
        guard !spans.isEmpty, spans.count <= p.request.budgets.tokens else { throw ContractError.limitExceeded("fixed delimiter provenance") }
        try input.chargeRetainedSpans(spans.count)
        let node = try p.builder.append(.atom(text: definition.logicalText.isEmpty ? "." : definition.logicalText,
            role: .symbol, atomClass: fixed.atomClass, variant: .normal),
            origin: .init(spans: spans, recipeID: "delimiter:" + definition.id),
            delimiterIntent: .init(definitionID: definition.id, side: .fixed, atomClass: fixed.atomClass,
                size: .fixed(command: command.spelling, size: fixed.size)))
        try input.bindDelimiter(node: node, tokenID: token.id)
        m.finishNode(node)
    }
}

final class TeXMacroFenceFrame: TeXParseFrame {
    let command: TextMacroParserCursor.Token
    let depth: Int
    private var owner: NodeID?
    private var left: NodeID?
    private var ownsFence = false

    init(command: TextMacroParserCursor.Token, depth: Int) {
        self.command = command; self.depth = depth
    }

    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let input = p.activeMacroCursor, p.macroFencePilotEnabled else {
            throw ContractError.invalid("Missing selected macro fence cursor")
        }
        if owner == nil {
            if command.spelling == "\\middle" {
                guard let fence = p.macroFenceStack.last else {
                    throw try p.macroPilotFailure("Middle delimiter outside its fence", input: input, code: .invalidSyntax)
                }
                m.finishNode(try delimiter(p, input: input, command: command, side: .middle,
                    atomClass: .relation, owner: fence.owner, participates: false))
                return
            }
            guard command.spelling == "\\left" else { throw ContractError.invalid("Unexpected macro fence command") }
            let spans = p.macroPilotSpans(command.location)
            guard !spans.isEmpty else { throw ContractError.invalid("Missing actual left command origin") }
            try input.chargeRetainedSpans(spans.count)
            let owner = try p.builder.reserve(origin: .init(spans: spans))
            let left = try delimiter(p, input: input, command: command, side: .left,
                atomClass: .open, owner: owner, participates: true)
            self.owner = owner; self.left = left
            p.macroFenceStack.append((owner, input.argumentDepth)); ownsFence = true
            try m.descend(self, TeXSequenceFrame(depth: depth + 1)); return
        }
        guard let owner, let left else { throw ContractError.invalid("Incomplete macro fence continuation") }
        let body = try m.takeNode()
        guard let next = try input.peek(), next.spelling == "\\right", let rightCommand = try input.consume() else {
            throw try p.macroPilotFailure("Missing right delimiter for left fence", input: input, code: .invalidSyntax)
        }
        let right = try delimiter(p, input: input, command: rightCommand, side: .right,
            atomClass: .close, owner: owner, participates: true)
        try p.exposeMiddles(body, owner: owner)
        let parts = [left, body, right]
        var spans: [SourceSpan] = []
        for id in parts {
            let next = p.builder.nodes[Int(id.rawValue)].origin.spans
            guard spans.count <= p.request.budgets.tokens, next.count <= p.request.budgets.tokens - spans.count else {
                throw ContractError.limitExceeded("macro fence provenance")
            }
            spans.append(contentsOf: next)
        }
        try input.chargeRetainedSpans(spans.count)
        try p.builder.replace(.init(id: owner, kind: .row(parts),
            origin: .init(spans: spans, recipeID: "left-right"),
            fenceIntent: .init(left: left, body: body, right: right)))
        try input.bindFence(node: owner, left: left, right: right)
        restore(p); m.finishNode(owner)
    }

    private func delimiter(_ p: CompatibilityParser, input: TextMacroParserCursor,
                           command: TextMacroParserCursor.Token, side: DelimiterSide,
                           atomClass: AtomClass, owner: NodeID, participates: Bool) throws -> NodeID {
        try input.beginDelimiter(commandID: command.id)
        while let next = try input.peek(), next.spelling == " " { _ = try input.consume() }
        guard let next = try input.peek(), let definition = p.registry.delimiterDefinition(for: next.spelling),
              let token = try input.consume() else {
            throw try p.macroPilotFailure("Invalid or missing delimiter token", input: input, code: .invalidSyntax)
        }
        let spans = p.macroPilotSpans(command.location) + p.macroPilotSpans(token.location)
        guard !spans.isEmpty, spans.count <= p.request.budgets.tokens else { throw ContractError.limitExceeded("macro delimiter provenance") }
        try input.chargeRetainedSpans(spans.count)
        let color = side == .right ? try input.currentColorForRightDelimiter() : nil
        let node = try p.builder.append(.atom(text: definition.logicalText.isEmpty ? "." : definition.logicalText,
            role: .symbol, atomClass: atomClass, variant: .normal),
            origin: .init(spans: spans, recipeID: "delimiter:" + definition.id),
            delimiterIntent: .init(definitionID: definition.id, side: side, atomClass: atomClass,
                size: .automatic(fence: owner, participatesInSizing: participates)), presentationIntent: color)
        try input.bindDelimiter(node: node, tokenID: token.id)
        return node
    }

    private func restore(_ p: CompatibilityParser) {
        if ownsFence { p.macroFenceStack.removeLast(); ownsFence = false }
    }
    func unwind(_ m: TeXParseMachine, error: inout any Error) { restore(m.parser) }
}
