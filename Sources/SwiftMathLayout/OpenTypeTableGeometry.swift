import SwiftMathModel

/// Flat physical geometry only. The actual builder retains the source table,
/// cell styles/provenance and authored-unit conversion. No table text is parsed.
enum OpenTypeTableGeometry {
    struct Cell {
        let nodeID: NodeID
        let extent: OpenTypeStructuralExtent
    }
    struct Placement {
        let nodeID: NodeID
        let row, column: Int
        let x, baseline: Double
    }
    struct Plan {
        let advance, logicalBottom, logicalTop: Double
        /// Signed source-flow endpoints, distinct from the union of row struts.
        /// A sufficiently negative gap can invert this frame; it is not ink.
        let frameBottom, frameTop: Double
        let columnWidths, columnOrigins, rowBaselines: [Double]
        /// Actual reference baselines in original boundary/record order.
        let horizontalRuleY: [[Double]]
        let cells: [Placement]
    }

    /// Gaps and struts must already be resolved in drawing points under the
    /// exact source/style policy. Signed row/column gaps retain authored meaning;
    /// a negative whole advance remains outside the public metrics contract.
    static func plan(rows: [[Cell]], alignments: [TableColumnAlignment],
                     columnGaps: [Double], rowGaps: [Double],
                     strutTop: Double, strutDepth: Double, axis: Double,
                     rowDepthMinimums: [Double]? = nil) throws -> Plan {
        // Historical W25 v1 entry retains its bounding-envelope centering.
        try layout(rows:rows,alignments:alignments,columnGaps:columnGaps,rowGaps:rowGaps,
                   strutTop:strutTop,strutDepth:strutDepth,axis:axis,rowDepthMinimums:rowDepthMinimums,
                   sourceFrame:false,trailingRowGap:0,horizontalRuleCounts:nil,ruleGap:0,columnBoundaryGaps:nil)
    }

    /// Additive source-flow policy under E's explicit v2 execution context.
    /// array.ts computes its offset from signed totalHeight, while makeVList
    /// retains the actual row/strut envelope. A last negative gap translates the
    /// rows; it does not erase the bottom row's logical strut or visible ink.
    static func planSourceFrame(rows: [[Cell]], alignments: [TableColumnAlignment],
                                columnGaps: [Double], rowGaps: [Double],
                                strutTop: Double, strutDepth: Double, axis: Double,
                                rowDepthMinimums: [Double]? = nil,
                                trailingRowGap: Double = 0, horizontalRuleCounts: [Int]? = nil,
                                ruleGap: Double = 0, columnBoundaryGaps: [Double]? = nil,
                                trailingEmptyRow: (jot: Double, extent: Double)? = nil) throws -> Plan {
        try layout(rows:rows,alignments:alignments,columnGaps:columnGaps,rowGaps:rowGaps,
                   strutTop:strutTop,strutDepth:strutDepth,axis:axis,rowDepthMinimums:rowDepthMinimums,
                   sourceFrame:true,trailingRowGap:trailingRowGap,horizontalRuleCounts:horizontalRuleCounts,
                   ruleGap:ruleGap,columnBoundaryGaps:columnBoundaryGaps,trailingEmptyRow:trailingEmptyRow)
    }

    private static func layout(rows: [[Cell]], alignments: [TableColumnAlignment],
                               columnGaps: [Double], rowGaps: [Double],
                               strutTop: Double, strutDepth: Double, axis: Double,
                               rowDepthMinimums: [Double]?, sourceFrame: Bool,
                               trailingRowGap: Double, horizontalRuleCounts: [Int]?, ruleGap: Double,
                               columnBoundaryGaps: [Double]?,
                               trailingEmptyRow: (jot: Double, extent: Double)? = nil) throws -> Plan {
        guard rows.count <= TableContract.maximumRows, alignments.count <= TableContract.maximumColumns,
              [strutTop,strutDepth,axis,trailingRowGap].allSatisfy(\.isFinite), strutTop >= 0, strutDepth >= 0 else {
            throw ContractError.limitExceeded("OpenType table dimensions/strut bounds")
        }
        guard trailingRowGap <= 0 else {
            throw ContractError.invalid("Positive table distance belongs in row depth minima")
        }
        guard columnGaps.count == max(0,alignments.count-1), rowGaps.count == max(0,rows.count-1),
              columnGaps.allSatisfy(\.isFinite), rowGaps.allSatisfy(\.isFinite) else {
            throw ContractError.invalid("OpenType table requires exact finite gap arrays")
        }
        if let minima = rowDepthMinimums {
            guard minima.count == rows.count, minima.allSatisfy({ $0.isFinite && $0 >= 0 }) else {
                throw ContractError.invalid("OpenType table requires exact finite row depth minima")
            }
        }
        if let counts = horizontalRuleCounts {
            guard sourceFrame, counts.count == rows.count+1, ruleGap.isFinite, ruleGap >= 0,
                  counts.allSatisfy({ (0...AuthoringContract.maximumRulesPerBoundary).contains($0) }),
                  counts.reduce(0,+) <= AuthoringContract.maximumRuleRecords else {
                throw ContractError.limitExceeded("OpenType table horizontal rule boundaries")
            }
        }
        if let gaps = columnBoundaryGaps {
            guard sourceFrame, gaps.count == alignments.count+1, gaps.allSatisfy({ $0.isFinite && $0 >= 0 }) else {
                throw ContractError.invalid("OpenType table requires exact finite separator gaps")
            }
        }
        if rows.isEmpty {
            guard alignments.isEmpty else { throw ContractError.invalid("Empty OpenType table has no columns") }
            guard trailingRowGap == 0 else { throw ContractError.invalid("Empty OpenType table has no trailing distance") }
            guard horizontalRuleCounts?.allSatisfy({ $0 == 0 }) ?? true,
                  columnBoundaryGaps?.allSatisfy({ $0 == 0 }) ?? true else {
                throw ContractError.invalid("Empty OpenType table has no rule frame")
            }
            return .init(advance:0,logicalBottom:0,logicalTop:0,frameBottom:0,frameTop:0,columnWidths:[],
                         columnOrigins:[],rowBaselines:[],horizontalRuleY:[],cells:[])
        }
        guard !alignments.isEmpty else { throw ContractError.invalid("Nonempty OpenType table requires columns") }
        var count = 0
        for row in rows {
            guard row.count == alignments.count else { throw ContractError.invalid("OpenType table is not rectangular") }
            guard row.count <= TableContract.maximumCells-count else {
                throw ContractError.limitExceeded("OpenType table aggregate cell budget")
            }
            count += row.count
        }
        // All shape/count checks precede allocation, multiplication or copying
        // cell geometry. Depth is fixed; source nesting cannot nest this plan.
        var widths = Array(repeating:0.0,count:alignments.count)
        var tops = Array(repeating:strutTop,count:rows.count)
        var depths = rowDepthMinimums?.map { max(strutDepth,$0) } ?? Array(repeating:strutDepth,count:rows.count)
        if let trailing = trailingEmptyRow, !depths.isEmpty {
            // cd.ts closes a diagram with an empty row: \jot deepens the last
            // drawn row, and the empty row counts only in the centering.
            guard sourceFrame, [trailing.jot,trailing.extent].allSatisfy({ $0.isFinite && $0 >= 0 }) else {
                throw ContractError.invalid("OpenType table trailing row requires the source frame")
            }
            depths[depths.count-1] += trailing.jot
        }
        var seen = Set<NodeID>()
        for (r,row) in rows.enumerated() { for (c,cell) in row.enumerated() {
            guard seen.insert(cell.nodeID).inserted else { throw ContractError.invalid("Shared OpenType table cell identity") }
            widths[c] = max(widths[c],cell.extent.advance)
            tops[r] = max(tops[r],cell.extent.top)
            depths[r] = max(depths[r],-cell.extent.bottom)
        } }
        var columnX: [Double] = [], width = columnBoundaryGaps?.first ?? 0
        for c in widths.indices {
            columnX.append(width); width += widths[c]
            if c < columnGaps.count { width += columnGaps[c]+(columnBoundaryGaps?[c+1] ?? 0) }
            guard width.isFinite else { throw ContractError.limitExceeded("OpenType table column overflow") }
        }
        width += columnBoundaryGaps?.last ?? 0
        guard width.isFinite else { throw ContractError.limitExceeded("OpenType table separator overflow") }
        guard width >= 0 else { throw ContractError.invalid("Negative OpenType table whole advance") }
        var baselines: [Double] = [], ruleY = Array(repeating:[Double](),count:rows.count+1)
        var rawFrameTop = 0.0, rawFrameBottom = 0.0
        if sourceFrame {
            // Pinned array.ts cursor: repeated horizontal lines add .25em
            // between reference baselines, with no rule-thickness flow charge.
            var cursor = 0.0
            for boundary in 0...rows.count {
                let count = horizontalRuleCounts?[boundary] ?? 0
                for ordinal in 0..<count {
                    if ordinal > 0 { cursor += ruleGap }
                    ruleY[boundary].append(-cursor)
                }
                if boundary < rows.count {
                    cursor += tops[boundary]; baselines.append(-cursor)
                    cursor += depths[boundary]+(boundary < rowGaps.count ? rowGaps[boundary]:trailingRowGap)
                }
                guard cursor.isFinite else { throw ContractError.limitExceeded("OpenType table flow overflow") }
            }
            rawFrameBottom = -cursor-(trailingEmptyRow?.extent ?? 0)
        } else {
            baselines = [0]
            for r in 1..<rows.count {
                let baseline = baselines[r-1]-depths[r-1]-rowGaps[r-1]-tops[r]
                guard baseline.isFinite else { throw ContractError.limitExceeded("OpenType table row overflow") }
                baselines.append(baseline)
            }
        }
        var bottom = Double.greatestFiniteMagnitude, top = -Double.greatestFiniteMagnitude
        for r in rows.indices {
            bottom = min(bottom,baselines[r]-depths[r]); top = max(top,baselines[r]+tops[r])
        }
        // The source offset uses the flow's first top and last bottom including
        // a signed trailing distance, not a recentered union after overlap.
        // Existing v1 dispatch deliberately keeps its previous envelope policy.
        if !sourceFrame { rawFrameTop = top; rawFrameBottom = bottom }
        let shift = axis-(rawFrameTop/2+rawFrameBottom/2)
        bottom += shift; top += shift
        let frameBottom = rawFrameBottom+shift, frameTop = rawFrameTop+shift
        guard [shift,bottom,top,frameBottom,frameTop].allSatisfy(\.isFinite), top >= bottom else {
            throw ContractError.limitExceeded("OpenType table axis translation overflow")
        }
        for boundary in ruleY.indices { for ordinal in ruleY[boundary].indices {
            ruleY[boundary][ordinal] += shift
            guard ruleY[boundary][ordinal].isFinite else { throw ContractError.limitExceeded("OpenType table rule reference overflow") }
        } }
        var cells: [Placement] = []; cells.reserveCapacity(count)
        for (r,row) in rows.enumerated() {
            baselines[r] += shift
            guard baselines[r].isFinite else { throw ContractError.limitExceeded("OpenType table baseline overflow") }
            for (c,cell) in row.enumerated() {
                let spare = widths[c]-cell.extent.advance
                let offset: Double
                switch alignments[c] { case .left: offset = 0; case .center: offset = spare/2; case .right: offset = spare }
                let x = columnX[c]+offset
                guard x.isFinite else { throw ContractError.limitExceeded("OpenType table alignment overflow") }
                cells.append(.init(nodeID:cell.nodeID,row:r,column:c,x:x,baseline:baselines[r]))
            }
        }
        return .init(advance:width,logicalBottom:bottom,logicalTop:top,frameBottom:frameBottom,frameTop:frameTop,
            columnWidths:widths,columnOrigins:columnX,rowBaselines:baselines,horizontalRuleY:ruleY,cells:cells)
    }
}
