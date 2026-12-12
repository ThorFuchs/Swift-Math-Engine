// KaTeX's cd.ts parseCD over token windows. MIT attribution: TeXLexer.swift.
import SwiftMathModel
import SwiftMathCatalog

/// One cell of a {CD} row: an object's tokens, or an arrow with its label
/// windows. A nil arrow is `@.`, an empty cell.
enum DiagramCellPlan {
    case object(Range<Int>)
    case arrow(ExtensibleArrow?, labels: [Range<Int>], at: Int, end: Int)
}

extension CompatibilityParser {
    /// cd.ts: each row is read whole, then cut at its exposed `@` into cells
    /// and arrows. Even rows alternate object, arrow, object; odd rows are
    /// the vertical arrows with the cells between them. `\\`, `\cr` and `&`
    /// end a row; a final empty row is dropped.
    func diagramWindows(bodyStart: Int, depth: Int) throws -> EnvironmentWindows {
        var names: [(String, Int)] = [("CD", 0)]
        var braces = 0, i = bodyStart, rowStart = bodyStart
        var lines: [(Range<Int>, Int)] = []
        func exposed() -> Bool { names.count == 1 && braces == 0 }
        var after = 0, endOffset = 0, endCommand: Range<Int>?, endName: Range<Int>?
        scan: while true {
            guard i < limit else { throw environmentFailure(.invalidSyntax, "Missing matching environment end", at: bodyStart) }
            let token = text(at: i)
            switch token {
            case "\\begin":
                let nested = try environmentName(at: i)
                guard depth + braces + names.count < min(request.budgets.depth, 128) else {
                    throw environmentFailure(.resourceExhausted, "Environment nesting budget exhausted", at: i)
                }
                names.append((nested.name, braces)); i = nested.after; continue
            case "\\end":
                let end = try environmentName(at: i)
                guard let owner = names.last, owner.0 == end.name, owner.1 == braces else {
                    throw TeXFailure(code: .invalidSyntax, message: "Environment begin/end or group boundary mismatch",
                        range: tokens[i].range.lowerBound..<end.end)
                }
                names.removeLast()
                if names.isEmpty {
                    lines.append((rowStart..<i, tokens[i].range.lowerBound))
                    after = end.after; endOffset = end.end; endCommand = tokens[i].spellingRange; endName = end.nameRange
                    break scan
                }
                i = end.after; continue
            case "{":
                braces += 1
                guard depth + braces + names.count <= min(request.budgets.depth, 128) else {
                    throw environmentFailure(.resourceExhausted, "Environment group nesting budget exhausted", at: i)
                }
            case "}":
                guard braces > 0 else { throw environmentFailure(.invalidSyntax, "Unbalanced environment cell group", at: i) }
                braces -= 1
            case "\\\\", "\\cr", "&":
                guard exposed() else { break }
                lines.append((rowStart..<i, tokens[i].range.lowerBound))
                guard lines.count <= TableContract.maximumRows else {
                    throw environmentFailure(.resourceExhausted, "Table dimension/cell budget exhausted", at: i)
                }
                rowStart = i + 1
            default: break
            }
            i += 1
        }
        // The final row ended in \\: no row of its own.
        if let last = lines.last, (last.0).allSatisfy({ tokens[$0].isSpace }) { lines.removeLast() }

        var cells: [[DiagramCellPlan]] = []
        for (index, line) in lines.enumerated() {
            var row: [DiagramCellPlan] = []
            var cellStart = line.0.lowerBound, j = line.0.lowerBound
            var level = 0, nested = 0
            func visible(_ k: Int) -> Bool { level == 0 && nested == 0 && !tokens[k].isSpace }
            func track(_ k: Int) throws {
                switch text(at: k) {
                case "{": level += 1
                case "}": level -= 1
                case "\\begin": nested += 1
                case "\\end": nested -= 1
                default: break
                }
            }
            while j < line.0.upperBound {
                guard visible(j), text(at: j) == "@" else { try track(j); j += 1; continue }
                row.append(.object(cellStart..<j))
                let at = j
                j += 1
                while j < line.0.upperBound, tokens[j].isSpace { j += 1 }
                guard j < line.0.upperBound else { throw environmentFailure(.invalidSyntax, "Expected one of \"<>AV=|.\" after @", at: at) }
                let symbol = text(at: j)
                let arrow: ExtensibleArrow?
                switch symbol {
                case ">": arrow = .cdrightarrow
                case "<": arrow = .cdleftarrow
                case "A": arrow = .cduparrow
                case "V": arrow = .cddownarrow
                case "=": arrow = .cdlongequal
                case "|": arrow = .cdvert
                case ".": arrow = nil
                default: throw environmentFailure(.invalidSyntax, "Expected one of \"<>AV=|.\" after @", at: j)
                }
                var labels: [Range<Int>] = []
                if "<>AV".contains(symbol) {
                    // Two labels, each up to the next exposed arrow character.
                    for _ in 0..<2 {
                        let start = j + 1
                        var k = start
                        while true {
                            guard k < line.0.upperBound else {
                                throw environmentFailure(.invalidSyntax, "Missing a " + symbol + " character to complete a CD arrow.", at: j)
                            }
                            if visible(k) {
                                if text(at: k) == symbol { break }
                                if text(at: k) == "@" {
                                    throw environmentFailure(.invalidSyntax, "Missing a " + symbol + " character to complete a CD arrow.", at: k)
                                }
                            }
                            try track(k); k += 1
                        }
                        labels.append(start..<k); j = k
                    }
                }
                row.append(.arrow(arrow, labels: labels, at: at, end: j + 1))
                j += 1; cellStart = j
            }
            if index.isMultiple(of: 2) { row.append(.object(cellStart..<line.0.upperBound)) }
            else if !row.isEmpty { row.removeFirst() }
            guard row.count <= TableContract.maximumColumns else {
                throw environmentFailure(.resourceExhausted, "Table dimension/cell budget exhausted", at: line.0.lowerBound)
            }
            cells.append(row)
        }
        let columns = cells.map(\.count).max() ?? 0
        guard cells.count * max(columns, 1) <= min(TableContract.maximumCells, request.budgets.nodes) else {
            throw environmentFailure(.resourceExhausted, "Table dimension/cell budget exhausted", at: bodyStart)
        }
        // The shared table planner sees one window per cell.
        let rows = cells.map { $0.map { cell -> Range<Int> in
            switch cell {
            case .object(let window): window
            case .arrow(_, _, let at, let end): at..<end
            }
        } }
        var windows = EnvironmentWindows(rows: rows, rowEnds: lines.map(\.1), afterEnd: after, endOffset: endOffset)
        windows.endCommandRange = endCommand; windows.endNameRange = endName
        windows.diagram = cells
        return windows
    }

    /// cd.ts cdArrow: a horizontal arrow stretches over its labels like
    /// \xrightarrow; a vertical one is \Big of its arrow with a label on
    /// either side; `@.` is an empty cell.
    func diagramArrow(_ arrow: ExtensibleArrow?, labels: [NodeID], at: Int, end: Int) throws -> NodeID {
        let source = request.sources.primary
        let start = tokens[at].range.lowerBound, stop = tokens[end - 1].range.upperBound
        let span = try source.span(start..<stop)
        guard let arrow else {
            return try builder.append(.row([]), origin: .init(spans: [span], recipeID: "cd-empty"))
        }
        if let delimiter = arrow.verticalDelimiter {
            guard let definition = registry.delimiterDefinition(for: delimiter),
                  let big = registry.fixedDelimiterCommand(for: "\\Big") else {
                throw failure(.resourceMismatch, "Diagram arrow delimiter is missing from selection")
            }
            let base = try delimiterAtom(definition, start..<stop, side: .fixed, atomClass: big.atomClass,
                                         size: .fixed(command: "\\Big", size: big.size))
            // `@|` is \Big\Vert alone, with no labels.
            guard !labels.isEmpty else { return base }
            return try builder.append(.scripts(base: base, lower: labels.first, upper: labels.count > 1 ? labels[1] : nil, placement: .side),
                origin: .init(spans: [span], recipeID: "cd-arrow:" + arrow.rawValue), arrow: arrow)
        }
        let base = try builder.append(.row([]), origin: .init(spans: [try source.span(start..<start)], recipeID: "x-arrow-base"))
        let upper = try labels.first ?? builder.append(.row([]), origin: .init(spans: [span], recipeID: "cd-label"))
        return try builder.append(.scripts(base: base, lower: labels.count > 1 ? labels[1] : nil, upper: upper, placement: .limits),
            origin: .init(spans: [span], recipeID: "cd-arrow:" + arrow.rawValue), arrow: arrow)
    }
}
