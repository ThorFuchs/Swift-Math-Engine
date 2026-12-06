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
            value += next.spelling; ids.append(token.id); spans.append(contentsOf: macroPilotSpans(token.location))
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

final class TeXMacroGeneralFractionFrame: TeXParseFrame {
    let command: TextMacroParserCursor.Token
    let depth: Int
    private var phase = 0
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
            let lhs = try p.scanMacroFractionArgument(input)
            let rhs = try p.scanMacroFractionArgument(input)
            left = try delimiter(lhs.text, cls: .open, parser: p)
            right = try delimiter(rhs.text, cls: .close, parser: p)
            let size = try p.scanMacroFractionSize(input)
            if !size.blank {
                thickness = .explicit(size.value)
                thicknessOrigin = .init(spans: size.argument.spans)
            }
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
            metadata = [lhs, rhs, size.argument, styleArgument]
            phase = 1; try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return
        }
        if phase == 1 {
            numerator = try m.takeNode(); phase = 2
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
            metadataTokenIDs: metadata.map(\.ids))
        let intent = GeneralizedFractionIntent(command: .genfrac, style: style, thickness: thickness,
            thicknessOrigin: thicknessOrigin, leftDelimiterID: left, rightDelimiterID: right, macroProvenance: provenance)
        m.finishNode(try p.appendMacroPilotGeneralFraction(command: command, numerator: numerator, denominator: denominator,
                                                         intent: intent, metadata: metadata, input: input))
    }

    private func delimiter(_ text: String, cls: AtomClass, parser: CompatibilityParser) throws -> String? {
        if text.isEmpty { return nil }
        guard let symbol = parser.registry.symbol(for: text) else {
            throw ContractError.invalid("Generalized fraction delimiter is outside the selected symbol inventory")
        }
        guard symbol.atomClass == cls else { return nil }
        let selected = Set(parser.registry.manifest.operatorDelimiter?.delimiterIDs ?? [])
        guard let result = OperatorDelimiterContract.delimiters.first(where: { selected.contains($0.id) && $0.input == text }) else {
            throw ContractError.invalid("Generalized fraction delimiter is outside the selected delimiter inventory")
        }
        return result.id
    }
}
