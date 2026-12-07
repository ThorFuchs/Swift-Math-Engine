// Cursor-backed, rectangular matrix prototype. No public selection is enabled.
import RhoeMathModel

final class MacroEquationContext {
    struct Manual { var node: NodeID?; let command: TextMacroParserCursor.Token; let star: TextMacroParserCursor.Token?; let argument: TextMacroParserCursor.DeferredArgument; var starID: UInt32? { star?.id } }
    struct Row { var manual: Manual?; var suppressions: [TextMacroParserCursor.Token] = [] }
    let numbered: Bool
    var parsingTag = false
    var current = Row()
    var rows: [Row] = []
    var discardedTrailingRow = false
    init(numbered: Bool) { self.numbered = numbered }
    func finishRow() { rows.append(current); current = Row() }
}

final class TeXMacroMatrixFrame: TeXParseFrame {
    static let historical: Set<TableEnvironment> = [.matrix, .pmatrix, .bmatrix, .Bmatrix, .vmatrix, .Vmatrix, .smallmatrix, .cases, .dcases, .rcases, .drcases, .array, .darray]
    static let currentOnly: Set<TableEnvironment> = [.matrixStar, .pmatrixStar, .bmatrixStar, .BmatrixStar, .vmatrixStar, .VmatrixStar, .aligned, .gathered, .alignedat, .subarray, .alignStar, .gatherStar, .alignatStar, .equationStar, .split]
    static func delimiters(for environment: TableEnvironment) -> (String, String)? {
        switch environment {
        case .pmatrix, .pmatrixStar: ("(", ")")
        case .bmatrix, .bmatrixStar: ("[", "]")
        case .Bmatrix, .BmatrixStar: ("\\{", "\\}")
        case .vmatrix, .vmatrixStar: ("|", "|")
        case .Vmatrix, .VmatrixStar: ("\\Vert", "\\Vert")
        case .cases, .dcases: ("\\{", ".")
        case .rcases, .drcases: (".", "\\}")
        default: nil
        }
    }
    let command: TextMacroParserCursor.Token
    let depth: Int
    private var initialized = false
    private var waiting = false
    private var ownsMatrix = false
    private var ownsCellScope = false
    private var ownsTableScope = false
    private var awaitingEquationTag = false
    private var deferredEnd: (TextMacroParserCursor.Token, [SourceSpan])?
    private var beginNames: [UInt32] = []
    private var beginNameSpan: SourceSpan?
    private var separators: [UInt32] = []
    private var spans: [SourceSpan] = []
    private var rows: [[NodeID]] = []
    private var rowAnchors: [SourceSpan] = []
    private var row: [NodeID] = []
    private var environment: TableEnvironment?
    private var authoredName: String?
    private var equationContext: MacroEquationContext?
    private var preamble: [TableColumnAlignment] = []
    private var preambleIDs: [UInt32] = []
    private var optionIDs: [UInt32] = []
    private var starAlignment: TableColumnAlignment = .center
    private var alignmentPairs: Int?
    private var pairOrigin: NotationOrigin?
    private var verticalRules: [TableRule] = []
    private var horizontalRules: [TableRule] = []
    private var horizontalRuleIDs: [UInt32] = []
    private var afterRowBreak = false
    private var cellStartedAfterRowBreak = false
    private var rowDistances: [TableRowDistance] = []
    private var rowDistanceIDs: [[UInt32]] = []
    private var stretch: TableStretch?

    init(command: TextMacroParserCursor.Token, depth: Int) { self.command = command; self.depth = depth }

    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let input = p.activeMacroCursor, p.macroMatrixPilotEnabled else {
            throw ContractError.invalid("Missing selected macro matrix cursor")
        }
        if !initialized {
            spans = p.macroPilotSpans(command.location)
            guard !spans.isEmpty, spans.count <= p.request.budgets.tokens else {
                throw ContractError.invalid("Matrix command has no bounded source contributors")
            }
            try input.chargeRetainedSpans(spans.count)
            let name = try environmentName(p, input: input)
            let aliases: [String: TableEnvironment] = ["align": .alignStar, "gather": .gatherStar, "alignat": .alignatStar, "equation": .equationStar]
            let alias = p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer ? aliases[name.text] : nil
            guard let environment = p.registry.tableEnvironment(named: name.text) ?? alias,
                  environment == .matrix || (p.macroExpandedStructuralEnabled && (Self.historical.contains(environment)
                    || (p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer && Self.currentOnly.contains(environment)))) else {
                if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer {
                    throw try p.macroPilotFailure("Environment is outside the selected source: " + name.text, input: input, code: .unsupportedFeature)
                }
                throw ContractError.invalid("Matrix environment is outside the selected source")
            }
            if environment.isDisplayEnvironment && p.request.mode != .display {
                throw try p.macroPilotFailure("Display environment requires display mode", input: input, code: .invalidSyntax)
            }
            self.environment = environment; self.authoredName = name.text
            beginNames = name.ids; beginNameSpan = name.tokens.first.flatMap { p.macroPilotSpans($0.location).last }
            try retain(name.spans, p: p, input: input)
            if environment.isArray {
                let argument = try environmentName(p, input: input, maximum: p.request.budgets.tokens,
                    requireBraces: p.compilerRevision != MacroCompilationContract.sharedV15CompilerProducer)
                for token in argument.tokens {
                    switch token.spelling {
                    case "l": preamble.append(.left)
                    case "c": preamble.append(.center)
                    case "r": preamble.append(.right)
                    case " ": break
                    case "|", ":":
                        guard p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer else { throw ContractError.invalid("Array rules are outside this source profile") }
                        guard verticalRules.count < min(AuthoringContract.maximumRuleRecords, p.request.budgets.tokens),
                              verticalRules.reversed().prefix(while: { $0.boundary == preamble.count }).count < AuthoringContract.maximumRulesPerBoundary else {
                            throw ContractError.limitExceeded("Array preamble rules")
                        }
                        let spans = p.macroPilotSpans(token.location)
                        try input.chargeRetainedSpans(spans.count + 1)
                        verticalRules.append(.init(boundary: preamble.count, style: token.spelling == "|" ? .solid : .dashed,
                            origin: .init(spans: spans, recipeID: "W14.authoring.vertical-rule.v1")))
                    default: throw try p.macroPilotFailure("Invalid array preamble", input: input, code: .invalidSyntax)
                    }
                    guard preamble.count <= TableContract.maximumColumns else { throw ContractError.limitExceeded("Array columns") }
                }
                guard !preamble.isEmpty else { throw ContractError.invalid("Array preamble is empty") }
                preambleIDs = argument.ids; try retain(argument.spans, p: p, input: input)
            }
            if environment.isStarred {
                while let token = try input.peek(), token.spelling == " " { _ = try input.consume() }
                if let token = try input.peek(), token.spelling == "[" {
                    guard let opening = try input.consume() else { throw ContractError.invalid("Missing matrix alignment opening") }
                    optionIDs.append(opening.id); try retain(p.macroPilotSpans(opening.location), p: p, input: input)
                    while let space = try input.peek(), space.spelling == " " { guard let t = try input.consume() else { throw ContractError.invalid("Missing alignment space") }; optionIDs.append(t.id); try retain(p.macroPilotSpans(t.location), p: p, input: input) }
                    guard let value = try input.consume(), ["l", "c", "r"].contains(value.spelling) else { throw try p.macroPilotFailure("Matrix alignment must be l, c, or r", input: input, code: .invalidSyntax) }
                    starAlignment = value.spelling == "l" ? .left : value.spelling == "r" ? .right : .center
                    optionIDs.append(value.id); try retain(p.macroPilotSpans(value.location), p: p, input: input)
                    while let space = try input.peek(), space.spelling == " " { guard let t = try input.consume() else { throw ContractError.invalid("Missing alignment space") }; optionIDs.append(t.id); try retain(p.macroPilotSpans(t.location), p: p, input: input) }
                    guard let closing = try input.consume(), closing.spelling == "]" else { throw try p.macroPilotFailure("Missing matrix alignment closing bracket", input: input, code: .invalidSyntax) }
                    optionIDs.append(closing.id); try retain(p.macroPilotSpans(closing.location), p: p, input: input)
                } else if input.hasCachedLookahead { try input.releaseLookaheadForScope() }
            } else if environment == .subarray {
                let argument = try p.scanMacroFractionArgument(input)
                let selected = argument.text.filter { $0 != " " }
                guard ["l", "c"].contains(selected) else {
                    throw try p.macroPilotFailure("Subarray alignment must be l or c", input: input, code: .invalidSyntax)
                }
                starAlignment = selected == "l" ? .left : .center
                optionIDs = argument.ids; try retain(argument.spans, p: p, input: input)
            } else if environment == .alignedat || environment == .alignatStar {
                let argument = try p.scanMacroFractionArgument(input)
                let digits = argument.text.filter { $0 != " " }
                guard !digits.isEmpty, digits.utf8.allSatisfy({ (48...57).contains($0) }) else {
                    throw try p.macroPilotFailure("Alignedat requires a positive decimal pair count", input: input, code: .invalidSyntax)
                }
                guard let count = Int(digits), count <= TableContract.maximumColumns / 2 else { throw ContractError.limitExceeded("Alignedat pair count") }
                guard count > 0 else { throw try p.macroPilotFailure("Alignedat requires a positive pair count", input: input, code: .invalidSyntax) }
                alignmentPairs = count; optionIDs = argument.ids; try retain(argument.spans, p: p, input: input)
                if environment == .alignatStar { pairOrigin = .init(spans: argument.spans) }
            }
            if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer, !environment.isCases, !environment.isSmall,
               let read = try input.readTableStretch(beginID: command.id) {
                let origins = read.tokenLocations.flatMap(p.macroPilotSpans)
                guard !origins.isEmpty else { throw ContractError.invalid("Arraystretch has no source identity") }
                try retain(origins, p: p, input: input)
                stretch = .init(value: read.value, origin: .init(spans: origins, recipeID: "macro-table-stretch"))
            }
            if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer {
                try input.enterScope(); ownsTableScope = true
                try input.installTableNamespace(beginID: command.id)
            }
            if environment.isDisplayEnvironment && environment != .split {
                let context = MacroEquationContext(numbered: alias != nil)
                equationContext = context; p.macroEquationContexts.append(context)
            }
            p.macroMatrixStack.append(input.argumentDepth); ownsMatrix = true; initialized = true
        }
        if awaitingEquationTag {
            let body = try m.takeNode()
            guard let context = equationContext, !context.rows.isEmpty, var manual = context.rows[context.rows.count - 1].manual else {
                throw ContractError.invalid("Missing deferred equation tag owner")
            }
            manual.node = body; context.rows[context.rows.count - 1].manual = manual
            context.parsingTag = false; awaitingEquationTag = false
            try input.leaveScope()
            if let ending = deferredEnd {
                deferredEnd = nil
                try finish(m, parser: p, input: input, boundary: ending.0, boundarySpans: ending.1)
                return
            }
        }
        if waiting {
            let cell = try m.takeNode()
            let empty: Bool
            if case .row(let children) = p.builder.nodes[Int(cell.rawValue)].kind { empty = children.isEmpty } else { empty = false }
            if empty && !p.macroExpandedStructuralEnabled { throw ContractError.invalid("Empty matrix cells are outside the pilot") }
            guard row.count < TableContract.maximumColumns, row.count < p.request.budgets.nodes else {
                throw ContractError.limitExceeded("matrix columns")
            }
            guard let next = try input.peek(), (["&", "\\\\", "\\end"].contains(next.spelling)
                    || (p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer && next.spelling == "\\cr")),
                  let boundary = try input.consume() else {
                throw try p.macroPilotFailure("Missing matrix separator or end", input: input, code: .invalidSyntax)
            }
            let boundarySpans = p.macroPilotSpans(boundary.location)
            guard let actual = boundarySpans.last else { throw ContractError.invalid("Matrix separator has no actual source") }
            let anchor = SourceSpan(source: actual.source, start: actual.start, end: actual.start)
            if empty {
                try p.builder.replace(.init(id: cell, kind: .row([]), origin: .init(spans: [anchor], recipeID: "row")))
            }
            let recordedCell: NodeID
            if environment?.isAlignment == true && !row.count.isMultiple(of: 2) {
                let original = p.builder.nodes[Int(cell.rawValue)].origin
                guard let first = original.spans.first else { throw ContractError.invalid("Aligned cell has no source anchor") }
                let anchor = SourceSpan(source: first.source, start: first.start, end: first.start)
                try input.chargeRetainedSpans(2)
                let empty = try p.builder.append(.row([]), origin: .init(spans: [anchor], recipeID: TableContract.alignmentPrefixRecipeID))
                let ordinary = try p.builder.append(.group(empty), origin: .init(spans: [anchor], recipeID: TableContract.alignmentPrefixRecipeID))
                recordedCell = try p.builder.append(.row([ordinary, cell]), origin: .init(spans: original.spans, recipeID: "table-aligned-cell"))
            } else { recordedCell = cell }
            row.append(recordedCell)
            if boundary.spelling == "\\end", cellStartedAfterRowBreak, row.count == 1, empty,
               let context = equationContext, context.current.manual == nil, !context.current.suppressions.isEmpty {
                guard Int(cell.rawValue) == p.builder.nodes.count - 1 else { throw ContractError.invalid("Trailing empty cell is not transient") }
                try p.builder.discardAppendedNodes(from: Int(cell.rawValue))
                row.removeAll(); context.finishRow(); context.discardedTrailingRow = true
                try input.leaveScope(); ownsCellScope = false; waiting = false
                try retain(boundarySpans, p: p, input: input)
                try finish(m, parser: p, input: input, boundary: boundary, boundarySpans: boundarySpans)
                return
            }
            try retain(p.builder.nodes[Int(recordedCell.rawValue)].origin.spans, p: p, input: input)
            try input.leaveScope(); ownsCellScope = false; waiting = false
            try retain(boundarySpans, p: p, input: input)
            if boundary.spelling == "&" {
                separators.append(boundary.id)
            } else {
                guard rows.count < TableContract.maximumRows else { throw ContractError.limitExceeded("matrix rows") }
                rows.append(row); rowAnchors.append(anchor); row = []
                equationContext?.finishRow()
                if boundary.spelling == "\\\\" || boundary.spelling == "\\cr" {
                    separators.append(boundary.id); afterRowBreak = true
                    if boundary.spelling == "\\\\", p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                       let raw = try input.peekRaw(), raw.spelling != " ", let next = try input.peek(), next.spelling == "[" {
                        guard let opening = try input.consume() else { throw ContractError.invalid("Missing row-distance opening") }
                        var ids = [boundary.id, opening.id], value = ""
                        var spans = p.macroPilotSpans(boundary.location) + p.macroPilotSpans(opening.location)
                        guard spans.count <= p.request.budgets.tokens else { throw ContractError.limitExceeded("Row-distance provenance") }
                        while let token = try input.peek(), token.spelling != "]" {
                            guard ids.count < p.request.budgets.tokens, let actual = try input.consume(),
                                  actual.spelling.utf8.count <= p.request.budgets.tokens - value.utf8.count else { throw ContractError.limitExceeded("Row-distance tokens") }
                            let nextSpans = p.macroPilotSpans(actual.location)
                            guard nextSpans.count <= p.request.budgets.tokens - spans.count else { throw ContractError.limitExceeded("Row-distance provenance") }
                            value += actual.spelling; ids.append(actual.id); spans.append(contentsOf: nextSpans)
                        }
                        guard ids.count < p.request.budgets.tokens else { throw ContractError.limitExceeded("Row-distance tokens") }
                        guard let closing = try input.consume(), closing.spelling == "]" else {
                            throw try p.macroPilotFailure("Unterminated row distance", input: input, code: .invalidSyntax)
                        }
                        let closingSpans = p.macroPilotSpans(closing.location)
                        guard closingSpans.count <= p.request.budgets.tokens - spans.count else { throw ContractError.limitExceeded("Row-distance provenance") }
                        ids.append(closing.id); spans.append(contentsOf: closingSpans)
                        guard let first = spans.first else { throw ContractError.invalid("Row distance has no source") }
                        let parsed = try FeatureSizeSyntax.parse(value, range: first.start..<first.end)
                        guard let unit = TableLengthUnit(rawValue: parsed.value.unit.rawValue),
                              p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer || [.pt, .em, .ex].contains(unit) else {
                            throw try p.macroPilotFailure("Row-distance unit is outside the pt/em/ex selection", input: input, code: .unsupportedFeature)
                        }
                        guard abs(parsed.value.value) <= AuthoringContract.maximumLengthMagnitude else { throw ContractError.limitExceeded("Row-distance magnitude") }
                        try input.chargeRetainedSpans(spans.count + ids.count)
                        rowDistances.append(.init(row: rows.count - 1, length: .init(value: parsed.value.value, unit: unit),
                            origin: .init(spans: spans, recipeID: "W14.authoring.row-distance.v1")))
                        rowDistanceIDs.append(ids); try retain(Array(spans.dropFirst(p.macroPilotSpans(boundary.location).count)), p: p, input: input)
                    }
                }
                else {
                    if let manual = equationContext?.rows.last?.manual {
                        deferredEnd = (boundary, boundarySpans)
                        try beginDeferredTag(manual, machine: m, input: input)
                        return
                    }
                    try finish(m, parser: p, input: input, boundary: boundary, boundarySpans: boundarySpans)
                    return
                }
                if let manual = equationContext?.rows.last?.manual {
                    try beginDeferredTag(manual, machine: m, input: input)
                    return
                }
            }
        }
        if row.isEmpty && p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer {
            while let next = try input.peek() {
                if next.spelling == " " { _ = try input.consume(); continue }
                guard ["\\hline", "\\hdashline"].contains(next.spelling) else { break }
                guard let rule = try input.consume(), horizontalRules.count < min(AuthoringContract.maximumRuleRecords, p.request.budgets.tokens),
                      horizontalRules.reversed().prefix(while: { $0.boundary == rows.count }).count < AuthoringContract.maximumRulesPerBoundary else {
                    throw ContractError.limitExceeded("Table horizontal rules")
                }
                let ruleSpans = p.macroPilotSpans(rule.location)
                try input.chargeRetainedSpans(ruleSpans.count + 1)
                horizontalRules.append(.init(boundary: rows.count, style: rule.spelling == "\\hline" ? .solid : .dashed,
                    origin: .init(spans: ruleSpans, recipeID: "W14.authoring.horizontal-rule.v1")))
                horizontalRuleIDs.append(rule.id); try retain(ruleSpans, p: p, input: input)
            }
            let dropsImplicitEmptyRow = (afterRowBreak && equationContext?.current.manual == nil && equationContext?.numbered != true) || (rows.isEmpty && environment?.isAlignment != true && environment != .gathered && environment?.isDisplayEnvironment != true)
            if dropsImplicitEmptyRow, let next = try input.peek(), next.spelling == "\\end", let ending = try input.consume() {
                let endingSpans = p.macroPilotSpans(ending.location)
                try retain(endingSpans, p: p, input: input)
                try finish(m, parser: p, input: input, boundary: ending, boundarySpans: endingSpans)
                return
            }
            if input.hasCachedLookahead { try input.releaseLookaheadForScope() }
        }
        if row.isEmpty { cellStartedAfterRowBreak = afterRowBreak }
        afterRowBreak = false
        try input.enterScope(); ownsCellScope = true; waiting = true
        try m.descend(self, TeXSequenceFrame(depth: depth + 1))
    }

    private func beginDeferredTag(_ manual: MacroEquationContext.Manual, machine: TeXParseMachine, input: TextMacroParserCursor) throws {
        if input.hasCachedLookahead { try input.releaseLookaheadForScope() }
        try input.enterScope()
        let origin = try input.openDeferredArgument(manual.argument)
        if origin.braceTokenIDs.count == 2 { try input.enterScope(openingTokenID: origin.braceTokenIDs[0]) }
        else { try input.enterScope() }
        equationContext?.parsingTag = true; awaitingEquationTag = true
        try machine.descend(self, TeXMacroAuthoredTextFrame(box: manual.command, depth: depth + 1, outerStyle: .init(), origin: origin))
    }

    private func finish(_ m: TeXParseMachine, parser p: CompatibilityParser, input: TextMacroParserCursor,
                        boundary: TextMacroParserCursor.Token, boundarySpans: [SourceSpan]) throws {
        let endName = try environmentName(p, input: input)
        let observedWidth = rows.map(\.count).max() ?? 0
        guard let environment, endName.text == authoredName, (observedWidth > 0 || rows.isEmpty),
              (p.macroExpandedStructuralEnabled || rows.allSatisfy({ $0.count == observedWidth })) else {
            throw ContractError.invalid("Matrix name or rectangular cell count differs")
        }
        if environment == .equationStar && (rows.count > 1 || observedWidth > 1) {
            throw try p.macroPilotFailure("Equation permits one row and one column", input: input, code: .invalidSyntax)
        }
        if environment == .split && observedWidth > 2 {
            throw try p.macroPilotFailure("Split permits at most two columns", input: input, code: .invalidSyntax)
        }
        if let alignmentPairs, observedWidth > alignmentPairs * 2 { throw ContractError.invalid("Alignedat has too many columns") }
        // KaTeX retains every preamble column and trailing separator even when
        // an authored row supplies fewer cells. Historical profiles keep their
        // original effective-width rule.
        let declaredWidth = p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer && environment.isArray && !rows.isEmpty ? preamble.count : 0
        let width = max(observedWidth, (alignmentPairs ?? 0) * 2, declaredWidth)
        guard width == 0 ? rows.isEmpty : rows.count <= min(TableContract.maximumCells, p.request.budgets.nodes) / width else {
            throw ContractError.limitExceeded("matrix cells")
        }
        if p.macroExpandedStructuralEnabled {
            for index in rows.indices {
                while rows[index].count < width {
                    try input.chargeRetainedSpans(1)
                    rows[index].append(try p.builder.append(.row([]), origin: .init(spans: [rowAnchors[index]], recipeID: TableContract.paddingRecipeID)))
                }
            }
        }
        try retain(endName.spans, p: p, input: input)
        guard !environment.isArray || width <= preamble.count else { throw ContractError.invalid("Array has more cells than its preamble") }
        guard verticalRules.allSatisfy({ $0.boundary <= width }) else { throw try p.macroPilotFailure("A preamble rule lies beyond the effective columns", input: input, code: .unsupportedFeature) }
        let alignments: [TableColumnAlignment]
        if environment.isArray { alignments = Array(preamble.prefix(width)) }
        else if environment.isAlignment { alignments = (0..<width).map { $0.isMultiple(of: 2) ? .right : .left } }
        else { alignments = Array(repeating: environment.isCases ? .left : (environment.isStarred || environment == .subarray) ? starAlignment : .center, count: width) }
        let authoring = verticalRules.isEmpty && horizontalRules.isEmpty && rowDistances.isEmpty ? nil : TableAuthoringIntent(rowDistances: rowDistances, horizontalRules: horizontalRules, verticalRules: verticalRules)
        let displayProvenance: DisplayEnvironmentProvenance?
        if environment.isDisplayEnvironment {
            guard let begin = p.macroPilotSpans(command.location).last,
                  let beginName = beginNameSpan,
                  let endNameSpan = endName.tokens.first.flatMap({ p.macroPilotSpans($0.location).last }),
                  let end = boundarySpans.last else { throw ContractError.invalid("Display token contributors are missing") }
            displayProvenance = .init(beginCommand: begin, beginName: beginName, endCommand: end, endName: endNameSpan,
                                      alignmentPairArgument: pairOrigin, macroBound: true)
        } else { displayProvenance = nil }
        var rowTags: [TableRowTag] = []
        var rowSuppressions: [TableRowSuppression] = []
        if let context = equationContext {
            guard context.rows.count == rows.count + (context.discardedTrailingRow ? 1 : 0) else { throw ContractError.invalid("Equation row state mismatch") }
            for (rowIndex, state) in context.rows.enumerated() {
                if !state.suppressions.isEmpty {
                    let origins = state.suppressions.flatMap { p.macroPilotSpans($0.location) }
                    try retain(origins, p: p, input: input)
                    rowSuppressions.append(.init(row: rowIndex, tokenIDs: state.suppressions.map(\.id), origin: .init(spans: origins, recipeID: "macro-equation-suppression"), discardedTrailing: rowIndex == rows.count ? true : nil))
                }
                let kind: TableRowTag.Kind
                let sourceToken: TextMacroParserCursor.Token
                var children: [NodeID] = [], generated: [NodeID] = []
                if let manual = state.manual {
                    kind = .explicit(commandID: manual.command.id, starID: manual.starID)
                    sourceToken = manual.command
                    if manual.starID == nil { let id = try p.appendEquationAtom("(", from: sourceToken, input: input); children.append(id); generated.append(id) }
                    guard let body = manual.node else { throw ContractError.invalid("Deferred tag has no parsed text") }
                    children.append(body)
                    if manual.starID == nil { let id = try p.appendEquationAtom(")", from: sourceToken, input: input); children.append(id); generated.append(id) }
                } else if context.numbered && state.suppressions.isEmpty {
                    let number = try p.reserveEquationNumber()
                    kind = .automatic(number); sourceToken = command
                    for character in "(" + String(number) + ")" {
                        let id = try p.appendEquationAtom(String(character), from: sourceToken, input: input)
                        children.append(id); generated.append(id)
                    }
                } else { continue }
                let labelSpans = children.flatMap { p.builder.nodes[Int($0.rawValue)].origin.spans }
                guard !labelSpans.isEmpty, labelSpans.count <= p.request.budgets.tokens else { throw ContractError.limitExceeded("Equation label provenance") }
                try input.chargeRetainedSpans(labelSpans.count + children.count)
                let label = try p.builder.append(.row(children), origin: .init(spans: labelSpans, recipeID: "macro-equation-label"),
                    mathStyle: .text, textIntent: .equationTagScope(contributors: labelSpans, effectiveStyle: .init()))
                let starSpans = state.manual?.star.map { p.macroPilotSpans($0.location) } ?? []
                let origin = NotationOrigin(spans: p.macroPilotSpans(sourceToken.location) + starSpans, recipeID: "macro-equation-tag")
                rowTags.append(.init(row: rowIndex, label: label, kind: kind, generatedAtoms: generated, origin: origin))
                try retain(origin.spans, p: p, input: input)
                try retain(p.builder.nodes[Int(label.rawValue)].origin.spans, p: p, input: input)
            }
        }
        let intent = TableIntent(environment: environment, columnAlignments: alignments, alignmentPairs: alignmentPairs,
                                 authoring: authoring, displayProvenance: displayProvenance,
                                 authoredEnvironmentName: authoredName == environment.rawValue ? nil : authoredName, rowTags: rowTags, rowSuppressions: rowSuppressions,
                                 tagsOnLeft: p.request.equationTagsOnLeft == true && !rowTags.isEmpty ? true : nil, stretch: stretch)
        try TableContract.validate(rows: rows, intent: intent, budgets: p.request.budgets)
        let node = try p.builder.append(.table(rows: rows, intent: intent),
            origin: .init(spans: spans, recipeID: "matrix"))
        if let context = equationContext { p.recordEquationBinding(node: node, beginID: command.id, name: authoredName ?? "", context: context) }
        try input.bindMatrix(node: node, beginID: command.id, endID: boundary.id,
            beginNameIDs: beginNames, endNameIDs: endName.ids, separatorIDs: separators)
        if environment.isArray { try input.bindArrayPreamble(node: node, tokenIDs: preambleIDs) }
        if !horizontalRules.isEmpty { try input.bindTableRules(node: node, tokenIDs: horizontalRuleIDs, boundaries: horizontalRules.map(\.boundary)) }
        for (distance, ids) in zip(rowDistances, rowDistanceIDs) { try input.bindTableDistance(node: node, row: distance.row, tokenIDs: ids) }
        if environment.isStarred || environment == .alignedat || environment == .alignatStar || environment == .subarray { try input.bindTableOptions(node: node, tokenIDs: optionIDs) }
        guard let names = Self.delimiters(for: environment) else {
            if ownsTableScope { try input.leaveScope(); ownsTableScope = false }
            restore(p); m.finishNode(node); return
        }
        guard let leftDef = p.registry.delimiterDefinition(for: names.0),
              let rightDef = p.registry.delimiterDefinition(for: names.1),
              let begin = p.macroPilotSpans(command.location).last,
              let end = boundarySpans.last else { throw ContractError.invalid("Matrix fence resources or source anchors missing") }
        let leftAnchor = SourceSpan(source: begin.source, start: begin.start, end: begin.start)
        let rightAnchor = SourceSpan(source: end.source, start: end.end, end: end.end)
        try input.chargeRetainedSpans(3)
        let owner = try p.builder.reserve(origin: .init(spans: [leftAnchor]))
        func endpoint(_ definition: DelimiterDefinition, side: DelimiterSide, cls: AtomClass, anchor: SourceSpan) throws -> NodeID {
            try p.builder.append(.atom(text: definition.logicalText.isEmpty ? "." : definition.logicalText,
                role: .symbol, atomClass: cls, variant: .normal),
                origin: .init(spans: [anchor], recipeID: TableContract.fenceRecipeID),
                delimiterIntent: .init(definitionID: definition.id, side: side, atomClass: cls,
                    size: .automatic(fence: owner, participatesInSizing: true)))
        }
        let left = try endpoint(leftDef, side: .left, cls: .open, anchor: leftAnchor)
        let right = try endpoint(rightDef, side: .right, cls: .close, anchor: rightAnchor)
        try p.builder.replace(.init(id: owner, kind: .row([left, node, right]),
            origin: .init(spans: spans, recipeID: TableContract.fenceRecipeID),
            fenceIntent: .init(left: left, body: node, right: right)))
        try input.bindMatrixFence(node: owner, table: node)
        if ownsTableScope { try input.leaveScope(); ownsTableScope = false }
        restore(p); m.finishNode(owner); return
    }

    private func environmentName(_ p: CompatibilityParser, input: TextMacroParserCursor, maximum: Int = 16,
                                 requireBraces: Bool = true) throws -> (text: String, ids: [UInt32], spans: [SourceSpan], tokens: [TextMacroParserCursor.Token]) {
        let origin = try input.openScannedArgument()
        guard !requireBraces || origin.braceTokenIDs.count == 2 else { throw ContractError.invalid("Matrix name requires actual braces") }
        if origin.braceTokenIDs.count == 2 { try input.enterScope(openingTokenID: origin.braceTokenIDs[0]) }
        else { try input.enterScope() }
        var text = "", ids: [UInt32] = [], tokens: [TextMacroParserCursor.Token] = []
        var spans = origin.outerBraces.flatMap(p.macroPilotSpans)
        while let next = try input.peek() {
            guard ids.count < maximum, let token = try input.consume() else { throw ContractError.limitExceeded("matrix name or preamble") }
            let nextSpans = p.macroPilotSpans(token.location)
            guard next.spelling.utf8.count <= p.request.budgets.tokens - text.utf8.count,
                  spans.count <= p.request.budgets.tokens, nextSpans.count <= p.request.budgets.tokens - spans.count else {
                throw ContractError.limitExceeded("Matrix name or preamble provenance")
            }
            text += next.spelling; ids.append(token.id); tokens.append(token); spans.append(contentsOf: nextSpans)
        }
        guard input.isAtArgumentEnd else { throw ContractError.invalid("Matrix name did not end at its argument boundary") }
        try input.closeArgument()
        if origin.braceTokenIDs.count == 2 { try input.leaveScope(closingTokenID: origin.braceTokenIDs[1]) }
        else { try input.leaveScope() }
        return (text, ids, spans, tokens)
    }
    private func retain(_ next: [SourceSpan], p: CompatibilityParser, input: TextMacroParserCursor) throws {
        guard spans.count <= p.request.budgets.tokens, next.count <= p.request.budgets.tokens - spans.count else {
            throw ContractError.limitExceeded("macro matrix provenance")
        }
        try input.chargeRetainedSpans(next.count); spans.append(contentsOf: next)
    }
    private func restore(_ p: CompatibilityParser) {
        if equationContext != nil { p.macroEquationContexts.removeLast(); equationContext = nil }
        if ownsMatrix { p.macroMatrixStack.removeLast(); ownsMatrix = false }
    }
    func unwind(_ m: TeXParseMachine, error: inout any Error) {
        // The cursor is invalidated on parse failure; no partial scope is published.
        ownsCellScope = false; restore(m.parser)
    }
}
