// Cursor-backed, rectangular matrix prototype. No public selection is enabled.
import RhoeMathModel

final class TeXMacroMatrixFrame: TeXParseFrame {
    static let supported: Set<TableEnvironment> = [.matrix, .pmatrix, .bmatrix, .Bmatrix, .vmatrix, .Vmatrix, .smallmatrix, .cases, .dcases, .rcases, .drcases, .array, .darray, .matrixStar, .pmatrixStar, .bmatrixStar, .BmatrixStar, .vmatrixStar, .VmatrixStar, .aligned, .gathered, .alignedat]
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
    private var beginNames: [UInt32] = []
    private var separators: [UInt32] = []
    private var spans: [SourceSpan] = []
    private var rows: [[NodeID]] = []
    private var rowAnchors: [SourceSpan] = []
    private var row: [NodeID] = []
    private var environment: TableEnvironment?
    private var preamble: [TableColumnAlignment] = []
    private var preambleIDs: [UInt32] = []
    private var optionIDs: [UInt32] = []
    private var starAlignment: TableColumnAlignment = .center
    private var alignmentPairs: Int?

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
            guard let environment = p.registry.tableEnvironment(named: name.text),
                  environment == .matrix || (p.macroExpandedStructuralEnabled && Self.supported.contains(environment)) else {
                throw ContractError.invalid("Matrix environment is outside the selected source")
            }
            self.environment = environment
            beginNames = name.ids; try retain(name.spans, p: p, input: input)
            if environment.isArray {
                let argument = try environmentName(p, input: input, maximum: TableContract.maximumColumns)
                let characters = argument.text.map(String.init)
                guard characters.allSatisfy({ ["l", "c", "r", " "].contains($0) }) else {
                    throw ContractError.invalid("Only l/c/r array columns are selected")
                }
                preamble = characters.compactMap { value in
                    switch value { case "l": .left; case "c": .center; case "r": .right; default: nil }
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
            } else if environment == .alignedat {
                let argument = try p.scanMacroFractionArgument(input)
                guard !argument.text.isEmpty, argument.text.utf8.allSatisfy({ (48...57).contains($0) }),
                      let count = Int(argument.text), count > 0, count <= TableContract.maximumColumns / 2 else {
                    throw try p.macroPilotFailure("Alignedat requires a bounded positive pair count", input: input, code: .invalidSyntax)
                }
                alignmentPairs = count; optionIDs = argument.ids; try retain(argument.spans, p: p, input: input)
            }
            p.macroMatrixStack.append(input.argumentDepth); ownsMatrix = true; initialized = true
        }
        if waiting {
            let cell = try m.takeNode()
            let empty: Bool
            if case .row(let children) = p.builder.nodes[Int(cell.rawValue)].kind { empty = children.isEmpty } else { empty = false }
            if empty && !p.macroExpandedStructuralEnabled { throw ContractError.invalid("Empty matrix cells are outside the pilot") }
            guard row.count < TableContract.maximumColumns, row.count < p.request.budgets.nodes else {
                throw ContractError.limitExceeded("matrix columns")
            }
            guard let next = try input.peek(), ["&", "\\\\", "\\end"].contains(next.spelling),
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
            try retain(p.builder.nodes[Int(recordedCell.rawValue)].origin.spans, p: p, input: input)
            try input.leaveScope(); ownsCellScope = false; waiting = false
            try retain(boundarySpans, p: p, input: input)
            if boundary.spelling == "&" {
                separators.append(boundary.id)
            } else {
                guard rows.count < TableContract.maximumRows else { throw ContractError.limitExceeded("matrix rows") }
                rows.append(row); rowAnchors.append(anchor); row = []
                if boundary.spelling == "\\\\" { separators.append(boundary.id) }
                else {
                    let endName = try environmentName(p, input: input)
                    guard let environment, endName.text == environment.rawValue, let observedWidth = rows.map(\.count).max(), observedWidth > 0,
                          (p.macroExpandedStructuralEnabled || rows.allSatisfy({ $0.count == observedWidth })) else {
                        throw ContractError.invalid("Matrix name or rectangular cell count differs")
                    }
                    if let alignmentPairs, observedWidth > alignmentPairs * 2 { throw ContractError.invalid("Alignedat has too many columns") }
                    let width = max(observedWidth, (alignmentPairs ?? 0) * 2)
                    guard rows.count <= min(TableContract.maximumCells, p.request.budgets.nodes) / width else {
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
                    let alignments: [TableColumnAlignment]
                    if environment.isArray { alignments = Array(preamble.prefix(width)) }
                    else if environment.isAlignment { alignments = (0..<width).map { $0.isMultiple(of: 2) ? .right : .left } }
                    else { alignments = Array(repeating: environment.isCases ? .left : environment.isStarred ? starAlignment : .center, count: width) }
                    let intent = TableIntent(environment: environment, columnAlignments: alignments, alignmentPairs: alignmentPairs)
                    try TableContract.validate(rows: rows, intent: intent, budgets: p.request.budgets)
                    let node = try p.builder.append(.table(rows: rows, intent: intent),
                        origin: .init(spans: spans, recipeID: "matrix"))
                    try input.bindMatrix(node: node, beginID: command.id, endID: boundary.id,
                        beginNameIDs: beginNames, endNameIDs: endName.ids, separatorIDs: separators)
                    if environment.isArray { try input.bindArrayPreamble(node: node, tokenIDs: preambleIDs) }
                    if environment.isStarred || environment == .alignedat { try input.bindTableOptions(node: node, tokenIDs: optionIDs) }
                    guard let names = Self.delimiters(for: environment) else { restore(p); m.finishNode(node); return }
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
                    restore(p); m.finishNode(owner); return
                }
            }
        }
        try input.enterScope(); ownsCellScope = true; waiting = true
        try m.descend(self, TeXSequenceFrame(depth: depth + 1))
    }

    private func environmentName(_ p: CompatibilityParser, input: TextMacroParserCursor, maximum: Int = 16) throws -> (text: String, ids: [UInt32], spans: [SourceSpan]) {
        let origin = try input.openScannedArgument()
        guard origin.braceTokenIDs.count == 2 else { throw ContractError.invalid("Matrix name requires actual braces") }
        try input.enterScope(openingTokenID: origin.braceTokenIDs[0])
        var text = "", ids: [UInt32] = []
        var spans = origin.outerBraces.flatMap(p.macroPilotSpans)
        while let next = try input.peek() {
            guard ids.count < maximum, let token = try input.consume() else { throw ContractError.limitExceeded("matrix name or preamble") }
            text += next.spelling; ids.append(token.id); spans.append(contentsOf: p.macroPilotSpans(token.location))
        }
        guard input.isAtArgumentEnd else { throw ContractError.invalid("Matrix name did not end at its argument boundary") }
        try input.closeArgument(); try input.leaveScope(closingTokenID: origin.braceTokenIDs[1])
        return (text, ids, spans)
    }
    private func retain(_ next: [SourceSpan], p: CompatibilityParser, input: TextMacroParserCursor) throws {
        guard spans.count <= p.request.budgets.tokens, next.count <= p.request.budgets.tokens - spans.count else {
            throw ContractError.limitExceeded("macro matrix provenance")
        }
        try input.chargeRetainedSpans(next.count); spans.append(contentsOf: next)
    }
    private func restore(_ p: CompatibilityParser) {
        if ownsMatrix { p.macroMatrixStack.removeLast(); ownsMatrix = false }
    }
    func unwind(_ m: TeXParseMachine, error: inout any Error) {
        // The cursor is invalidated on parse failure; no partial scope is published.
        ownsCellScope = false; restore(m.parser)
    }
}
