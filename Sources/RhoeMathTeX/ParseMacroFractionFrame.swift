import RhoeMathModel
import RhoeMathCatalog

/// A metadata argument is retained as its actual token identities and source
/// contributors; macro expansion may make those contributors non-contiguous.
struct MacroFractionArgument {
    let text: String
    let ids: [UInt32]
    let spans: [SourceSpan]
}

extension CompatibilityParser {
    func scanMacroFractionArgument(_ input: TextMacroParserCursor, textMode: Bool = false) throws -> MacroFractionArgument {
        if !input.hasCachedLookahead {
            while let token = try input.peekRaw(), token.spelling == " " { try input.consumeRawSpace() }
        }
        let origin = try input.openScannedArgument()
        if origin.braceTokenIDs.count == 2 { try input.enterScope(openingTokenID: origin.braceTokenIDs[0]) }
        else { try input.enterScope() }
        var ids: [UInt32] = origin.braceTokenIDs.prefix(1).map { $0 }
        var spans = origin.outerBraces.prefix(1).flatMap(macroPilotSpans)
        var value = ""
        while let next = try (textMode ? input.peekText() : input.peek()) {
            guard ids.count < request.budgets.tokens, let token = try input.consume() else {
                throw ContractError.limitExceeded("macro fraction metadata")
            }
            value += next.spelling
            ids.append(token.id); spans.append(contentsOf: macroPilotSpans(token.location))
            guard value.utf8.count <= request.budgets.tokens, spans.count <= request.budgets.tokens else {
                throw ContractError.limitExceeded("macro fraction metadata")
            }
        }
        guard input.isAtArgumentEnd else { throw ContractError.invalid("Fraction metadata crossed its argument boundary") }
        try input.closeArgument()
        if origin.braceTokenIDs.count == 2 {
            try input.leaveScope(closingTokenID: origin.braceTokenIDs[1])
            ids.append(origin.braceTokenIDs[1]); spans.append(contentsOf: macroPilotSpans(origin.outerBraces[1]))
        } else { try input.leaveScope() }
        try input.chargeRetainedSpans(spans.count)
        return .init(text: value, ids: ids, spans: spans)
    }

    func scanMacroFractionSize(_ input: TextMacroParserCursor) throws -> (argument: MacroFractionArgument, value: FeatureLength, blank: Bool) {
        while let token = try input.peekRaw(), token.spelling == " " { try input.consumeRawSpace() }
        let argument: MacroFractionArgument
        if try input.peekRaw()?.spelling == "{" {
            argument = try scanMacroFractionArgument(input)
        } else {
            var value = "", ids: [UInt32] = [], spans: [SourceSpan] = []
            var state = FeatureSizeSyntax.PrefixState.start
            while let next = try input.peek(), let newState = FeatureSizeSyntax.appending(next.spelling, to: state) {
                guard ids.count < request.budgets.tokens, let token = try input.consume() else {
                    throw ContractError.limitExceeded("macro fraction size")
                }
                state = newState; value += token.spelling; ids.append(token.id); spans += macroPilotSpans(token.location)
            }
            guard !ids.isEmpty, spans.count <= request.budgets.tokens else {
                throw try macroPilotFailure("Invalid fraction dimension", input: input, code: .invalidSyntax)
            }
            try input.chargeRetainedSpans(spans.count)
            argument = .init(text: value, ids: ids, spans: spans)
        }
        guard let span = argument.spans.first else { throw ContractError.invalid("Fraction size has no original source") }
        let parsed = try FeatureSizeSyntax.parse(argument.text, range: span.start..<span.end)
        return (argument, parsed.value, parsed.isBlank)
    }
}

/// Parse an actual math argument using the existing live recursive parser.
/// Its nodes remain in the builder until the complete lifecycle is audited.
final class TeXMacroFractionDelimiterFrame: TeXParseFrame {
    let depth: Int
    private var waiting = false
    private var origin: TextMacroParserCursor.ArgumentOrigin?
    private var checkpoint = 0
    private(set) var argument: MacroFractionArgument?
    init(depth: Int) { self.depth = depth }
    func step(_ machine: TeXParseMachine) throws {
        let parser = machine.parser
        guard let input = parser.activeMacroCursor else { throw ContractError.invalid("Missing fraction argument cursor") }
        if !waiting {
            while !input.hasCachedLookahead, let token = try input.peekRaw(), token.spelling == " " { try input.consumeRawSpace() }
            checkpoint = parser.builder.nodes.count
            let (origin, ids, locations) = try input.openTrackedMathArgument()
            if origin.braceTokenIDs.count == 2 { try input.enterScope(openingTokenID: origin.braceTokenIDs[0]) }
            else { try input.enterScope() }
            let spans = locations.flatMap(parser.macroPilotSpans)
            guard !ids.isEmpty, spans.count <= parser.request.budgets.tokens else { throw ContractError.limitExceeded("fraction metadata provenance") }
            try input.chargeRetainedSpans(spans.count)
            self.origin = origin; argument = .init(text: "", ids: ids, spans: spans)
            waiting = true; try machine.descend(self, TeXSequenceFrame(depth: depth + 1)); return
        }
        guard let origin, input.isAtArgumentEnd else { throw ContractError.invalid("Fraction math argument crossed its boundary") }
        let body = try machine.takeNode()
        try input.closeArgument()
        if origin.braceTokenIDs.count == 2 { try input.leaveScope(closingTokenID: origin.braceTokenIDs[1]) }
        else { try input.leaveScope() }
        try parser.recordTransientMathNodes(from: checkpoint)
        machine.finishNode(body)
    }
}

final class TeXMacroGeneralFractionFrame: TeXParseFrame {
    let command: TextMacroParserCursor.Token
    let depth: Int
    private var phase = 0
    private var delimiterFrame: TeXMacroFractionDelimiterFrame?
    private var roots: [NodeID] = []
    private var numerator: NodeID?
    private var metadata: [MacroFractionArgument] = []
    private var left: String?, right: String?
    private var thickness: FractionThickness = .defaultRule
    private var thicknessOrigin: NotationOrigin?
    private var style: FeatureFractionStyle = .inherited

    init(command: TextMacroParserCursor.Token, depth: Int) { self.command = command; self.depth = depth }

    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let input = p.activeMacroCursor else { throw ContractError.invalid("Missing macro fraction cursor") }
        if phase == 0 {
            let frame = TeXMacroFractionDelimiterFrame(depth: depth + 1); delimiterFrame = frame
            phase = 1; try m.descend(self, frame); return
        }
        if phase == 1 || phase == 2 {
            let root = try m.takeNode()
            guard let argument = delimiterFrame?.argument else { throw ContractError.invalid("Missing parsed fraction argument") }
            roots.append(root); metadata.append(argument)
            if phase == 1 {
                let frame = TeXMacroFractionDelimiterFrame(depth: depth + 1); delimiterFrame = frame
                phase = 2; try m.descend(self, frame); return
            }
            left = try p.macroFractionDelimiter(roots[0], cls: .open, input: input)
            right = try p.macroFractionDelimiter(roots[1], cls: .close, input: input)
            let size = try p.scanMacroFractionSize(input)
            if !size.blank { thickness = .explicit(size.value); thicknessOrigin = .init(spans: size.argument.spans) }
            let styleArgument = try p.scanMacroFractionArgument(input, textMode: true)
            guard !styleArgument.text.contains("\\"), !styleArgument.text.hasPrefix("{"),
                  styleArgument.text.unicodeScalars.first.map({ $0.value > 32 && $0.value < 128 }) ?? true else {
                throw ContractError.invalid("Unsupported generalized fraction style argument")
            }
            switch styleArgument.text.unicodeScalars.first?.value {
            case 48: style = .display
            case 49: style = .text
            case 50: style = .script
            case 51: style = .scriptScript
            default: style = .inherited
            }
            metadata += [size.argument, styleArgument]
            phase = 3; try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return
        }
        if phase == 3 {
            numerator = try m.takeNode(); phase = 4
            try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return
        }
        guard let numerator else { throw ContractError.invalid("Missing generalized fraction numerator") }
        let denominator = try m.takeNode()
        let roles: [FractionArgumentRole] = [.leftDelimiter, .rightDelimiter, .thickness, .style]
        var arguments = zip(roles, metadata).map { FractionArgumentSource(role: $0.0, origin: .init(spans: $0.1.spans)) }
        arguments += [.init(role: .numerator, origin: p.builder.nodes[Int(numerator.rawValue)].origin),
                      .init(role: .denominator, origin: p.builder.nodes[Int(denominator.rawValue)].origin)]
        let provenance = MacroFractionSourceProvenance(commandTokenID: command.id,
            commandOrigin: .init(spans: p.macroPilotSpans(command.location)), arguments: arguments,
            metadataTokenIDs: metadata.map(\.ids), parsedDelimiterOrigins: roots.map { p.builder.nodes[Int($0.rawValue)].origin })
        let intent = GeneralizedFractionIntent(command: .genfrac, style: style, thickness: thickness,
            thicknessOrigin: thicknessOrigin, leftDelimiterID: left, rightDelimiterID: right, macroProvenance: provenance)
        let node = try p.appendMacroPilotGeneralFraction(command: command, numerator: numerator, denominator: denominator,
                                                         intent: intent, metadata: metadata, input: input)
        try p.recordFractionDelimiterRoots(owner: node, roots: roots)
        m.finishNode(node)
    }
}
