import Foundation

package struct PositionedGlyph: Codable, Hashable, Sendable {
    package let glyph: GlyphID
    package let position: MathPoint
    package init(glyph: GlyphID, position: MathPoint) { self.glyph = glyph; self.position = position }
}
package struct GlyphRun: Codable, Hashable, Sendable {
    package let font: FontID
    package let pointSize: DrawingPoints
    package let glyphs: [PositionedGlyph]
    package let node: NodeID?
    package init(font: FontID, pointSize: DrawingPoints, glyphs: [PositionedGlyph], node: NodeID?) {
        self.font = font; self.pointSize = pointSize; self.glyphs = glyphs; self.node = node
    }
}
package enum PathElement: Codable, Hashable, Sendable {
    case move(MathPoint), line(MathPoint), cubic(control1: MathPoint, control2: MathPoint, end: MathPoint), close
}
/// Resolved sRGB paint. Source color syntax is kept separately from this
/// physical representation; a missing paint continues to mean caller foreground.
package struct DisplayColor: Codable, Hashable, Sendable {
    package let red, green, blue, alpha: UInt8
    package init(red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8 = 255) {
        self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
    }
}

package enum DisplayOperation: Codable, Hashable, Sendable {
    case pushState
    case popState
    case setFillColor(DisplayColor)
    case transform(AffineTransform)
    case clip(MathRect)
    case glyphs(GlyphRun)
    case fillRule(MathRect, node: NodeID?)
    case fillPath([PathElement], node: NodeID?)
}
package enum DisplayProducer: Codable, Hashable, Sendable {
    case layoutEngine(revision: String)
    case manualContractFixture(id: String)
}

/// Portable draw instructions in 1/72-inch drawing points, baseline (0,0), positive Y upwards.
/// The drawing adapter performs the single target-coordinate conversion; zoom is external.
package struct DisplayList: Codable, Hashable, Sendable {
    package let schemaVersion: Int
    package let profile: LayoutProfile
    package let resources: FontClosure
    package let metrics: FormulaMetrics
    package let producer: DisplayProducer
    package let operations: [DisplayOperation]
    package let budgets: EngineBudgets
    package let knownNodes: [NodeID]

    package init(profile: LayoutProfile, resources: FontClosure, metrics: FormulaMetrics,
                producer: DisplayProducer, operations: [DisplayOperation],
                budgets: EngineBudgets = .init(), knownNodes: Set<NodeID> = []) throws {
        try budgets.validate()
        guard knownNodes.count <= budgets.nodes else { throw ContractError.limitExceeded("known draw nodes") }
        guard operations.count <= budgets.drawOperations else { throw ContractError.limitExceeded("drawOperations") }
        var states = 0
        var remainingElements = budgets.drawOperations
        let fonts = Dictionary(uniqueKeysWithValues: resources.fonts.map { ($0.id, $0) })
        func validateNode(_ node: NodeID?) throws {
            if let node, !knownNodes.contains(node) { throw ContractError.invalid("Unknown draw-list notation node") }
        }
        for operation in operations {
            switch operation {
            case .pushState:
                guard states < budgets.depth else { throw ContractError.limitExceeded("draw state depth") }
                states += 1
            case .popState:
                guard states > 0 else { throw ContractError.invalid("Unbalanced draw-state pop") }
                states -= 1
            case .glyphs(let run):
                try validateNode(run.node)
                guard let font = fonts[run.font], run.pointSize.value > 0, !run.glyphs.isEmpty else {
                    throw ContractError.invalid("Unknown font or invalid glyph run")
                }
                guard run.glyphs.count <= remainingElements else { throw ContractError.limitExceeded("draw elements") }
                remainingElements -= run.glyphs.count
                for glyph in run.glyphs {
                    guard glyph.glyph.rawValue != 0, UInt32(glyph.glyph.rawValue) < font.glyphCount else {
                        throw ContractError.invalid("Missing or out-of-range glyph")
                    }
                }
            case .fillRule(let rect, let node):
                try validateNode(node)
                guard rect.width.value > 0, rect.height.value > 0 else { throw ContractError.invalid("Empty rule") }
            case .fillPath(let elements, let node):
                try validateNode(node)
                guard !elements.isEmpty, elements.count <= remainingElements else {
                    throw ContractError.limitExceeded("path elements")
                }
                remainingElements -= elements.count
                var started = false
                for element in elements {
                    switch element {
                    case .move: started = true
                    case .line, .cubic, .close:
                        guard started else { throw ContractError.invalid("Path has no initial move") }
                    }
                }
            case .setFillColor, .transform, .clip: break
            }
        }
        guard states == 0 else { throw ContractError.invalid("Unbalanced draw-state push") }
        schemaVersion = EngineContract.schemaVersion; self.profile = profile; self.resources = resources
        self.metrics = metrics; self.producer = producer; self.operations = operations
        self.budgets = budgets; self.knownNodes = knownNodes.sorted { $0.rawValue < $1.rawValue }
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, profile, resources, metrics, producer, operations, budgets, knownNodes
    }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard try c.decode(Int.self, forKey: .schemaVersion) == EngineContract.schemaVersion else {
            throw ContractError.invalid("Unsupported display-list schema")
        }
        let nodes = try c.decode([NodeID].self, forKey: .knownNodes)
        guard Set(nodes).count == nodes.count else { throw ContractError.invalid("Duplicate known node IDs") }
        try self.init(profile: c.decode(LayoutProfile.self, forKey: .profile),
                      resources: c.decode(FontClosure.self, forKey: .resources),
                      metrics: c.decode(FormulaMetrics.self, forKey: .metrics),
                      producer: c.decode(DisplayProducer.self, forKey: .producer),
                      operations: c.decode([DisplayOperation].self, forKey: .operations),
                      budgets: c.decode(EngineBudgets.self, forKey: .budgets), knownNodes: Set(nodes))
    }
}

package struct LayoutResult: Codable, Hashable, Sendable {
    package let request: LayoutRequest
    package let displayList: DisplayList
    package init(request: LayoutRequest, displayList: DisplayList) throws {
        // The display list may add installed fonts for missing text characters.
        let drawn = displayList.resources
        let pinned = drawn.fonts.filter { !$0.id.rawValue.hasPrefix(SystemTextFallback.fontIDPrefix) }
        guard request.profile == displayList.profile, request.resources.resolution == drawn.resolution,
              request.resources.stage == drawn.stage, request.resources.fonts == pinned,
              request.notation.budgets == displayList.budgets,
              Set(displayList.knownNodes) == Set(request.notation.draft.nodes.map(\.id)) else {
            throw ContractError.invalid("Layout result does not match its exact request/resources/notation")
        }
        self.request = request; self.displayList = displayList
    }
    private enum CodingKeys: String, CodingKey { case request, displayList }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(request: c.decode(LayoutRequest.self, forKey: .request),
                      displayList: c.decode(DisplayList.self, forKey: .displayList))
    }
}
