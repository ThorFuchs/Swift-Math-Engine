import SwiftMathModel
import SwiftMathFontData

/// Finite text-only layout from a live combined owner and authenticated clusters.
/// Mixed math, multiple style runs and accents are not selected by this entry.
package struct OpenTypeStyledTextLayout {
    private let metrics: PreparedOpenTypeMetrics
    private let gate: OpenTypeRequestGate
    package init(metrics: PreparedOpenTypeMetrics, requestGate: OpenTypeRequestGate) throws {
        guard metrics.profile == .openTypeW24, metrics.ownerIdentity == requestGate.ownerIdentity,
              metrics.closure == requestGate.closure else { throw ContractError.invalid("Styled layout owner mismatch") }
        self.metrics = metrics; gate = requestGate
    }

    package func layout(_ prepared: PreparedOpenTypeStyledText) throws -> LayoutResult {
        try gate.validate(prepared.mathRequest, token: prepared.token)
        let request = prepared.request
        guard prepared.owner == metrics.ownerIdentity, prepared.mathRequest.notation == request.notation,
              prepared.compilation.notation == request.notation, prepared.mathRequest.resources == metrics.closure,
              case .openTypeMathText(let identity) = request.resources.resolution, identity == metrics.identity,
              request.profile == .openTypeW24, request.nominalSize == prepared.mathRequest.nominalSize,
              request.resources.stage == .observed, !prepared.glyphs.isEmpty,
              prepared.advance.isFinite, prepared.advance >= 0 else {
            throw ContractError.invalid("Styled layout source, owner or resource mismatch")
        }
        var operations: [DisplayOperation] = []
        var minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0
        var hasInk = false
        for item in prepared.glyphs {
            guard let node = item.nodes.first, !item.spans.isEmpty,
                  [item.x,item.y,item.inkX,item.inkY,item.inkWidth,item.inkHeight].allSatisfy(\.isFinite) else {
                throw ContractError.invalid("Unbound shaped text cluster")
            }
            let glyph = PositionedGlyph(glyph: item.glyph, position: try .init(x: DrawingPoints(item.x), y: DrawingPoints(item.y)))
            operations.append(.glyphs(.init(font: prepared.face, pointSize: request.nominalSize, glyphs: [glyph], node: node)))
            if item.inkWidth > 0 && item.inkHeight > 0 {
                let x1 = item.x + item.inkX, y1 = item.y + item.inkY
                let x2 = x1 + item.inkWidth, y2 = y1 + item.inkHeight
                if hasInk { minX = min(minX,x1); minY = min(minY,y1); maxX = max(maxX,x2); maxY = max(maxY,y2) }
                else { minX = x1; minY = y1; maxX = x2; maxY = y2; hasInk = true }
            }
        }
        let axis = try metrics.data.points(metrics.data.length(.axisHeight), at: request.nominalSize)
        let formula = try FormulaMetrics(advance: DrawingPoints(prepared.advance), ascent: DrawingPoints(max(0,maxY)),
            descent: DrawingPoints(max(0,-minY)), mathAxis: axis,
            inkBounds: .init(origin: .init(x: DrawingPoints(minX), y: DrawingPoints(minY)),
                             width: DrawingPoints(maxX-minX), height: DrawingPoints(maxY-minY)))
        let list = try DisplayList(profile: request.profile, resources: request.resources, metrics: formula,
            producer: .layoutEngine(revision: prepared.compilation.request.selection == .inlineTextV3
                ? "E26.C.STIX-shaped-text-accent.v1" : "E26.C.STIX-shaped-text.v1"), operations: operations,
            budgets: request.notation.budgets, knownNodes: Set(request.notation.draft.nodes.map(\.id)))
        return try LayoutResult(request: request, displayList: list)
    }
}
