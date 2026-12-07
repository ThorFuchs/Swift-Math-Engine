import RhoeMathModel
import RhoeMathFontData

extension Worker {
    /// Adapter over E's actual validated logical table; no source inspection.
    func table(_ node: NotationNode, rows: [[NodeID]], intent: TableIntent,
               style: Style, boxes: [NodeID: Box], nodes: [NodeID: NotationNode],
               decorationBudget: inout TableDecorationBudget) throws -> Box {
        guard metrics.context.usesTableContract,
              metrics.tableSelection?.environments.contains(intent.environment) == true,
              metrics.context.admitsTableEnvironment(intent.environment) else {
            throw unsupported(node, "Table environment requires its matching explicit finite preparation selection")
        }
        try TableContract.validate(rows: rows, intent: intent, budgets: request.notation.budgets)
        let displayPolicy = try compatibilityDisplayPolicy(node, intent: intent)
        let em = nominal * style.multiplier
        guard em.isFinite, em > 0 else { throw ContractError.limitExceeded("Invalid table style scale") }
        let columns = intent.columnAlignments.count
        let stretch = intent.isCases ? 1.2 : (intent.isSmall ? 0.5 : intent.stretch?.value ?? 1)
        // Pinned ptPerEm=10; row struts use the table's outer style em while
        // cells have already been measured in the absolute forced cell style.
        let skip = 1.2 * stretch * em
        let halfGap = intent.isSmall ? 0.2778 * 0.7 * nominal : 0.5 * em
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
        let stretchAuthoring = metrics.context.usesAuthoringStretchContract
        var horizontalDashed: [Bool] = [], verticalDashed: [Bool] = []
        if let authoring = intent.authoring {
            guard metrics.context.usesAuthoringContract, metrics.authoringSelection != nil else {
                throw unsupported(node, "Table authoring requires its exact released selection")
            }
            rowGaps = Array(repeating: 0, count: rows.count)
            horizontal = Array(repeating: 0, count: rows.count + 1)
            vertical = Array(repeating: 0, count: columns + 1)
            for distance in authoring.rowDistances {
                guard distance.length.value >= 0 || stretchAuthoring else {
                    throw Unsupported(message: "Negative row distance is reserved in authoring primary", spans: distance.origin.spans)
                }
                let converted: Double
                switch distance.length.unit {
                case .pt: converted = try ExplicitSpaceGeometry.texPoints(distance.length.value, nominal: nominal)
                case .em: converted = try ExplicitSpaceGeometry.textEm(distance.length.value, nominal: nominal)
                case .ex: converted = try ExplicitSpaceGeometry.textEx(distance.length.value, nominal: nominal)
                default:
                    guard let unit = FeatureLengthUnit(rawValue: distance.length.unit.rawValue) else { throw ContractError.invalid("Unknown table unit") }
                    converted = try FeatureGeometry.lengthPoints(.init(value: distance.length.value, unit: unit), nominal: nominal, style: style)
                }
                if stretchAuthoring && distance.length.value != 0 && converted == 0 {
                    throw ContractError.limitExceeded("Nonzero authored row distance converted to zero")
                }
                rowGaps[distance.row] = converted
            }
            for rule in authoring.horizontalRules {
                guard stretchAuthoring || (rule.style == .solid && horizontal[rule.boundary] == 0) else {
                    throw Unsupported(message: "Dashed/repeated horizontal rules are reserved in authoring primary", spans: rule.origin.spans)
                }
                horizontal[rule.boundary] += 1
                horizontalDashed.append(rule.style == .dashed)
            }
            for rule in authoring.verticalRules {
                guard stretchAuthoring || (rule.style == .solid && vertical[rule.boundary] == 0) else {
                    throw Unsupported(message: "Dashed/repeated vertical rules are reserved in authoring primary", spans: rule.origin.spans)
                }
                vertical[rule.boundary] += 1
                verticalDashed.append(rule.style == .dashed)
            }
        }
        do {
            let geometry = try TableLayoutGeometry.measure(cells, alignmentFractions: alignments,
                beforeGaps: before, afterGaps: after, strutHeight: 0.7 * skip, strutDepth: 0.3 * skip,
                axis: style.parameters.axis * em,
                interRowDepth: (intent.isAlignment || intent.environment == .gathered || displayPolicy?.addsJot == true) ? 0.3 * em : 0,
                rowGaps: rowGaps, horizontalRuleCounts: horizontal, verticalRuleCounts: vertical,
                ruleThickness: metrics.context.usesAuthoringContract
                    ? max(style.parameters.arrayRuleWidth, AuthoringContract.minimumRuleThickness) * em : 0,
                repeatedHorizontalSeparation: metrics.context.usesAuthoringContract ? 0.25 * em : 0,
                repeatedVerticalSeparation: metrics.context.usesAuthoringContract ? style.parameters.doubleRuleSep * em : 0,
                tableNode: node.id,
                maximumRules: metrics.context.usesAuthoringContract ? AuthoringContract.maximumRuleRecords : 0,
                maximumRulesPerBoundary: metrics.context.usesAuthoringContract ? AuthoringContract.maximumRulesPerBoundary : 0,
                horizontalDashed: stretchAuthoring ? horizontalDashed : [],
                verticalDashed: stretchAuthoring ? verticalDashed : [],
                endpointDash: stretchAuthoring ? ExplicitSpaceGeometry.texPoints(4, nominal: nominal) : 0,
                remainingDecorationOperations: stretchAuthoring ? decorationBudget.remaining : nil,
                maximumCells: min(TableContract.maximumCells, request.notation.budgets.nodes),
                maximumOperations: request.notation.budgets.drawOperations)
            if stretchAuthoring { try decorationBudget.charge(geometry.decorationOperations) }
            guard !intent.rowTags.isEmpty else { return geometry.box }
            let labels = try intent.rowTags.map { tag -> (TableRowTag, Box) in
                guard let label = boxes[tag.label] else { throw ContractError.invalid("Missing equation label") }
                return (tag, label)
            }
            let labelWidth = labels.map { $0.1.width }.max() ?? 0
            let left = intent.tagsOnLeft == true
            if let width = request.equationWidth, EquationWidthPlacement.isRoot(node.id, root:request.notation.draft.root, nodes:nodes) {
                let body = EquationWidthPlacement.Extent(width:geometry.box.width, minX:geometry.box.ink?.minX ?? 0, maxX:geometry.box.ink?.maxX ?? geometry.box.width)
                let extents = labels.map { EquationWidthPlacement.Extent(width:$0.1.width, minX:$0.1.ink?.minX ?? 0, maxX:$0.1.ink?.maxX ?? $0.1.width) }
                let placement = try EquationWidthPlacement.plan(width:width.value, body:body, labels:extents, left:left, gap:em)
                var result = Box(); result.add(geometry.box, x:placement.bodyX, y:0)
                for (index, item) in labels.enumerated() { result.add(item.1, x:placement.labelsX[index], y:geometry.rowBaselines[item.0.row]) }
                result.width = width.value
                return result
            }
            var result = Box()
            result.add(geometry.box, x: left ? labelWidth + em : 0, y: 0)
            for (tag, label) in labels {
                let x = left ? labelWidth - label.width : geometry.box.width + em + labelWidth - label.width
                result.add(label, x: x, y: geometry.rowBaselines[tag.row])
            }
            result.width = geometry.box.width + em + labelWidth
            return result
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
            if r + 1 < rows.count { depth += interRowDepth }
            total += height
            positions.append(total); heights.append(height); depths.append(depth)
            residuals.append(residual)
            total += depth + residual
            guard total.isFinite else { throw ContractError.limitExceeded("Nonfinite table vertical extent") }
            try appendHorizontalBoundary(r + 1)
        }
        guard total >= 0 else { throw Unavailable.negativeLogicalExtent }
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
        result.height = max(0, offset); result.depth = max(0, total - offset)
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
        // Table decorations contribute paint/ink, not a second content extent.
        // Keep shared addRule semantics for fractions/other callers unchanged.
        result.height = logicalHeight; result.depth = logicalDepth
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
            case .paintedRule(let x, let y, let w, let h, _, _): coordinates = [x, y, w, h]
            case .radical(_, let em, let width, let x, let top, _): coordinates = [em, width, x, top]
            case .operatorPath(_, let middle, let em, let x, let top, _): coordinates = [middle, em, x, top]
            case .featurePath(let path, _): coordinates = [path.scaleX, path.scaleY, path.x, path.top, path.clip.minX, path.clip.minY, path.clip.maxX, path.clip.maxY]
            case .polygon(let points, let x, let y, _): coordinates = [x, y] + points.flatMap { [$0.x.value, $0.y.value] }
            }
            guard coordinates.allSatisfy(\.isFinite) else { throw ContractError.limitExceeded("Nonfinite table primitive") }
        }
    }
}
