import SwiftMathModel

/// Finite native rule policy, not CSS raster equivalence. Flow/spacing constants
/// come from the pinned array source; dashed marks use an explicit native 3:3
/// thickness pattern, with the final mark clipped to the original span. No
/// pixel minimum, system stroke or increased logical advance is introduced.
enum OpenTypeTableRuleGeometry {
    static let revision = "W26.C.table-rules.v1"
    static let thicknessEm = 0.04
    static let horizontalRepeatGapEm = 0.25
    static let verticalRepeatGapEm = 0.2

    struct Stroke {
        let x, y, width, height: Double
        let horizontal: Bool
        let boundary, ordinal: Int
        let sourceRule: TableRule
    }

    static func counts(_ rules: [TableRule], boundaries: Int) throws -> [Int] {
        guard (1...(max(TableContract.maximumRows,TableContract.maximumColumns)+1)).contains(boundaries),
              rules.count <= AuthoringContract.maximumRuleRecords else {
            throw ContractError.limitExceeded("OpenType table rule records/boundaries")
        }
        var result = Array(repeating:0,count:boundaries), previous = -1
        for rule in rules {
            guard result.indices.contains(rule.boundary), rule.boundary >= previous else {
                throw ContractError.invalid("OpenType table rule lost original ordered boundary")
            }
            result[rule.boundary] += 1; previous = rule.boundary
            guard result[rule.boundary] <= AuthoringContract.maximumRulesPerBoundary else {
                throw ContractError.limitExceeded("OpenType table rules per boundary")
            }
        }
        return result
    }

    static func plan(table: OpenTypeTableGeometry.Plan, horizontal: [TableRule], vertical: [TableRule],
                     padding: Double, halfColumn: Double, thickness: Double, repeatGap: Double,
                     operationLimit: Int) throws -> [Stroke] {
        guard [padding,halfColumn,thickness,repeatGap].allSatisfy(\.isFinite),
              padding >= 0, halfColumn >= 0, thickness > 0, repeatGap >= 0,
              (0...AuthoringContract.maximumTableDecorationOperations).contains(operationLimit),
              horizontal.count <= AuthoringContract.maximumRuleRecords-vertical.count else {
            throw ContractError.limitExceeded("OpenType table rule geometry parameters")
        }
        let hcounts = try counts(horizontal,boundaries:table.rowBaselines.count+1)
        let vcounts = try counts(vertical,boundaries:table.columnWidths.count+1)
        guard table.horizontalRuleY.count == hcounts.count,
              zip(table.horizontalRuleY,hcounts).allSatisfy({ $0.0.count == $0.1 }),
              table.columnOrigins.count == table.columnWidths.count else {
            throw ContractError.invalid("OpenType table rule geometry requires exact source frame")
        }
        let width = table.advance+2*padding, height = table.frameTop-table.frameBottom
        guard width.isFinite, height.isFinite else { throw ContractError.limitExceeded("OpenType table rule frame overflow") }
        var strokes: [Stroke] = []
        func append(horizontal isHorizontal: Bool, rule: TableRule, ordinal: Int, x: Double, y: Double, length: Double) throws {
            guard length > 0 else {
                throw Unsupported(message:isHorizontal ? "Table horizontal rule has zero span":"Table vertical rule requires a positive signed source frame",spans:rule.origin.spans)
            }
            let count: Int, period: Double
            if rule.style == .solid { count = 1; period = length }
            else {
                period = 6*thickness
                let needed = (length/period).rounded(.up)
                guard period.isFinite, period > 0, needed.isFinite, needed >= 1,
                      needed <= Double(AuthoringContract.maximumDashSegmentsPerRule) else {
                    throw ContractError.limitExceeded("OpenType table dash segments per rule")
                }
                count = Int(needed)
            }
            guard count <= operationLimit-strokes.count else {
                throw ContractError.limitExceeded("OpenType table decoration output budget")
            }
            for index in 0..<count {
                let offset = Double(index)*period
                let extent = rule.style == .solid ? length:min(3*thickness,length-offset)
                let px = x+(isHorizontal ? offset:0), py = y+(isHorizontal ? 0:offset)
                let w = isHorizontal ? extent:thickness, h = isHorizontal ? thickness:extent
                guard [px,py,w,h,px+w,py+h].allSatisfy(\.isFinite), w > 0, h > 0 else {
                    throw ContractError.limitExceeded("OpenType table physical rule overflow")
                }
                strokes.append(.init(x:px,y:py,width:w,height:h,horizontal:isHorizontal,
                    boundary:rule.boundary,ordinal:ordinal,sourceRule:rule))
            }
        }
        var previous = -1, ordinal = 0
        for rule in horizontal {
            ordinal = rule.boundary == previous ? ordinal+1:0; previous = rule.boundary
            // makeLineSpan has height=thickness, depth=0 at the reference.
            try append(horizontal:true,rule:rule,ordinal:ordinal,x:0,y:table.horizontalRuleY[rule.boundary][ordinal],length:width)
        }
        previous = -1; ordinal = 0
        for rule in vertical {
            ordinal = rule.boundary == previous ? ordinal+1:0; previous = rule.boundary
            let boundaryX: Double
            if rule.boundary == 0 { boundaryX = 0 }
            else if rule.boundary == table.columnWidths.count {
                boundaryX = width-Double(max(0,vcounts[rule.boundary]-1))*repeatGap
            } else {
                boundaryX = padding+table.columnOrigins[rule.boundary]-halfColumn
                    - Double(max(0,vcounts[rule.boundary]-1))*repeatGap
            }
            // The source's negative half-width margins make each separator's
            // logical advance zero. Only repeated-rule separation adds width.
            let center = boundaryX+Double(ordinal)*repeatGap
            try append(horizontal:false,rule:rule,ordinal:ordinal,x:center-thickness/2,y:table.frameBottom,length:height)
        }
        return strokes
    }
}
