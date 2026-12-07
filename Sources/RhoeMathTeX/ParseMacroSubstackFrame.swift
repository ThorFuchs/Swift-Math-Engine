import RhoeMathModel

/// The built-in substack owns its actual scanned argument and reuses the
/// shared one-column subarray notation and physical table layout.
final class TeXMacroSubstackFrame: TeXParseFrame {
    private let command: TextMacroParserCursor.Token
    private let depth: Int
    private var argument: TextMacroParserCursor.ArgumentOrigin?
    private var waiting = false
    private var ownsMatrix = false
    private var afterBreak = false
    private var rows: [[NodeID]] = []
    private var separators: [UInt32] = []
    private var rowDistances: [TableRowDistance] = []
    private var distanceIDs: [[UInt32]] = []
    private var horizontalRules: [TableRule] = []
    private var horizontalRuleIDs: [UInt32] = []
    private var spans: [SourceSpan] = []

    init(command: TextMacroParserCursor.Token, depth: Int) {
        self.command = command; self.depth = depth
    }

    func step(_ machine: TeXParseMachine) throws {
        let parser = machine.parser
        guard let input = parser.activeMacroCursor else { throw ContractError.invalid("Missing substack cursor") }
        if argument == nil {
            // The pinned built-in expands through these environment controls.
            // A caller redefinition needs actual dynamic expansion, not this
            // direct authenticated lowering.
            for helper in ["\\begin", "\\end"] where try input.hasAuthoredDefinition(helper) {
                throw try parser.macroPilotFailure("Redefined substack environment helper requires dynamic expansion", input: input, code: .unsupportedFeature)
            }
            try input.chargePinnedMacroExpansion()
            let arg = try input.openScannedArgument()
            argument = arg
            spans = parser.macroPilotSpans(command.location) + arg.outerBraces.flatMap(parser.macroPilotSpans)
                + (arg.singleLocation.map(parser.macroPilotSpans) ?? [])
            guard !spans.isEmpty, spans.count <= parser.request.budgets.tokens else { throw ContractError.limitExceeded("Substack provenance") }
            try input.chargeRetainedSpans(spans.count)
            if arg.braceTokenIDs.count == 2 { try input.enterScope(openingTokenID: arg.braceTokenIDs[0]) }
            else { try input.enterScope() }
            try input.enterScope()
            try input.installTableNamespace(beginID: command.id)
            parser.macroMatrixStack.append(input.argumentDepth); ownsMatrix = true
        }
        if waiting {
            let cell = try machine.takeNode()
            let empty: Bool
            if case .row(let children) = parser.builder.nodes[Int(cell.rawValue)].kind { empty = children.isEmpty }
            else { empty = false }
            let atEnd = input.isAtArgumentEnd
            let boundary = atEnd ? nil : try input.consume()
            if let boundary, !["\\\\", "\\cr"].contains(boundary.spelling) {
                throw try parser.macroPilotFailure("Substack permits one column and row separators", input: input, code: .invalidSyntax)
            }
            if empty && atEnd && (rows.isEmpty || afterBreak) {
                guard Int(cell.rawValue) == parser.builder.nodes.count - 1 else { throw ContractError.invalid("Substack empty cell is not transient") }
                try parser.builder.discardAppendedNodes(from: Int(cell.rawValue))
            } else {
                guard rows.count < TableContract.maximumRows else { throw ContractError.limitExceeded("Substack rows") }
                let cellSpans = parser.builder.nodes[Int(cell.rawValue)].origin.spans
                guard cellSpans.count <= parser.request.budgets.tokens - spans.count else { throw ContractError.limitExceeded("Substack provenance") }
                try input.chargeRetainedSpans(cellSpans.count); spans += cellSpans
                rows.append([cell])
            }
            try input.leaveScope(); waiting = false
            if let boundary {
                let actual = parser.macroPilotSpans(boundary.location)
                guard actual.count <= parser.request.budgets.tokens - spans.count else { throw ContractError.limitExceeded("Substack provenance") }
                try input.chargeRetainedSpans(actual.count + 1); spans += actual; separators.append(boundary.id)
                afterBreak = true
                if boundary.spelling == "\\\\", let raw = try input.peekRaw(), raw.spelling != " ",
                   let next = try input.peek(), next.spelling == "[" {
                    guard let opening = try input.consume() else { throw ContractError.invalid("Missing substack row-distance opening") }
                    var ids = [boundary.id, opening.id], value = ""
                    var originSpans = actual + parser.macroPilotSpans(opening.location)
                    while let token = try input.peek(), token.spelling != "]" {
                        guard ids.count < parser.request.budgets.tokens, let consumed = try input.consume(),
                              consumed.spelling.utf8.count <= parser.request.budgets.tokens - value.utf8.count else {
                            throw ContractError.limitExceeded("Substack row-distance tokens")
                        }
                        let source = parser.macroPilotSpans(consumed.location)
                        guard source.count <= parser.request.budgets.tokens - originSpans.count else { throw ContractError.limitExceeded("Substack row-distance provenance") }
                        value += consumed.spelling; ids.append(consumed.id); originSpans += source
                    }
                    guard ids.count < parser.request.budgets.tokens, let closing = try input.consume(), closing.spelling == "]" else {
                        throw try parser.macroPilotFailure("Unterminated substack row distance", input: input, code: .invalidSyntax)
                    }
                    let closingSpans = parser.macroPilotSpans(closing.location)
                    guard closingSpans.count <= parser.request.budgets.tokens - originSpans.count else { throw ContractError.limitExceeded("Substack row-distance provenance") }
                    ids.append(closing.id); originSpans += closingSpans
                    guard let first = originSpans.first else { throw ContractError.invalid("Substack row distance has no source") }
                    let parsed = try FeatureSizeSyntax.parse(value, range: first.start..<first.end)
                    guard let unit = TableLengthUnit(rawValue: parsed.value.unit.rawValue),
                          abs(parsed.value.value) <= AuthoringContract.maximumLengthMagnitude else { throw ContractError.limitExceeded("Substack row-distance magnitude") }
                    try input.chargeRetainedSpans(originSpans.count + ids.count)
                    rowDistances.append(.init(row: rows.count - 1, length: .init(value: parsed.value.value, unit: unit),
                        origin: .init(spans: originSpans, recipeID: "W14.authoring.row-distance.v1")))
                    distanceIDs.append(ids)
                    let extra = Array(originSpans.dropFirst(actual.count))
                    guard extra.count <= parser.request.budgets.tokens - spans.count else { throw ContractError.limitExceeded("Substack provenance") }
                    try input.chargeRetainedSpans(extra.count); spans += extra
                }
            } else {
                try finish(machine, parser: parser, input: input)
                return
            }
        }
        while let next = try input.peek() {
            if next.spelling == " " { _ = try input.consume(); continue }
            guard ["\\hline", "\\hdashline"].contains(next.spelling) else { break }
            guard let rule = try input.consume(), horizontalRules.count < min(AuthoringContract.maximumRuleRecords, parser.request.budgets.tokens),
                  horizontalRules.reversed().prefix(while: { $0.boundary == rows.count }).count < AuthoringContract.maximumRulesPerBoundary else {
                throw ContractError.limitExceeded("Substack horizontal rules")
            }
            let origins = parser.macroPilotSpans(rule.location)
            guard origins.count <= parser.request.budgets.tokens - spans.count else { throw ContractError.limitExceeded("Substack provenance") }
            try input.chargeRetainedSpans(origins.count + 1); spans += origins
            horizontalRules.append(.init(boundary: rows.count, style: rule.spelling == "\\hline" ? .solid : .dashed,
                                         origin: .init(spans: origins, recipeID: "W14.authoring.horizontal-rule.v1")))
            horizontalRuleIDs.append(rule.id)
        }
        if input.hasCachedLookahead { try input.releaseLookaheadForScope() }
        try input.enterScope(); waiting = true
        try machine.descend(self, TeXSequenceFrame(depth: depth + 1))
    }

    private func finish(_ machine: TeXParseMachine, parser: CompatibilityParser, input: TextMacroParserCursor) throws {
        guard let argument, input.isAtArgumentEnd else { throw ContractError.invalid("Substack lost its argument boundary") }
        let markers = argument.braceTokenIDs.isEmpty ? argument.singleTokenID.map { [$0] } ?? [] : argument.braceTokenIDs
        guard !markers.isEmpty else { throw ContractError.invalid("Substack has no actual argument tokens") }
        let authoring = rowDistances.isEmpty && horizontalRules.isEmpty ? nil : TableAuthoringIntent(rowDistances: rowDistances, horizontalRules: horizontalRules)
        let intent = TableIntent(environment: .subarray, columnAlignments: rows.isEmpty ? [] : [.center], authoring: authoring)
        try TableContract.validate(rows: rows, intent: intent, budgets: parser.request.budgets)
        let node = try parser.builder.append(.table(rows: rows, intent: intent),
            origin: .init(spans: spans, recipeID: AuthoringContract.substackRecipeID))
        try input.bindSubstack(node: node, commandID: command.id, argumentIDs: markers, separatorIDs: separators)
        if !horizontalRules.isEmpty { try input.bindTableRules(node: node, tokenIDs: horizontalRuleIDs, boundaries: horizontalRules.map(\.boundary)) }
        for (distance, ids) in zip(rowDistances, distanceIDs) { try input.bindTableDistance(node: node, row: distance.row, tokenIDs: ids) }
        try input.leaveScope()
        parser.macroMatrixStack.removeLast(); ownsMatrix = false
        try input.closeArgument()
        if argument.braceTokenIDs.count == 2 { try input.leaveScope(closingTokenID: argument.braceTokenIDs[1]) }
        else { try input.leaveScope() }
        machine.finishNode(node)
    }

    func unwind(_ machine: TeXParseMachine, error: inout any Error) {
        if ownsMatrix { machine.parser.macroMatrixStack.removeLast(); ownsMatrix = false }
    }
}
