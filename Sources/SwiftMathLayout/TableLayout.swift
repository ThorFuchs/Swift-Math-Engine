import SwiftMathModel
import SwiftMathFontData

extension Worker {
    /// Adapter over E's actual validated logical table; no source inspection.
    /// A table whose rows end with equation labels: the body centred between
    /// two label columns, each label flush right on its row's baseline.
    func table(_ node: NotationNode, rows: [[NodeID]], intent: TableIntent,
               style: Style, boxes: [NodeID: Box], nodes: [NodeID: NotationNode],
               decorationBudget: inout TableDecorationBudget) throws -> Box {
        guard let labelIDs = intent.labels(rows) else {
            return try tableBody(node, rows: rows, intent: intent, style: style, boxes: boxes, nodes: nodes,
                                 decorationBudget: &decorationBudget).box
        }
        try TableContract.validate(rows: rows, intent: intent, budgets: request.notation.budgets)
        let labels = try labelIDs.map { id -> Box in
            guard let box = boxes[id] else { throw ContractError.invalid("Missing validated table label box") }
            return box
        }
        let body: Box, baselines: [Double]
        if intent.environment == .tagged {
            guard let id = rows.first?.first, let box = boxes[id] else { throw ContractError.invalid("Missing tagged formula box") }
            body = box; baselines = [0]
        } else {
            (body, baselines) = try tableBody(node, rows: rows, intent: intent, style: style, boxes: boxes, nodes: nodes,
                                              decorationBudget: &decorationBudget)
        }
        let labelWidth = labels.map(\.width).max() ?? 0, gap = nominal * style.multiplier
        var result = Box()
        // The body is centred between two label columns; with fleqn it starts
        // the line (after the labels, with leqno). Labels stand at the right
        // edge, or with leqno at the left one.
        let layout = settings
        result.width = (layout.fleqn ? 1 : 2) * (labelWidth + gap) + body.width
        result.add(body, x: layout.fleqn && !layout.leqno ? 0 : labelWidth + gap, y: 0)
        for (label, baseline) in zip(labels, baselines) {
            result.add(label, x: layout.leqno ? 0 : result.width - label.width, y: baseline)
        }
        result.height = max(result.height, body.height); result.depth = max(result.depth, body.depth)
        return result
    }

    private func tableBody(_ node: NotationNode, rows labeledRows: [[NodeID]], intent: TableIntent,
               style: Style, boxes: [NodeID: Box], nodes: [NodeID: NotationNode],
               decorationBudget: inout TableDecorationBudget) throws -> (box: Box, baselines: [Double]) {
        let rows = intent.body(labeledRows)
        guard metrics.tableSelection?.environments.contains(intent.environment) == true,
              metrics.context.admitsTableEnvironment(intent.environment) else {
            throw unsupported(node, "Table environment requires its matching explicit finite preparation selection")
        }
        try TableContract.validate(rows: labeledRows, intent: intent, budgets: request.notation.budgets)
        let displayPolicy = try compatibilityDisplayPolicy(node, intent: intent)
        let em = nominal * style.multiplier
        guard em.isFinite, em > 0 else { throw ContractError.limitExceeded("Invalid table style scale") }
        let columns = intent.columnAlignments.count
        let stretch = intent.stretch
        // Pinned ptPerEm=10; row struts use the table's outer style em while
        // cells have already been measured in the absolute forced cell style.
        // cd.ts: a 3ex baselineskip and a quarter em on either side of each column.
        let diagram = intent.environment == .cd
        let skip = diagram ? 3 * style.parameters.xHeight * em : 1.2 * stretch * em
        let halfGap = intent.isSmall ? 0.2778 * 0.7 * nominal : (diagram ? 0.25 : 0.5) * em
        var before = Array(repeating: halfGap, count: columns)
        var after = Array(repeating: halfGap, count: columns)
        if columns > 0 {
            if intent.isAlignment {
                before = Array(repeating: 0, count: columns)
                after = Array(repeating: 0, count: columns)
                if intent.environment == .aligned || displayPolicy?.hasInterpairGap == true {
                    // No gap inside an r/l anchor pair; one literal outer em
                    // before each following pair. Cell-prefix glue is already
                    // encoded by B's actual ordinary group, never guessed here.
                    for c in 0..<columns where c > 0 && c.isMultiple(of: 2) { before[c] = em }
                }
            } else if intent.isCases {
                before = Array(repeating: 0, count: columns)
                after = Array(repeating: 0, count: columns)
                if columns == 2 { after[0] = em }
            } else if !intent.isArray {
                before[0] = 0; after[columns - 1] = 0
            }
        }
        let alignments = intent.columnAlignments.map { alignment -> Double in
            switch alignment { case .left: 0; case .center: 0.5; case .right: 1 }
        }
        let cells = try rows.map { row in
            try row.map { id -> Box in
                guard let box = boxes[id] else { throw ContractError.invalid("Missing validated table cell box") }
                if let actual = nodes[id] { try requireNonnegativeIntrinsic(box, node: actual) }
                return box
            }
        }
        var rowGaps: [Double] = [], horizontal: [Int] = [], vertical: [Int] = []
        var horizontalDashed: [Bool] = [], verticalDashed: [Bool] = []
        if let authoring = intent.authoring {
            guard metrics.authoringSelection != nil else {
                throw unsupported(node, "Table authoring requires its exact released selection")
            }
            rowGaps = Array(repeating: 0, count: rows.count)
            horizontal = Array(repeating: 0, count: rows.count + 1)
            vertical = Array(repeating: 0, count: columns + 1)
            for distance in authoring.rowDistances {
                let converted: Double
                switch distance.length.unit {
                case .pt: converted = try ExplicitSpaceGeometry.texPoints(distance.length.value, nominal: nominal)
                case .em: converted = try ExplicitSpaceGeometry.textEm(distance.length.value, nominal: nominal, style: style)
                case .ex: converted = try ExplicitSpaceGeometry.textEx(distance.length.value, nominal: nominal, style: style)
                }
                if distance.length.value != 0 && converted == 0 {
                    throw ContractError.limitExceeded("Nonzero authored row distance converted to zero")
                }
                rowGaps[distance.row] = settings.capped(converted, em: nominal * style.multiplier)
            }
            for rule in authoring.horizontalRules {
                horizontal[rule.boundary] += 1
                horizontalDashed.append(rule.style == .dashed)
            }
            for rule in authoring.verticalRules {
                vertical[rule.boundary] += 1
                verticalDashed.append(rule.style == .dashed)
            }
        }
        do {
            let geometry = try TableLayoutGeometry.measure(cells, alignmentFractions: alignments,
                beforeGaps: before, afterGaps: after, strutHeight: 0.7 * skip, strutDepth: 0.3 * skip,
                axis: style.parameters.axis * em,
                interRowDepth: (intent.isAlignment || intent.environment == .gathered || diagram || displayPolicy?.addsJot == true) ? 0.3 * em : 0,
                trailingEmptyRow: diagram,
                rowGaps: rowGaps, horizontalRuleCounts: horizontal, verticalRuleCounts: vertical,
                ruleThickness: settings.rule(style.parameters.arrayRuleWidth * em, em: em),
                repeatedHorizontalSeparation: 0.25 * em,
                repeatedVerticalSeparation: style.parameters.doubleRuleSep * em,
                tableNode: node.id,
                maximumRules: AuthoringContract.maximumRuleRecords,
                maximumRulesPerBoundary: AuthoringContract.maximumRulesPerBoundary,
                horizontalDashed: horizontalDashed,
                verticalDashed: verticalDashed,
                endpointDash: ExplicitSpaceGeometry.texPoints(4, nominal: nominal),
                remainingDecorationOperations: decorationBudget.remaining,
                maximumCells: min(TableContract.maximumCells, request.notation.budgets.nodes),
                maximumOperations: request.notation.budgets.drawOperations)
            try decorationBudget.charge(geometry.decorationOperations)
            return (geometry.box, geometry.rowBaselines)
        } catch TableLayoutGeometry.Unavailable.zeroRuleExtent {
            let spans = (intent.authoring?.horizontalRules ?? []).flatMap { $0.origin.spans }
                + (intent.authoring?.verticalRules ?? []).flatMap { $0.origin.spans }
            throw Unsupported(message: "Authored rule has zero effective physical span", spans: spans)
        } catch TableLayoutGeometry.Unavailable.negativeLogicalExtent {
            throw unsupported(node, "Signed table extent cannot be represented by public formula metrics")
        }
    }
}

/// C-owned numerical placement of already measured cell boxes, in drawing points.
/// This contains no source/environment model. The E-admitted table adapter supplies
/// style/column/gap policy; each cell has already been laid out as its own math list.
struct TableLayoutGeometry {
    enum Unavailable: Error {
        case zeroRuleExtent
        case negativeLogicalExtent
    }
    struct CellPlacement {
        let row, column: Int
        let x, y: Double
    }

    let box: Box
    let rowHeights, rowDepths, rowBaselines: [Double]
    let rowResidualGaps: [Double]
    let columnWidths, columnOrigins: [Double]
    let placements: [CellPlacement]
    let decorationOperations: Int

    /// Pinned array.ts: row struts, common baselines, column maxima, then axis centering.
    /// Fractions 0/.5/1 mean l/c/r. Before/after gaps are per physical column, including
    /// any explicit exterior padding. No implicit atom glue is added between cells.
    static func measure(_ rows: [[Box]], alignmentFractions: [Double],
                        beforeGaps: [Double], afterGaps: [Double],
                        strutHeight: Double, strutDepth: Double, axis: Double,
                        interRowDepth: Double = 0,
                        trailingEmptyRow: Bool = false,
                        rowGaps: [Double] = [],
                        horizontalRuleCounts: [Int] = [], verticalRuleCounts: [Int] = [],
                        ruleThickness: Double = 0,
                        repeatedHorizontalSeparation: Double = 0,
                        repeatedVerticalSeparation: Double = 0,
                        tableNode: NodeID? = nil,
                        maximumRules: Int = 0, maximumRulesPerBoundary: Int = 0,
                        horizontalDashed: [Bool] = [], verticalDashed: [Bool] = [],
                        endpointDash: Double = 0, remainingDecorationOperations: Int? = nil,
                        maximumCells: Int, maximumOperations: Int) throws -> Self {
        let columns = alignmentFractions.count
        guard maximumCells > 0, maximumOperations >= 0,
              rows.count <= maximumCells, columns <= maximumCells,
              beforeGaps.count == columns, afterGaps.count == columns,
              alignmentFractions.allSatisfy({ $0 == 0 || $0 == 0.5 || $0 == 1 }),
              [strutHeight, strutDepth, axis, interRowDepth].allSatisfy({ $0.isFinite && $0 >= 0 }),
              beforeGaps.allSatisfy({ $0.isFinite && $0 >= 0 }),
              afterGaps.allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            throw ContractError.invalid("Invalid finite table geometry policy")
        }
        guard maximumRules >= 0, maximumRulesPerBoundary >= 0,
              (rowGaps.isEmpty || rowGaps.count == rows.count), rowGaps.allSatisfy(\.isFinite),
              (horizontalRuleCounts.isEmpty || horizontalRuleCounts.count == rows.count + 1),
              (verticalRuleCounts.isEmpty || verticalRuleCounts.count == columns + 1),
              horizontalRuleCounts.allSatisfy({ $0 >= 0 }), verticalRuleCounts.allSatisfy({ $0 >= 0 }),
              [ruleThickness, repeatedHorizontalSeparation, repeatedVerticalSeparation]
                .allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            throw ContractError.invalid("Invalid finite table authoring geometry")
        }
        // Counts are checked before receipt arrays or rule loops are allocated.
        var ruleOperations = 0
        for count in horizontalRuleCounts + verticalRuleCounts {
            guard count <= maximumRulesPerBoundary, count <= maximumRules - ruleOperations,
                  count <= maximumOperations - ruleOperations else {
                throw ContractError.limitExceeded("Table rule operation budget")
            }
            ruleOperations += count
        }
        if ruleOperations > 0 {
            guard ruleThickness > 0, tableNode != nil else {
                throw ContractError.invalid("Rules need positive thickness and their real table owner")
            }
        }
        let horizontalCountTotal = horizontalRuleCounts.reduce(0, +)
        let verticalCountTotal = verticalRuleCounts.reduce(0, +)
        guard (horizontalDashed.isEmpty || horizontalDashed.count == horizontalCountTotal),
              (verticalDashed.isEmpty || verticalDashed.count == verticalCountTotal),
              remainingDecorationOperations == nil || remainingDecorationOperations! >= 0,
              !(horizontalDashed.contains(true) || verticalDashed.contains(true)) || remainingDecorationOperations != nil else {
            throw ContractError.invalid("Invalid selected decoration plan policy")
        }
        if rows.isEmpty {
            guard columns == 0 else { throw ContractError.invalid("Empty table has no effective columns") }
            guard ruleOperations == 0 else { throw Unavailable.zeroRuleExtent }
            return .init(box: Box(), rowHeights: [], rowDepths: [], rowBaselines: [],
                         rowResidualGaps: [], columnWidths: [], columnOrigins: [], placements: [], decorationOperations: 0)
        }
        guard columns > 0 else { throw ContractError.invalid("Nonempty table needs a column") }

        var cells = 0, operations = ruleOperations
        // Validate dimensions/counts before allocating the receipt or emitting operations.
        // Subtraction against the remaining allowance avoids an overflowing grid product.
        for row in rows {
            guard !row.isEmpty, row.count <= columns, row.count <= maximumCells - cells else {
                throw ContractError.limitExceeded("Table cell/dimension budget")
            }
            cells += row.count
            for cell in row {
                guard cell.primitives.count <= maximumOperations - operations else {
                    throw ContractError.limitExceeded("Table primitive budget")
                }
                operations += cell.primitives.count
                try finite(cell)
            }
        }
        var heights: [Double] = [], depths: [Double] = [], positions: [Double] = [], residuals: [Double] = []
        var horizontalPositions: [Double] = []
        var widths = Array(repeating: 0.0, count: columns)
        heights.reserveCapacity(rows.count); depths.reserveCapacity(rows.count); positions.reserveCapacity(rows.count)
        residuals.reserveCapacity(rows.count)
        var total = 0.0
        // These are numerical boundary counts, not a second logical table model.
        // E's typed adapter supplies only validated ordered finite metadata.
        func horizontalCount(_ boundary: Int) -> Int {
            horizontalRuleCounts.isEmpty ? 0 : horizontalRuleCounts[boundary]
        }
        func verticalCount(_ boundary: Int) -> Int {
            verticalRuleCounts.isEmpty ? 0 : verticalRuleCounts[boundary]
        }
        func appendHorizontalBoundary(_ boundary: Int) throws {
            for i in 0..<horizontalCount(boundary) {
                if i > 0 { total += repeatedHorizontalSeparation }
                guard total.isFinite else { throw ContractError.limitExceeded("Nonfinite repeated horizontal extent") }
                horizontalPositions.append(total)
            }
        }
        try appendHorizontalBoundary(0)
        for (r, row) in rows.enumerated() {
            var height = strutHeight, depth = strutDepth
            for (c, cell) in row.enumerated() {
                height = max(height, cell.height); depth = max(depth, cell.depth)
                widths[c] = max(widths[c], cell.width)
            }
            var residual = rowGaps.isEmpty ? 0 : rowGaps[r]
            if residual > 0 {
                let minimumDepth = strutDepth + residual
                guard minimumDepth.isFinite else { throw ContractError.limitExceeded("Nonfinite positive row distance") }
                depth = max(depth, minimumDepth)
                residual = 0
            }
            if r + 1 < rows.count || trailingEmptyRow { depth += interRowDepth }
            total += height
            positions.append(total); heights.append(height); depths.append(depth)
            residuals.append(residual)
            total += depth + residual
            guard total.isFinite else { throw ContractError.limitExceeded("Nonfinite table vertical extent") }
            try appendHorizontalBoundary(r + 1)
        }
        guard total >= 0 else { throw Unavailable.negativeLogicalExtent }
        // cd.ts ends every line with a new row, so a diagram closes with an
        // empty one: it counts in the axis centering but holds no box.
        let contentBottom = total
        if trailingEmptyRow { total += strutHeight + strutDepth }
        let offset = total / 2 + axis
        guard offset.isFinite else { throw ContractError.limitExceeded("Nonfinite table axis placement") }
        let baselines = positions.map { offset - $0 }
        var origins: [Double] = []; origins.reserveCapacity(columns)
        var verticalPositions: [Double] = []
        var width = 0.0
        func appendVerticalBoundary(_ boundary: Int) throws {
            for i in 0..<verticalCount(boundary) {
                if i > 0 { width += repeatedVerticalSeparation }
                guard width.isFinite else { throw ContractError.limitExceeded("Nonfinite repeated vertical extent") }
                verticalPositions.append(width)
            }
        }
        for c in 0..<columns {
            try appendVerticalBoundary(c)
            width += beforeGaps[c]; origins.append(width)
            width += widths[c]; width += afterGaps[c]
            guard width.isFinite else { throw ContractError.limitExceeded("Nonfinite table horizontal extent") }
        }
        try appendVerticalBoundary(columns)
        if (!horizontalPositions.isEmpty && width <= 0) || (!verticalPositions.isEmpty && total <= 0) {
            throw Unavailable.zeroRuleExtent
        }
        // Whole ordered expansion is planned before any segment emission or
        // expanded primitive reserve. Child costs are local; global debits count
        // only each newly authored rectangle, including solids, once.
        let cellOperations = operations - ruleOperations
        var plans: [EndpointDashGeometry?] = []
        var expandedRules = ruleOperations
        // Avoid instantiating a decoration plan for the common no-rule table.
        // Validation above still checks the supplied budget; with zero rules,
        // operations already equals cellOperations and expandedRules is zero.
        if let remainingDecorationOperations, ruleOperations > 0 {
            var remaining = min(remainingDecorationOperations, AuthoringContract.maximumTableDecorationOperations,
                                maximumOperations - cellOperations)
            plans.reserveCapacity(ruleOperations) // At most the checked logical rule count.
            expandedRules = 0
            for index in 0..<ruleOperations {
                let isHorizontal = index < horizontalCountTotal
                let localIndex = isHorizontal ? index : index - horizontalCountTotal
                let dashed = isHorizontal
                    ? (!horizontalDashed.isEmpty && horizontalDashed[localIndex])
                    : (!verticalDashed.isEmpty && verticalDashed[localIndex])
                let plan: EndpointDashGeometry?
                if dashed {
                    plan = try EndpointDashGeometry.plan(extent: isHorizontal ? width : total,
                        targetDash: endpointDash, maximumOperations: remaining)
                } else { plan = nil }
                let cost = plan?.count ?? 1
                guard cost <= remaining else { throw ContractError.limitExceeded("Whole table decoration budget") }
                remaining -= cost; expandedRules += cost; plans.append(plan)
            }
            operations = cellOperations + expandedRules
        }
        var result = Box(), placements: [CellPlacement] = []
        result.primitives.reserveCapacity(operations); placements.reserveCapacity(cells)
        for (r, row) in rows.enumerated() {
            for (c, cell) in row.enumerated() {
                let x = origins[c] + alignmentFractions[c] * (widths[c] - cell.width)
                let y = baselines[r]
                guard x.isFinite, y.isFinite else { throw ContractError.limitExceeded("Nonfinite table cell placement") }
                result.add(cell, x: x, y: y)
                placements.append(.init(row: r, column: c, x: x, y: y))
            }
        }
        result.width = width
        // Struts are logical geometry, not ink and not extra drawing operations.
        result.height = max(0, offset); result.depth = max(0, contentBottom - offset)
        if residuals.contains(where: { $0 < 0 }) {
            // Signed residuals move subsequent rows/the logical terminal position;
            // they do not erase the actual row-strut extents at those baselines.
            for r in rows.indices {
                result.height = max(result.height, heights[r] + baselines[r])
                result.depth = max(result.depth, depths[r] - baselines[r])
            }
        }
        let logicalHeight = result.height, logicalDepth = result.depth
        if let tableNode {
            for (index, position) in horizontalPositions.enumerated() {
                if !plans.isEmpty, let plan = plans[index] {
                    for i in 0..<plan.count {
                        let segment = try plan.segment(i)
                        result.addRule(x: segment.start, y: offset - position,
                            width: segment.length, height: ruleThickness, node: tableNode)
                    }
                } else {
                    result.addRule(x: 0, y: offset - position, width: width, height: ruleThickness, node: tableNode)
                }
            }
            for (index, position) in verticalPositions.enumerated() {
                if !plans.isEmpty, let plan = plans[horizontalCountTotal + index] {
                    for i in 0..<plan.count {
                        let segment = try plan.segment(i)
                        let y = offset - total + segment.start
                        guard y.isFinite, y + segment.length > y else {
                            throw ContractError.limitExceeded("Unrepresentable vertical endpoint segment")
                        }
                        result.addRule(x: position - ruleThickness / 2, y: y,
                            width: ruleThickness, height: segment.length, node: tableNode)
                    }
                } else {
                    result.addRule(x: position - ruleThickness / 2, y: offset - total,
                                   width: ruleThickness, height: total, node: tableNode)
                }
            }
        }
        // Table decorations contribute paint/ink, not a second content extent,
        // except array.ts's hlines: they are vlist children, so a rule at an
        // edge adds its thickness to the table's height or depth.
        result.height = logicalHeight; result.depth = logicalDepth
        for position in horizontalPositions {
            result.height = max(result.height, offset - position + ruleThickness)
            result.depth = max(result.depth, position - offset)
        }
        // Defaults intentionally seal the table as one ordinary atom: no fragments,
        // classless-middle barrier or italic correction leaks through its cells.
        try finite(result)
        return .init(box: result, rowHeights: heights, rowDepths: depths, rowBaselines: baselines, rowResidualGaps: residuals,
                     columnWidths: widths, columnOrigins: origins, placements: placements, decorationOperations: expandedRules)
    }

    private static func finite(_ box: Box) throws {
        var values = [box.width, box.height, box.depth, box.italic]
        if let ink = box.ink { values += [ink.minX, ink.minY, ink.maxX, ink.maxY] }
        guard values.allSatisfy(\.isFinite) else { throw ContractError.limitExceeded("Nonfinite table cell bounds") }
        for primitive in box.primitives {
            let coordinates: [Double]
            switch primitive {
            case .glyph(_, _, let size, let x, let y, _): coordinates = [size, x, y]
            case .rule(let x, let y, let w, let h, _): coordinates = [x, y, w, h]
            case .radical(_, let em, let width, let x, let top, let extra, _): coordinates = [em, width, x, top, extra]
            case .operatorPath(_, let middle, let em, let x, let top, _): coordinates = [middle, em, x, top]
            case .beginPaint, .endPaint, .endMirror: coordinates = []
            case .beginMirror(let axis): coordinates = [axis]
            case .polygon(let values, _): coordinates = values
            case .featurePath(let path, _): coordinates = [path.scaleX, path.scaleY, path.x, path.top, path.clip.minX, path.clip.minY, path.clip.maxX, path.clip.maxY]
            }
            guard coordinates.allSatisfy(\.isFinite) else { throw ContractError.limitExceeded("Nonfinite table primitive") }
        }
    }
}
