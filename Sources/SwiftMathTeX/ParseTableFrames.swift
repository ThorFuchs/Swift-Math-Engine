// Request-owned table continuations. MIT attribution: TeXLexer.swift.
import SwiftMathModel

struct TeXEnvironmentPlan {
    let environment: TableEnvironment
    let preamble: [TableColumnAlignment]
    let singleAlignment: TableColumnAlignment?
    let alignmentPairs: Int?
    let plan: EnvironmentWindows
    let start: Int
    let rootRecipe: String
    let depth: Int
    let displayProvenance: DisplayEnvironmentProvenance?
    let ownsEnvironment: Bool
    var arrayStretch: Double? = nil
}

struct TeXTableLowering {
    let columns: Int
    let delimiters: (String, String)?
    let owner: NodeID?
}

final class TeXEnvironmentFrame: TeXParseFrame {
    let depth: Int
    let primitive: Bool
    let substack: Bool
    let tagged: Bool
    private var spec: TeXEnvironmentPlan?
    private var lowering: TeXTableLowering?
    private var ownsEnvironment = false
    private var rows: [[NodeID]] = []
    private var row: [NodeID] = []
    private var r = 0, c = 0
    private var waiting = false, labeling = false
    /// A {CD} arrow's labels read so far.
    private var arrowLabels: [NodeID] = [], arrowLabeling = false
    init(depth: Int, primitive: Bool, substack: Bool = false, tagged: Bool = false) {
        self.depth = depth; self.primitive = primitive; self.substack = substack; self.tagged = tagged
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if spec == nil {
            let prepared = try tagged ? p.prepareTagged(depth: depth)
                : substack ? p.prepareSubstack(depth: depth, asPrimitiveArgument: primitive)
                : p.prepareEnvironment(depth: depth, asPrimitiveArgument: primitive)
            spec = prepared
            if prepared.ownsEnvironment { p.environmentStack.append(prepared.environment); ownsEnvironment = true }
            lowering = try p.prepareTableLowering(prepared)
        }
        guard let spec, let lowering else { throw ContractError.invalid("Missing table continuation plan") }
        if labeling {
            row.append(try m.takeNode()); labeling = false
            rows.append(row); row = []; r += 1; c = 0
        }
        if waiting {
            // Scheduling checked c < planned width <= effective columns;
            // row.count == c. The original planner checked dimensions/node work.
            let original = try m.takeNode(), window = spec.plan.rows[r][c]
            if spec.environment.isAlignment, !c.isMultiple(of: 2) {
                let at = window.lowerBound < p.tokens.count ? p.tokens[window.lowerBound].range.lowerBound : p.lexer.bytes.count
                let empty = try p.append(.row([]), at..<at, recipe: TableContract.alignmentPrefixRecipeID)
                let ordinary = try p.append(.group(empty), at..<at, recipe: TableContract.alignmentPrefixRecipeID)
                let body = p.span(of: original)
                row.append(try p.append(.row([ordinary, original]), body.start..<body.end, recipe: "table-aligned-cell"))
            } else { row.append(original) }
            c += 1; waiting = false
        }
        if arrowLabeling {
            arrowLabels.append(try m.takeNode()); arrowLabeling = false
        }
        while r < spec.plan.rows.count {
            if let diagram = spec.plan.diagram, c < diagram[r].count, case .arrow(let arrow, let labels, let at, let end) = diagram[r][c] {
                if arrowLabels.count < labels.count {
                    arrowLabeling = true
                    try m.descend(self, TeXEnvironmentCellFrame(window: labels[arrowLabels.count], depth: spec.depth)); return
                }
                row.append(try p.diagramArrow(arrow, labels: arrowLabels, at: at, end: end))
                arrowLabels = []; c += 1; continue
            }
            if c < spec.plan.rows[r].count {
                waiting = true
                try m.descend(self, TeXEnvironmentCellFrame(window: spec.plan.rows[r][c], depth: spec.depth)); return
            }
            while row.count < lowering.columns {
                let anchor = spec.plan.rowEnds[r]
                row.append(try p.append(.row([]), anchor..<anchor, recipe: TableContract.paddingRecipeID))
            }
            if let labels = spec.plan.labels {
                if let window = labels[r] {
                    labeling = true
                    try m.descend(self, TeXEnvironmentCellFrame(window: window, depth: spec.depth)); return
                }
                let anchor = spec.plan.rowEnds[r]
                row.append(try p.append(.row([]), anchor..<anchor, recipe: TableContract.paddingRecipeID))
            }
            // r < planned row count and rows.count == r before growth.
            rows.append(row); row = []; r += 1; c = 0
        }
        let table = try p.finishTableLowering(spec, lowering: lowering, rows: rows)
        restore(p); m.finishNode(table)
    }
    private func restore(_ p: CompatibilityParser) {
        if ownsEnvironment { p.environmentStack.removeLast(); ownsEnvironment = false }
    }
    func unwind(_ m: TeXParseMachine, error: inout any Error) { restore(m.parser) }
}

final class TeXEnvironmentCellFrame: TeXParseFrame {
    struct Saved {
        let cursor: Int
        let limit: Int
        let alphabet: MathAlphabet?
        let fences: [ParserFence]
    }
    let window: Range<Int>
    let depth: Int
    private var saved: Saved?
    init(window: Range<Int>, depth: Int) { self.window = window; self.depth = depth }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if saved == nil {
            saved = .init(cursor: p.cursor, limit: p.limit, alphabet: p.alphabet, fences: p.fences)
            p.cursor = window.lowerBound; p.limit = window.upperBound; p.alphabet = nil; p.fences = []
            try m.descend(self, TeXSequenceFrame(depth: depth + 1)); return
        }
        let body = try m.takeNode()
        restore(p); m.finishNode(body)
    }
    private func restore(_ p: CompatibilityParser) {
        if let saved {
            p.cursor = saved.cursor; p.limit = saved.limit; p.alphabet = saved.alphabet; p.fences = saved.fences
            self.saved = nil
        }
    }
    func unwind(_ m: TeXParseMachine, error: inout any Error) {
        if case ContractError.limitExceeded(let name) = error {
            error = m.parser.failure(.resourceExhausted, "Table cell notation budget exhausted: " + name)
        }
        restore(m.parser)
    }
}
