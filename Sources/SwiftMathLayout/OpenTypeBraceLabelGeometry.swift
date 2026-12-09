import SwiftMathModel

/// Source-derived attachment of one correctly sided brace/bracket label.
/// The already constructed base controls the brace width; a wider label expands
/// the enclosing advance only. KaTeX 0.19.1 horizBrace.ts uses a 0.2em label gap.
/// This geometry is not selected by any released layout profile on its own.
enum OpenTypeBraceLabelGeometry {
    struct Plan {
        let advance, baseX, labelX, labelBaseline, logicalBottom, logicalTop: Double
    }

    static func plan(base: OpenTypeStructuralExtent, label: OpenTypeStructuralExtent,
                     placement: DecorationPlacement, size: DrawingPoints) throws -> Plan {
        let gap = size.value * 0.2
        guard size.value.isFinite, size.value > 0, gap.isFinite else {
            throw ContractError.limitExceeded("Invalid brace-label size")
        }
        let advance = max(base.advance, label.advance)
        let baseX = (advance - base.advance) / 2
        let labelX = (advance - label.advance) / 2
        let baseline: Double
        switch placement {
        case .above: baseline = base.top + gap - label.bottom
        case .below: baseline = base.bottom - gap - label.top
        }
        let bottom = min(base.bottom, baseline + label.bottom)
        let top = max(base.top, baseline + label.top)
        guard [advance, baseX, labelX, baseline, bottom, top].allSatisfy(\.isFinite),
              advance >= 0, top >= bottom else {
            throw ContractError.limitExceeded("Unrepresentable brace-label geometry")
        }
        return .init(advance: advance, baseX: baseX, labelX: labelX,
                     labelBaseline: baseline, logicalBottom: bottom, logicalTop: top)
    }
}
