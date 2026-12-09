// Explicit pinned fence/operator continuations. MIT attribution: TeXLexer.swift.
import SwiftMathModel
import SwiftMathCatalog

final class TeXDelimiterFrame: TeXParseFrame {
    let depth: Int
    let primitive: Bool
    private var start = 0
    private var owner: NodeID?
    private var left: NodeID?
    private var ownsFence = false
    init(depth: Int, primitive: Bool) { self.depth = depth; self.primitive = primitive }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let owner, let left else {
            let command = p.text(at: p.cursor); start = p.currentRange.lowerBound
            let fixed = p.registry.fixedDelimiterCommand(for: command)
            guard !primitive else { throw p.failure(.invalidSyntax, "Delimiter function requires braces as a primitive/script argument") }
            if command == "\\right" { throw p.failure(.invalidSyntax, "Right delimiter outside its fence") }
            p.cursor += 1
            if let fixed {
                let (definition, range) = try p.delimiterArgument(normalize: true, depth: depth + 1)
                m.finishNode(try p.delimiterAtom(definition, start..<range.upperBound, side: .fixed, atomClass: fixed.atomClass,
                    size: .fixed(command: command, size: fixed.size))); return
            }
            if command == "\\middle" {
                let (definition, range) = try p.delimiterArgument(normalize: false, depth: depth + 1)
                guard let fence = p.fences.last else { throw p.failure(.invalidSyntax, "Middle delimiter outside its fence") }
                m.finishNode(try p.delimiterAtom(definition, start..<range.upperBound, side: .middle, atomClass: .relation,
                    size: .automatic(fence: fence.id, participatesInSizing: false))); return
            }
            let owner = try p.builder.reserve(origin: .init(spans: [p.request.sources.primary.span(start..<start)]))
            let (definition, range) = try p.delimiterArgument(normalize: false, depth: depth + 1)
            self.left = try p.delimiterAtom(definition, start..<range.upperBound, side: .left, atomClass: .open,
                size: .automatic(fence: owner, participatesInSizing: true))
            self.owner = owner; p.fences.append(.init(id: owner, limit: p.limit)); ownsFence = true
            try m.descend(self, TeXSequenceFrame(depth: depth + 1)); return
        }
        let body = try m.takeNode()
        guard p.cursor < p.limit, p.text(at: p.cursor) == "\\right" else { throw p.failure(.invalidSyntax, "Missing right delimiter for left fence") }
        let rightStart = p.currentRange.lowerBound; p.cursor += 1
        let (definition, range) = try p.delimiterArgument(normalize: false, depth: depth + 1)
        let right = try p.delimiterAtom(definition, rightStart..<range.upperBound, side: .right, atomClass: .close,
            size: .automatic(fence: owner, participatesInSizing: true))
        try p.exposeMiddles(body, owner: owner)
        try p.builder.replace(.init(id: owner, kind: .row([left, body, right]),
            origin: .init(spans: [p.request.sources.primary.span(start..<range.upperBound)], recipeID: "left-right"),
            fenceIntent: .init(left: left, body: body, right: right)))
        restore(p); m.finishNode(owner)
    }
    private func restore(_ p: CompatibilityParser) { if ownsFence { p.fences.removeLast(); ownsFence = false } }
    func unwind(_ m: TeXParseMachine, error: inout any Error) { restore(m.parser) }
}

final class TeXOperatorFrame: TeXParseFrame {
    let depth: Int
    let primitive: Bool
    private var phase = 0
    private var token: TeXToken?
    private var definition: OperatorDefinition?
    private var owner: NodeID?
    private var expansions: [ExpansionOrigin] = []
    private var outer: MathAlphabet?
    private var ownsAlphabet = false
    private var ownsNameBody = false
    init(depth: Int, primitive: Bool) { self.depth = depth; self.primitive = primitive }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if phase == 0 {
            let spelling = p.text(at: p.cursor), token = p.tokens[p.cursor]; self.token = token
            if spelling == "\\," {
                try p.chargeOperatorWork(steps: 1, definition: nil); p.cursor += 1
                m.finishNode(try p.builder.append(.row([]), origin: .init(spans: [p.request.sources.primary.span(token.spellingRange)], recipeID: "pinned-thin3mu"), glueIntent: .thin)); return
            }
            if spelling == "\\limits" || spelling == "\\nolimits" { throw p.failure(.invalidSyntax, "Limit controls require a preceding operator") }
            guard var definition = p.registry.operatorDefinition(for: spelling) else { throw ContractError.invalid("Missing dispatched operator definition") }
            guard !primitive || definition.allowedInPrimitiveArgument else { throw p.failure(.invalidSyntax, "Function " + spelling + " requires braces as a primitive/script argument") }
            p.cursor += 1
            if definition.expansion != nil { m.finishNode(try p.compoundOperator(definition, token: token)); return }
            self.definition = definition
            switch definition.kind {
            case .symbol, .builtInName:
                m.finishNode(try p.builder.append(.largeOperator(symbolID: definition.id, text: definition.logicalText, limits: definition.defaultLimits ? .display : .never),
                    origin: .init(spans: [p.request.sources.primary.span(token.spellingRange)], recipeID: "operator:" + definition.id), operatorIntent: .init(definitionID: definition.id))); return
            case .mathopBody:
                phase = 1; try m.descend(self, TeXGroupFrame(depth: depth + 1, asPrimitiveArgument: true)); return
            case .operatorNameBody:
                if spelling == "\\operatorname" {
                    let builtin = try OperatorBuiltinDefinition(macroName: spelling)
                    try p.chargeOperatorWork(steps: 1 + builtin.helpers.count, definition: builtin)
                    expansions = [.init(macroName: spelling, invocation: try p.request.sources.primary.span(token.spellingRange), definition: nil, operatorDefinition: builtin)]
                    p.skipSpaces()
                    if p.cursor < p.limit, p.text(at: p.cursor) == "*" {
                        guard let star = p.registry.operatorDefinition(for: "\\operatorname*") else { throw p.failure(.unsupportedFeature, "Starred operator name is outside this selection") }
                        definition = star; p.cursor += 1
                    }
                }
                self.definition = definition
                owner = try p.builder.reserve(origin: .init(spans: [p.request.sources.primary.span(token.spellingRange)]))
                p.operatorNameBodyDepth += 1; ownsNameBody = true
                outer = p.alphabet; p.alphabet = .roman; ownsAlphabet = true; phase = 2
                try m.descend(self, TeXScannedBodyFrame(optional: false, depth: depth + 1)); return
            }
        }
        guard let token, let definition else { throw ContractError.invalid("Missing operator continuation declaration") }
        if phase == 1 {
            let body = try m.takeNode()
            m.finishNode(try p.builder.append(.row([body]), origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<p.span(of: body).end)], recipeID: "operator:" + definition.id), operatorIntent: .init(definitionID: definition.id))); return
        }
        guard let owner else { throw ContractError.invalid("Missing operator-name continuation owner") }
        let argument = try m.takeBody()
        try p.normalizeNameLeaves(argument.body, owner: owner)
        try p.builder.replace(.init(id: owner, kind: .row([argument.body]),
            origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<argument.range.upperBound)], expansions: expansions, recipeID: "operator:" + definition.id),
            fontScope: .roman, operatorIntent: .init(definitionID: definition.id)))
        restore(p); m.finishNode(owner)
    }
    private func restore(_ p: CompatibilityParser) {
        if ownsAlphabet { p.alphabet = outer; ownsAlphabet = false }
        if ownsNameBody { p.operatorNameBodyDepth -= 1; ownsNameBody = false }
    }
    func unwind(_ m: TeXParseMachine, error: inout any Error) { restore(m.parser) }
}
