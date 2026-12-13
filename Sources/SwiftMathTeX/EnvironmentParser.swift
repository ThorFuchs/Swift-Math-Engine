// Pinned array.ts/environment.ts syntax lowering. MIT attribution: TeXLexer.swift.
// Private token windows only; the shared logical table is SwiftMathModel.TableIntent.
import SwiftMathModel
import SwiftMathCatalog

struct EnvironmentWindows {
    var rows: [[Range<Int>]]
    var rowEnds: [Int]
    let afterEnd: Int
    let endOffset: Int
    var authoring: TableAuthoringIntent? = nil
    var endCommandRange: Range<Int>? = nil
    var endNameRange: Range<Int>? = nil
    /// Each row's label window (EquationTagStage's \@rowlabel), when any row has one.
    var labels: [Range<Int>?]? = nil
    /// A {CD} environment's cells and arrows, one per window in `rows`.
    var diagram: [[DiagramCellPlan]]? = nil
}

extension CompatibilityParser {
    func environmentFailure(_ code: Diagnostic.Code, _ message: String, at index: Int) -> TeXFailure {
        .init(code: code, message: message, range: index < limit ? tokens[index].range : eofOffset..<eofOffset)
    }

    /// Environment names are literal finite configuration, not a new text parser.
    func environmentName(at command: Int) throws -> (name: String, after: Int, end: Int, nameRange: Range<Int>) {
        var i = command + 1
        while i < limit && tokens[i].isSpace { i += 1 }
        guard i < limit, text(at: i) == "{" else {
            throw environmentFailure(.invalidSyntax, "Environment requires a braced literal name", at: command)
        }
        let nameStart = tokens[i].range.lowerBound
        i += 1
        var name = ""
        while i < limit, text(at: i) != "}" {
            let spelling = text(at: i)
            guard spelling.utf8.count == 1, let byte = spelling.utf8.first,
                  (65...90).contains(byte) || (97...122).contains(byte) || byte == 42 else {
                throw environmentFailure(.invalidSyntax, "Environment name must contain literal letters or star", at: i)
            }
            name += spelling; i += 1
        }
        guard i < limit, !name.isEmpty else {
            throw environmentFailure(.invalidSyntax, "Missing or unterminated environment name", at: command)
        }
        return (name, i + 1, tokens[i].range.upperBound, nameStart..<tokens[i].range.upperBound)
    }

    func tablePreamble() throws -> (alignments: [TableColumnAlignment], rules: [TableRule]) {
        skipSpaces()
        guard cursor < limit, text(at: cursor) == "{" else {
            guard authoringContext else {
                throw failure(.unsupportedFeature, "Primary array preamble must be braced l/c/r")
            }
            let unbracedAlignment = cursor < limit && ["l", "c", "r"].contains(text(at: cursor))
            throw failure(unbracedAlignment ? .unsupportedFeature : .invalidSyntax,
                "Primary array requires a nonempty braced l/c/r preamble")
        }
        cursor += 1
        var result: [TableColumnAlignment] = []
        var rules: [TableRule] = []
        while cursor < limit {
            if tokens[cursor].isSpace { cursor += 1; continue }
            let token = text(at: cursor)
            if token == "}" {
                guard !result.isEmpty else { throw failure(.invalidSyntax, "Array preamble must be nonempty") }
                cursor += 1; return (result, rules)
            }
            switch token {
            case "l": result.append(.left)
            case "c": result.append(.center)
            case "r": result.append(.right)
            case "|" where authoringContext:
                guard rules.last?.boundary != result.count || authoringSelection?.permitsRepeated == true else {
                    throw failure(.unsupportedFeature, "Repeated preamble rules are reserved to stretch")
                }
                guard rules.count < AuthoringContract.maximumRuleRecords else { throw failure(.resourceExhausted, "Table rule budget exhausted") }
                try authoringRepeatedBoundaryBudget(rules, boundary: result.count, at: cursor)
                try authoringRecord(isRule: true, at: cursor)
                rules.append(.init(boundary: result.count, style: .solid,
                    origin: .init(spans: [try request.sources.primary.span(tokens[cursor].spellingRange)], recipeID: "W14.authoring.vertical-rule.v1")))
            case ":" where authoringContext && authoringSelection?.permitsDashed == true:
                guard rules.last?.boundary != result.count || authoringSelection?.permitsRepeated == true else {
                    throw failure(.unsupportedFeature, "Repeated preamble rules are reserved to stretch")
                }
                guard rules.count < AuthoringContract.maximumRuleRecords else { throw failure(.resourceExhausted, "Table rule budget exhausted") }
                try authoringRepeatedBoundaryBudget(rules, boundary: result.count, at: cursor)
                try authoringRecord(isRule: true, at: cursor)
                rules.append(.init(boundary: result.count, style: .dashed,
                    origin: .init(spans: [try request.sources.primary.span(tokens[cursor].spellingRange)], recipeID: "W14.authoring.vertical-rule.v1")))
            case "|", ":", "@", "*", "{", "\\hline", "\\hdashline":
                throw failure(.unsupportedFeature, "Array rules, repetition and preamble modifiers are unselected")
            case "p" where authoringContext:
                throw failure(.unsupportedFeature, "Paragraph columns are unselected")
            default:
                throw failure(token.hasPrefix("\\") ? .unsupportedFeature : .invalidSyntax, "Unknown array column alignment")
            }
            cursor += 1
        }
        throw failure(.invalidSyntax, "Unterminated array preamble")
    }

    /// Selected literal configuration, never a general math/text argument or expansion.
    func tableSingleAlignment(optional: Bool, allowsRight: Bool) throws -> TableColumnAlignment {
        skipSpaces()
        let open = optional ? "[" : "{", close = optional ? "]" : "}"
        guard cursor < limit, text(at: cursor) == open else {
            if optional { return .center }
            let unbraced = cursor < limit && ["l", "c"].contains(text(at: cursor))
            throw failure(unbraced ? .unsupportedFeature : .invalidSyntax, "Subarray requires a braced single l/c alignment")
        }
        cursor += 1; skipSpaces()
        let alignment: TableColumnAlignment
        guard cursor < limit else { throw failure(.invalidSyntax, "Missing table alignment") }
        switch text(at: cursor) {
        case "l": alignment = .left
        case "c": alignment = .center
        case "r" where allowsRight: alignment = .right
        default: throw failure(.invalidSyntax, "Invalid literal table alignment")
        }
        cursor += 1; skipSpaces()
        guard cursor < limit, text(at: cursor) == close else {
            throw failure(.invalidSyntax, "Table alignment requires exactly one literal and matching terminator")
        }
        cursor += 1
        return alignment
    }

    func tableAlignmentPairs(allowsUnbraced: Bool = false) throws -> Int {
        skipSpaces()
        guard cursor < limit, text(at: cursor) == "{" else {
            if allowsUnbraced, cursor < limit, text(at: cursor).utf8.count == 1,
               let byte = text(at: cursor).utf8.first, (49...57).contains(byte) {
                cursor += 1; return Int(byte - 48)
            }
            throw failure(.invalidSyntax, "Alignedat requires a braced positive decimal pair count")
        }
        cursor += 1
        var value = 0, digits = 0
        while cursor < limit {
            if tokens[cursor].isSpace { cursor += 1; continue }
            if text(at: cursor) == "}" {
                guard digits > 0, value > 0 else { throw failure(.invalidSyntax, "Alignedat pair count must be positive") }
                cursor += 1; return value
            }
            let spelling = text(at: cursor)
            guard spelling.utf8.count == 1, let digit = spelling.utf8.first, (48...57).contains(digit) else {
                throw failure(.invalidSyntax, "Alignedat pair count must contain literal decimal digits")
            }
            let n = Int(digit - 48), maximum = TableContract.maximumColumns / 2
            guard value <= (maximum - n) / 10 else {
                throw failure(.resourceExhausted, "Alignedat pair count exceeds the finite column budget")
            }
            value = value * 10 + n; digits += 1; cursor += 1
        }
        throw failure(.invalidSyntax, "Unterminated alignedat pair count")
    }

    /// Scan exposed separators with an explicit matching environment/group stack.
    /// This is bounded input planning, not string splitting or a parallel AST.
    func environmentWindows(name: String?, bodyStart: Int, depth: Int,
                                    keepOnlyEmptyRow: Bool = false, singleRow: Bool = false,
                                    maximumColumns: Int? = nil) throws -> EnvironmentWindows {
        // nil is the real braced substack body, not synthetic begin/end tokens.
        let rootLevel = name == nil ? 0 : 1
        var names: [(String, Int)] = name.map { [($0, 0)] } ?? []
        var braces = 0, i = bodyStart, cellStart = bodyStart
        var rows: [[Range<Int>]] = [], row: [Range<Int>] = [], rowEnds: [Int] = []
        var distances: [TableRowDistance] = [], horizontal: [TableRule] = []
        var maximumWidth = 0, atRowBoundary = true
        var labels: [Range<Int>?] = [], labelStart: Int? = nil, label: Range<Int>? = nil
        func checked(_ r: Int, _ c: Int, _ index: Int) throws {
            guard r <= TableContract.maximumRows, c <= TableContract.maximumColumns,
                  c > 0, r <= min(TableContract.maximumCells, request.budgets.nodes) / c else {
                throw environmentFailure(.resourceExhausted, "Table dimension/cell budget exhausted", at: index)
            }
        }
        func finishCell(_ end: Int) throws {
            if let start = labelStart { label = start..<end; labelStart = nil; return }
            let width = row.count + 1
            try checked(rows.count + 1, max(maximumWidth, width), end)
            row.append(cellStart..<end)
        }
        func finishRow(_ offset: Int, _ index: Int) throws {
            maximumWidth = max(maximumWidth, row.count)
            try checked(rows.count + 1, maximumWidth, index)
            rows.append(row); rowEnds.append(offset); row = []
            labels.append(label); label = nil
        }
        func finish(_ index: Int, after: Int, endOffset: Int) throws -> EnvironmentWindows {
            // Remove only the implicit one-empty-cell final row; explicit {}, &
            // and break rows survive. A terminal distance belongs to its real row.
            let implicit = row.isEmpty && labelStart == nil && (cellStart..<index).allSatisfy { tokens[$0].isSpace }
            if !implicit || (keepOnlyEmptyRow && rows.isEmpty) {
                try finishCell(index); try finishRow(tokens[index].range.lowerBound, index)
            }
            let intent = TableAuthoringIntent(rowDistances: distances, horizontalRules: horizontal)
            return .init(rows: rows, rowEnds: rowEnds, afterEnd: after, endOffset: endOffset,
                authoring: intent.isEmpty ? nil : intent, labels: labels.contains { $0 != nil } ? labels : nil)
        }
        while i < limit {
            let token = text(at: i)
            let exposed = names.count == rootLevel && braces == 0
            if token == "\\begin" {
                if exposed { atRowBoundary = false }
                let nested = try environmentName(at: i)
                guard depth + braces + names.count < min(request.budgets.depth, 128) else {
                    throw environmentFailure(.resourceExhausted, "Environment nesting budget exhausted", at: i)
                }
                names.append((nested.name, braces)); i = nested.after; continue
            }
            if token == "\\end" {
                let end = try environmentName(at: i)
                guard let owner = names.last, owner.0 == end.name, owner.1 == braces else {
                    throw TeXFailure(code: .invalidSyntax, message: "Environment begin/end or group boundary mismatch",
                        range: tokens[i].range.lowerBound..<end.end)
                }
                names.removeLast()
                if name != nil && names.isEmpty {
                    var result = try finish(i, after: end.after, endOffset: end.end)
                    result.endCommandRange = tokens[i].spellingRange; result.endNameRange = end.nameRange
                    return result
                }
                i = end.after; continue
            }
            if exposed, token == EquationTagStage.rowLabel {
                guard labelStart == nil else { throw environmentFailure(.invalidSyntax, "Multiple \\tag", at: i) }
                try finishCell(i); labelStart = i + 1
                i += 1; cellStart = i; continue
            }
            if exposed, token == "&", labelStart != nil {
                throw environmentFailure(.invalidSyntax, "Extra alignment tab after an equation label", at: i)
            }
            if name == nil, token == "}", exposed {
                return try finish(i, after: i + 1, endOffset: tokens[i].range.upperBound)
            }
            if authoringContext, exposed, token == "\\hline" || token == "\\hdashline" {
                guard atRowBoundary else { throw environmentFailure(.invalidSyntax, "Table rule is inside a mathematical cell", at: i) }
                guard token == "\\hline" || authoringSelection?.permitsDashed == true,
                      horizontal.last?.boundary != rows.count || authoringSelection?.permitsRepeated == true else {
                    throw environmentFailure(.unsupportedFeature, "Dashed or repeated rules are reserved to stretch", at: i)
                }
                guard horizontal.count < AuthoringContract.maximumRuleRecords else {
                    throw environmentFailure(.resourceExhausted, "Table rule budget exhausted", at: i)
                }
                try authoringRepeatedBoundaryBudget(horizontal, boundary: rows.count, at: i)
                try authoringRecord(isRule: true, at: i)
                horizontal.append(.init(boundary: rows.count, style: token == "\\hline" ? .solid : .dashed,
                    origin: .init(spans: [try request.sources.primary.span(tokens[i].spellingRange)], recipeID: "W14.authoring.horizontal-rule.v1")))
                i += 1; cellStart = i; continue
            }
            if token == "{" {
                if exposed { atRowBoundary = false }
                braces += 1
                guard depth + braces + names.count <= min(request.budgets.depth, 128) else {
                    throw environmentFailure(.resourceExhausted, "Environment group nesting budget exhausted", at: i)
                }
            } else if token == "}" {
                guard braces > 0 else { throw environmentFailure(.invalidSyntax, "Unbalanced environment cell group", at: i) }
                braces -= 1
            } else if exposed, token == "&" || token == "\\\\" || (authoringContext && authoringSelection?.permitsCr == true && token == "\\cr") {
                if singleRow, token == "\\\\" || token == "\\cr" {
                    throw environmentFailure(.unsupportedFeature, "Display-newline strict-warning behavior inside equation* is outside this finite source policy", at: i)
                }
                if token == "&", let maximumColumns, row.count + 1 >= maximumColumns {
                    throw environmentFailure(.invalidSyntax, "Too many tab characters in this display environment", at: i)
                }
                // Bare cr charges one source-parser step. The real table/source
                // spans retain provenance; no synthetic relax/break node is made.
                if token == "\\cr" {
                    try rejectBareCrBracket(at: i)
                    guard expansionCount < request.budgets.expansionSteps else {
                        throw environmentFailure(.resourceExhausted, "Bare cr alias work budget exhausted", at: i)
                    }
                    expansionCount += 1
                }
                try finishCell(i)
                var after = i + 1
                if token == "\\\\" || token == "\\cr" {
                    if token == "\\\\", i + 1 < limit, text(at: i + 1) == "[" {
                        guard authoringContext else { throw environmentFailure(.unsupportedFeature, "Explicit table row distance is unselected", at: i + 1) }
                        let distance = try authoringDistance(after: i)
                        distances.append(.init(row: rows.count, length: distance.length, origin: distance.origin))
                        after = distance.after
                    }
                    try finishRow(tokens[i].range.lowerBound, i)
                    atRowBoundary = true
                } else { atRowBoundary = false }
                cellStart = after; i = after; continue
            } else if exposed, !tokens[i].isSpace { atRowBoundary = false }
            i += 1
        }
        throw environmentFailure(.invalidSyntax, name == nil ? "Unterminated substack body" : "Missing matching environment end", at: bodyStart)
    }

    func prepareEnvironment(depth: Int, asPrimitiveArgument: Bool) throws -> TeXEnvironmentPlan {
        guard !asPrimitiveArgument else { throw failure(.invalidSyntax, "Environment requires braces in a primitive/script argument") }
        let commandIndex = cursor
        let start = currentRange.lowerBound
        let name = try environmentName(at: cursor)
        guard let environment = registry.tableEnvironment(named: name.name) else {
            throw failure(.unsupportedFeature, "Environment is outside the explicit primary selection: " + name.name)
        }
        if environment == .cd {
            // cd.ts validateAmsEnvironmentContext.
            guard request.mode == .display else { throw failure(.invalidSyntax, "{CD} can be used only in display mode.") }
            cursor = name.after
            let plan = try diagramWindows(bodyStart: cursor, depth: depth)
            return TeXEnvironmentPlan(environment: .cd, preamble: [], singleAlignment: .center, alignmentPairs: nil, plan: plan,
                start: start, rootRecipe: "table:CD", depth: depth, displayProvenance: nil, ownsEnvironment: true)
        }
        if environment.isDisplayEnvironment {
            guard featureContext else { throw failure(.unsupportedFeature, "Display environment requires its separate source selection") }
            guard request.mode == .display else { throw failure(.invalidSyntax, "This authored environment requires display mode") }
            guard try request.sources.primary.slice(request.sources.primary.span(name.nameRange)) == "{" + environment.rawValue + "}" else {
                throw failure(.unsupportedFeature, "Nonliteral display environment name is outside the finite provenance contract")
            }
        }
        cursor = name.after
        let preamble = environment.isArray ? try tablePreamble() : (alignments: [TableColumnAlignment](), rules: [TableRule]())
        let singleAlignment: TableColumnAlignment? = environment.isStarred ? try tableSingleAlignment(optional: true, allowsRight: true)
            : environment == .subarray ? try tableSingleAlignment(optional: false, allowsRight: false) : nil
        let alignmentPairs: Int?
        var pairOrigin: NotationOrigin?
        if environment == .alignedat || environment.unnumbered == .alignatStar {
            skipSpaces(); let pairStart = currentRange.lowerBound
            alignmentPairs = try tableAlignmentPairs(allowsUnbraced: environment.unnumbered == .alignatStar)
            if environment.unnumbered == .alignatStar {
                pairOrigin = try .init(spans: [request.sources.primary.span(pairStart..<tokens[cursor - 1].range.upperBound)])
            }
        } else { alignmentPairs = nil }
        let embedded = environment.isAlignment || environment == .gathered || environment.isDisplayEnvironment
        var plan = try environmentWindows(name: name.name, bodyStart: cursor, depth: depth, keepOnlyEmptyRow: embedded,
            singleRow: environment.unnumbered == .equationStar, maximumColumns: environment.unnumbered == .equationStar ? 1 : environment == .split ? 2 : nil)
        let a = plan.authoring
        if !preamble.rules.isEmpty {
            guard preamble.rules.count <= AuthoringContract.maximumRuleRecords - (a?.horizontalRules.count ?? 0) else {
                throw failure(.resourceExhausted, "Combined table rule budget exhausted")
            }
            plan.authoring = .init(rowDistances: a?.rowDistances ?? [], horizontalRules: a?.horizontalRules ?? [], verticalRules: preamble.rules)
        }
        let provenance: DisplayEnvironmentProvenance?
        if environment.isDisplayEnvironment {
            guard let endCommand = plan.endCommandRange, let endName = plan.endNameRange else {
                throw failure(.invalidSyntax, "Missing original display end spans")
            }
            guard try request.sources.primary.slice(request.sources.primary.span(endName)) == "{" + environment.rawValue + "}" else {
                throw failure(.unsupportedFeature, "Nonliteral display end name is outside the finite provenance contract")
            }
            provenance = try .init(beginCommand: request.sources.primary.span(tokens[commandIndex].spellingRange),
                beginName: request.sources.primary.span(name.nameRange), endCommand: request.sources.primary.span(endCommand),
                endName: request.sources.primary.span(endName), alignmentPairArgument: pairOrigin)
        } else { provenance = nil }
        return TeXEnvironmentPlan(environment: environment, preamble: preamble.alignments, singleAlignment: singleAlignment,
            alignmentPairs: alignmentPairs, plan: plan, start: start, rootRecipe: "table:" + environment.rawValue, depth: depth,
            displayProvenance: provenance, ownsEnvironment: true,
            arrayStretch: environment.readsArrayStretch ? try arrayStretch(before: commandIndex) : nil)
    }

    /// The \arraystretch the expansion stages marked ahead of `\begin`, read
    /// as KaTeX's parseArray reads it: JavaScript's parseFloat, and an error
    /// for a value that is not a positive number.
    func arrayStretch(before index: Int) throws -> Double? {
        var i = index - 1
        while i >= 0, tokens[i].isSpace {
            let spelling = text(at: i)
            if spelling.hasPrefix(TeXExpansionStage.arrayStretchMarker + "{"), spelling.hasSuffix("}") {
                let value = String(spelling.dropFirst(TeXExpansionStage.arrayStretchMarker.count + 1).dropLast())
                guard let stretch = Self.parseFloat(value), stretch > 0 else {
                    throw TeXFailure(code: .invalidSyntax, message: "Invalid \\arraystretch: " + value, range: tokens[index].spellingRange)
                }
                return stretch
            }
            i -= 1
        }
        return nil
    }

    /// JavaScript's parseFloat: the longest decimal prefix after white space.
    static func parseFloat(_ text: String) -> Double? {
        let scalars = Array(text.unicodeScalars.drop { $0.properties.isWhitespace })
        var end = 0, digits = false
        func digitRun() { while end < scalars.count, ("0"..."9").contains(scalars[end]) { end += 1; digits = true } }
        if end < scalars.count, scalars[end] == "+" || scalars[end] == "-" { end += 1 }
        if String(String.UnicodeScalarView(scalars[end...])).hasPrefix("Infinity") {
            return scalars.first == "-" ? -.infinity : .infinity
        }
        digitRun()
        if end < scalars.count, scalars[end] == "." { end += 1; digitRun() }
        guard digits else { return nil }
        var mantissaEnd = end
        if end < scalars.count, scalars[end] == "e" || scalars[end] == "E" {
            var exponent = end + 1
            if exponent < scalars.count, scalars[exponent] == "+" || scalars[exponent] == "-" { exponent += 1 }
            let start = exponent
            while exponent < scalars.count, ("0"..."9").contains(scalars[exponent]) { exponent += 1 }
            if exponent > start { mantissaEnd = exponent }
        }
        return Double(String(String.UnicodeScalarView(scalars[..<mantissaEnd])))
    }

    /// EquationTagStage's \@tagged{body \@rowlabel label}: a formula and its \tag.
    func prepareTagged(depth: Int) throws -> TeXEnvironmentPlan {
        let start = tokens[cursor].spellingRange.lowerBound
        cursor += 1
        guard cursor < limit, text(at: cursor) == "{" else { throw failure(.invalidSyntax, "Tagged formula requires a braced body") }
        cursor += 1
        try checkDepth(depth + 1)
        let plan = try environmentWindows(name: nil, bodyStart: cursor, depth: depth + 1, keepOnlyEmptyRow: true)
        guard plan.rows.count == 1, plan.rows[0].count == 1 else {
            throw failure(.unsupportedFeature, "A tagged formula has one row")
        }
        return TeXEnvironmentPlan(environment: .tagged, preamble: [], singleAlignment: .center,
            alignmentPairs: nil, plan: plan, start: start, rootRecipe: "table:@tagged", depth: depth + 1, displayProvenance: nil, ownsEnvironment: true)
    }

    func prepareSubstack(depth: Int, asPrimitiveArgument: Bool) throws -> TeXEnvironmentPlan {
        guard !asPrimitiveArgument else { throw failure(.invalidSyntax, "Substack requires braces in a primitive/script argument") }
        let start = tokens[cursor].spellingRange.lowerBound
        guard expansionCount < request.budgets.expansionSteps else { throw failure(.resourceExhausted, "Direct substack expansion budget exhausted") }
        expansionCount += 1; cursor += 1; skipSpaces()
        guard cursor < limit, text(at: cursor) == "{" else { throw failure(.invalidSyntax, "Substack requires a braced body") }
        cursor += 1
        try checkDepth(depth + 1)
        let plan = try environmentWindows(name: nil, bodyStart: cursor, depth: depth + 1)
        return TeXEnvironmentPlan(environment: .subarray, preamble: [], singleAlignment: .center,
            alignmentPairs: nil, plan: plan, start: start, rootRecipe: AuthoringContract.substackRecipeID, depth: depth + 1, displayProvenance: nil, ownsEnvironment: false)
    }

    func prepareTableLowering(_ spec: TeXEnvironmentPlan) throws -> TeXTableLowering {
        let environment = spec.environment, preamble = spec.preamble
        let alignmentPairs = spec.alignmentPairs
        let plan = spec.plan, start = spec.start
        let columns = plan.rows.map(\.count).max() ?? 0
        if let rule = plan.authoring?.verticalRules.first(where: { $0.boundary > columns }) {
            let at = rule.origin.spans[0]
            throw TeXFailure(code: .unsupportedFeature, message: "Preamble rule lies beyond the effective authored column boundary", range: at.start..<at.end)
        }
        if (environment == .subarray || environment == .gathered), columns > 1 {
            let offending = (plan.rows.first { $0.count > 1 }?[1].lowerBound ?? 1) - 1
            throw environmentFailure(.invalidSyntax, "This environment permits only one expression per row", at: offending)
        }
        if let alignmentPairs, columns > alignmentPairs * 2 {
            let offending = (plan.rows.first { $0.count > alignmentPairs * 2 }?[alignmentPairs * 2].lowerBound ?? 1) - 1
            throw environmentFailure(.invalidSyntax, "Alignedat has more explicit columns than its pair count", at: offending)
        }
        if environment.isCases, columns > 2 {
            let offending = (plan.rows.first { $0.count > 2 }?[2].lowerBound ?? 1) - 1
            throw environmentFailure(.unsupportedFeature, "Cases supports at most two explicit columns", at: offending)
        }
        if environment.isArray, columns > preamble.count {
            let offending = (plan.rows.first { $0.count > preamble.count }?[preamble.count].lowerBound ?? 1) - 1
            throw environmentFailure(.invalidSyntax, "Array has more explicit columns than its preamble", at: offending)
        }
        let delimiters: (String, String)?
        switch environment {
        case .pmatrix, .pmatrixStar: delimiters = ("(", ")")
        case .bmatrix, .bmatrixStar: delimiters = ("[", "]")
        case .Bmatrix, .BmatrixStar: delimiters = ("\\{", "\\}")
        case .vmatrix, .vmatrixStar: delimiters = ("|", "|")
        case .Vmatrix, .VmatrixStar: delimiters = ("\\Vert", "\\Vert")
        case .cases, .dcases: delimiters = ("\\{", ".")
        case .rcases, .drcases: delimiters = (".", "\\}")
        default: delimiters = nil
        }
        let prefixes = environment.isAlignment ? plan.rows.reduce(0) { $0 + $1.count / 2 } : 0
        let minimum = plan.rows.count * columns + 1 + (delimiters == nil ? 0 : 3) + prefixes * 3
        guard minimum <= request.budgets.nodes - builder.nodes.count else {
            throw failure(.resourceExhausted, "Table minimum node budget exhausted before lowering")
        }
        let owner = try delimiters.map { _ in try builder.reserve(origin: .init(spans: [request.sources.primary.span(start..<start)])) }
        return .init(columns: columns, delimiters: delimiters, owner: owner)
    }

    func finishTableLowering(_ spec: TeXEnvironmentPlan, lowering: TeXTableLowering, rows: [[NodeID]]) throws -> NodeID {
        let environment = spec.environment, preamble = spec.preamble
        let singleAlignment = spec.singleAlignment, alignmentPairs = spec.alignmentPairs
        let plan = spec.plan, start = spec.start
        let columns = lowering.columns, owner = lowering.owner, delimiters = lowering.delimiters
        let rootRecipe = spec.rootRecipe, displayProvenance = spec.displayProvenance
        let alignments: [TableColumnAlignment]
        if environment.isArray { alignments = Array(preamble.prefix(columns)) }
        else if environment.isAlignment { alignments = (0..<columns).map { $0.isMultiple(of: 2) ? .right : .left } }
        else { alignments = Array(repeating: singleAlignment ?? (environment.isCases ? .left : .center), count: columns) }
        let table = try append(.table(rows: rows, intent: .init(environment: environment, columnAlignments: alignments,
            alignmentPairs: alignmentPairs, authoring: plan.authoring, displayProvenance: displayProvenance,
            labeled: plan.labels != nil, arrayStretch: spec.arrayStretch)),
            start..<plan.endOffset, recipe: rootRecipe)
        cursor = plan.afterEnd
        guard let owner, let delimiters else { return table }
        func endpoint(_ spelling: String, _ side: DelimiterSide, _ atomClass: AtomClass, _ at: Int) throws -> NodeID {
            guard let definition = registry.delimiterDefinition(for: spelling) else {
                throw failure(.resourceMismatch, "Table delimiter is missing from selection")
            }
            return try builder.append(.atom(text: definition.logicalText.isEmpty ? "." : definition.logicalText,
                role: .symbol, atomClass: atomClass, variant: .normal),
                origin: .init(spans: [request.sources.primary.span(at..<at)], recipeID: TableContract.fenceRecipeID),
                delimiterIntent: .init(definitionID: definition.id, side: side, atomClass: atomClass,
                    size: .automatic(fence: owner, participatesInSizing: true)))
        }
        let left = try endpoint(delimiters.0, .left, .open, start)
        let right = try endpoint(delimiters.1, .right, .close, plan.endOffset)
        try builder.replace(.init(id: owner, kind: .row([left, table, right]),
            origin: .init(spans: [request.sources.primary.span(start..<plan.endOffset)], recipeID: TableContract.fenceRecipeID),
            fenceIntent: .init(left: left, body: table, right: right)))
        return owner
    }
}
