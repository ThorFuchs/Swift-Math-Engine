import SwiftMathModel
import SwiftMathFontData
import SwiftMathNotation

/// Opt-in one-font source-bound MATH geometry with closed per-profile capabilities.
/// B semantic validation is mandatory; this module never parses source or maps PUA.
package struct OpenTypeLayout: MathLayingOut {
    package static let revision = "W17.C.opentype-layout.v1"
    package static func revision(for profile: LayoutProfile) throws -> String {
        switch profile {
        case .openTypeSharedText: "RC1.S2.C.opentype-layout.macro.shared.v15"
        default: throw ContractError.invalid("Unadmitted OpenType layout profile")
        }
    }
    package let metrics: PreparedOpenTypeMetrics
    private let projection: OpenTypeSemanticProjection
    private let requestGate: OpenTypeRequestGate

    package init(metrics: PreparedOpenTypeMetrics, projection: OpenTypeSemanticProjection,
                requestGate: OpenTypeRequestGate) throws {
        _ = try OpenTypeSemanticProjector().validate(projection)
        guard metrics.identity.semanticMap == projection.semanticMap, metrics.closure == requestGate.closure,
              metrics.ownerIdentity == requestGate.ownerIdentity,
              metrics.profile == projection.profile, metrics.profile == requestGate.profile,
              metrics.metricsRevision == (try OpenTypeMathContract.metricsRevision(for:projection.profile)),
              metrics.layoutPolicy == (try OpenTypeMathContract.layoutPolicy(for:projection.profile)) else {
            throw ContractError.invalid("OpenType projection/metrics/policy/owner mismatch")
        }
        self.metrics = metrics; self.projection = projection; self.requestGate = requestGate
    }

    package func layout(_ request: LayoutRequest) throws -> NativeOutcome {
        try layoutWithSelections(request).outcome
    }

    package func layoutWithSelections(_ request: LayoutRequest) throws -> OpenTypeLayoutEvaluation {
        try evaluation(request,collectAccounting:false)
    }


    private func evaluation(_ request: LayoutRequest, collectAccounting: Bool) throws -> OpenTypeLayoutEvaluation {
        var selections: [OpenTypeDelimiterSelection] = []
        var constructions: [OpenTypeConstructionSelection] = []
        var fixed: [OpenTypeFixedDelimiterSelection] = []
        var physical: [OpenTypePhysicalAccentSelection] = []
        var accounting: OpenTypeLayoutResourceAccounting?
        let outcome = try evaluate(request, selections: &selections, constructions: &constructions, fixed: &fixed,
                                   collectAccounting:collectAccounting,accounting:&accounting,physical:&physical)
        return .init(outcome: outcome, delimiterSelections: selections, constructionSelections: constructions,
                     fixedDelimiterSelections:fixed,resourceAccounting:accounting,physicalAccentSelections:physical)
    }

    private func evaluate(_ request: LayoutRequest, selections: inout [OpenTypeDelimiterSelection],
                          constructions: inout [OpenTypeConstructionSelection],
                          fixed: inout [OpenTypeFixedDelimiterSelection], collectAccounting: Bool,
                          accounting: inout OpenTypeLayoutResourceAccounting?, physical: inout [OpenTypePhysicalAccentSelection]) throws -> NativeOutcome {
        try requestGate.validate(request)
        guard request.notation == projection.document, request.profile == projection.profile,
              request.resources == metrics.closure else {
            return .unsupported([diagnostic(.resourceMismatch,"OpenType requires its exact original document/profile/resource owner")])
        }
        guard case .unbounded = request.overflow else {
            return .unsupported([diagnostic(.unsupportedFeature,"O1 does not implement viewport layout")])
        }
        guard request.notation.draft.nodes.count <= 16_384, request.nominalSize.value <= 4096 else {
            return .unsupported([diagnostic(.resourceExhausted,"O1 bounded node/size scope exceeded")])
        }
        do {
            var worker = try OpenTypeWorker(request:request,metrics:metrics,projection:projection,collectAccounting:collectAccounting)
            defer { if collectAccounting { accounting = worker.resourceAccounting } }
            let result = try worker.run()
            selections = worker.selections
            constructions = worker.constructionSelections
            fixed = worker.fixedDelimiterSelections
            physical = worker.physicalAccentSelections
            return .laidOut(result)
        } catch let error as Unsupported {
            return .unsupported([diagnostic(.unsupportedFeature,error.message,spans:error.spans)])
        } catch let error as OpenTypeLayoutFailure {
            return .failed([diagnostic(error.code,error.message,spans:error.spans)])
        } catch OpenTypeDecodeFailure.missing(let message) {
            return .unsupported([diagnostic(.missingGlyph,message)])
        } catch OpenTypeDecodeFailure.unsupported(let message) {
            return .unsupported([diagnostic(.unsupportedFeature,message)])
        } catch OpenTypeDecodeFailure.budget(let message) {
            return .failed([diagnostic(.resourceExhausted,message)])
        } catch ContractError.limitExceeded(let message) {
            return .failed([diagnostic(.resourceExhausted,message)])
        } catch OpenTypeStretchFailure.budget(let message) {
            let prefix = "W26 stretch budget: "
            return .failed([diagnostic(.resourceExhausted,prefix + message)])
        } catch OpenTypeStretchFailure.unrepresentable {
            let message = "W26 unrepresentable stretch arithmetic"
            return .failed([diagnostic(.resourceExhausted,message)])
        }
    }
    private func diagnostic(_ code: Diagnostic.Code, _ message: String, spans: [SourceSpan] = []) -> Diagnostic {
        .init(code:code,severity:.error,component: .layout,sourceProfile:projection.document.draft.sources.primary.profile,spans:spans,message:message)
    }
}

private struct OpenTypePlacement {
    let glyph: GlyphID
    let size, x, y: Double
    let node: NodeID
    let font: FontID?
    let clusterNodes: [NodeID]
    let clusterSpans: [SourceSpan]
    /// A color command's paint; nil keeps the caller's foreground.
    var paint: DisplayColor?
    /// Drawn mirrored about the vertical line at this x (reflectbox.ts).
    var mirror: Double?
    init(glyph: GlyphID, size: Double, x: Double, y: Double, node: NodeID, font: FontID? = nil,
         clusterNodes: [NodeID] = [], clusterSpans: [SourceSpan] = []) {
        self.glyph = glyph; self.size = size; self.x = x; self.y = y; self.node = node; self.font = font
        self.clusterNodes = clusterNodes; self.clusterSpans = clusterSpans
    }
}
private struct OpenTypeLayoutFailure: Error {
    let code: Diagnostic.Code
    let message: String
    let spans: [SourceSpan]
}
private struct OpenTypeAnchor {
    let glyph: GlyphID
    let size: Double
    let baseline: Double
    init(glyph: GlyphID, size: Double, baseline: Double = 0) {
        self.glyph = glyph; self.size = size; self.baseline = baseline
    }
}
private struct OpenTypeRulePlacement {
    let x, y, width, height: Double
    let node: NodeID
    var paint: DisplayColor? = nil
}
private struct OpenTypePolygonPlacement {
    let vertices: [MathPoint]
    let x, y: Double
    let node: NodeID
    var paint: DisplayColor? = nil
}
/// A finite KaTeX path (stretchy.ts) at its final position, with its clip.
private struct OpenTypePathPlacement {
    let drawing: FeaturePathDrawing
    let node: NodeID
    var paint: DisplayColor? = nil
    /// Drawn mirrored about the vertical line at this x (reflectbox.ts).
    var mirror: Double? = nil
}
private struct OpenTypePendingMiddle {
    let node, fence: NodeID
    let style: OpenTypeStyle
    let size: DrawingPoints
}
/// Flat inner-nucleus values for the source's character-accent script rule.
/// Visible accent ink remains on its own box; no nested Box/tree is retained.
private struct OpenTypeAccentScriptBase {
    let owner: NodeID
    let advance: Double
    let originX: Double
    let extent: OpenTypeScriptExtent
    let anchor: OpenTypeAnchor?
    let operatorItalicCorrection: Double?
}
private struct OpenTypeBox {
    var width = 0.0
    var ink: Ink?
    var glyphs: [OpenTypePlacement] = []
    var rules: [OpenTypeRulePlacement] = []
    /// Painted fills (\colorbox) drawn before every glyph, rule and polygon.
    var backgrounds: [OpenTypeRulePlacement] = []
    var paths: [OpenTypePathPlacement] = []
    var polygons: [OpenTypePolygonPlacement] = []
    var selections: [OpenTypeDelimiterSelection] = []
    var constructionSelections: [OpenTypeConstructionSelection] = []
    var fixedSelections: [OpenTypeFixedDelimiterSelection] = []
    var physicalSelections: [OpenTypePhysicalAccentSelection] = []
    var pendingMiddle: OpenTypePendingMiddle?
    var unresolvedMiddles = 0
    var isClasslessMiddle = false
    var accentScriptBase: OpenTypeAccentScriptBase?
    var operatorItalicCorrection: Double?
    var spacingStyle: MathStyle?
    var logicalTop: Double?
    var logicalBottom: Double?
    var anchor: OpenTypeAnchor?
    var atomClass = AtomClass.ordinary
    var isExplicitGlue = false
    var spacingSize: DrawingPoints?
    // transparent rows keep flat atomic capsules with fragments=nil.
    // Groups/operators/structures end transparency; input depth therefore does
    // not become recursive Box ownership during cleanup or destruction.
    var fragments: [OpenTypeBox]?
    /// Drawn ink that a smash excludes from measurement; it still bounds the formula's ink.
    var hiddenInk: Ink?
    var bottom: Double { logicalBottom.map { min($0,ink?.minY ?? $0) } ?? ink?.minY ?? 0 }
    var top: Double { logicalTop.map { max($0,ink?.maxY ?? $0) } ?? ink?.maxY ?? 0 }
    func extent() throws -> OpenTypeScriptExtent { try .init(bottom:bottom,top:top,scalar:anchor != nil) }
}

/// Flat continuations and flat result boxes keep notation depth off the native
/// call stack, including destruction after an error. Child geometry still runs
/// in the original depth-first order before the parent's reduction.
private enum OpenTypeBuildStep {
    case enter(NodeID, OpenTypeStyle, Int, NodeID?)
    case finish(NotationNode, OpenTypeStyle, DrawingPoints, Int, Int)
}

private struct OpenTypeWorkerAtom {
    let nodeID: NodeID
    let scalars: [UInt32]
    let atomClass: AtomClass
    let variant: MathVariant
    init(_ atom: OpenTypeSemanticAtom) {
        nodeID = atom.nodeID; scalars = atom.scalars; atomClass = atom.atomClass; variant = atom.variant
    }
    init(_ atom: TextOpenTypeStyledProjection.Atom) {
        nodeID = atom.nodeID; scalars = atom.scalars; atomClass = atom.atomClass; variant = atom.variant
    }
}

private struct OpenTypeWorker {
    /// The render options' layout settings, carried by the notation.
    var settings: LayoutSettings { request.notation.draft.layout }
    let request: LayoutRequest
    let metrics: PreparedOpenTypeMetrics
    let nodes: [NodeID: NotationNode]
    let atoms: [NodeID: OpenTypeWorkerAtom]
    let mixedRuns: [NodeID: PreparedOpenTypeMixedText.Run]
    /// Installed fonts that draw text characters the text faces lack.
    var systemFonts: [FontResource] = []
    let mixedCovered: Set<NodeID>
    let mixedExpanded: Bool
    let hasMixed: Bool
    let captureClusters: Bool
    let delimiters: [NodeID: OpenTypeSemanticDelimiter]
    var selections: [OpenTypeDelimiterSelection] = []
    var constructionSelections: [OpenTypeConstructionSelection] = []
    var fixedDelimiterSelections: [OpenTypeFixedDelimiterSelection] = []
    var physicalAccentSelections: [OpenTypePhysicalAccentSelection] = []
    var outputClusters: [OpenTypeTextClusterArchive.Cluster] = []
    /// The structural envelope, as opposed to
    /// the everyday envelope.
    private var structural: Bool { true }
    private var work = OpenTypeWorkerBudgetSnapshot.geometryWorkLimit
    private var remainingRules: Int
    private var remainingStretchWork = OpenTypeStretchLimits.maximumWork
    private var remainingStretchParts = OpenTypeStretchLimits.maximumParts
    private var remainingTableDecorations = AuthoringContract.maximumRequestDecorationOperations
    private let collectAccounting: Bool
    private let outputLimit, reservedProjectionScalars: Int
    private var automaticPlannerAttempts = 0
    private var lastAutomaticAttempt: OpenTypeAutomaticDelimiterAttemptAccounting?

    private var budgetSnapshot: OpenTypeWorkerBudgetSnapshot {
        .init(outputLimit:outputLimit,reserved:reservedProjectionScalars,output:remainingRules,
              parts:remainingStretchParts,planner:remainingStretchWork,geometry:work,tableDecorations:remainingTableDecorations)
    }

    var resourceAccounting: OpenTypeLayoutResourceAccounting {
        .init(profile:request.profile,resource:metrics.identity,nominalSize:request.nominalSize,
              attempts:automaticPlannerAttempts,last:lastAutomaticAttempt,budgets:budgetSnapshot)
    }

    init(request: LayoutRequest, metrics: PreparedOpenTypeMetrics, projection: OpenTypeSemanticProjection,
         collectAccounting: Bool = false) throws {
        var count = 0
        let cap = min(65_536,min(request.notation.budgets.drawOperations,request.notation.budgets.tokens))
        for atom in projection.atoms {
            guard atom.scalars.count <= cap - count else { throw ContractError.limitExceeded("O1 aggregate output glyph budget") }
            count += atom.scalars.count
        }
        self.request = request; self.metrics = metrics; self.mixedRuns = [:]; self.mixedCovered = []; self.mixedExpanded = false; self.hasMixed = false; self.captureClusters = false
        self.collectAccounting = collectAccounting; outputLimit = cap; reservedProjectionScalars = count
        remainingRules = cap - count
        nodes = Dictionary(uniqueKeysWithValues:request.notation.draft.nodes.map { ($0.id,$0) })
        atoms = Dictionary(uniqueKeysWithValues:projection.atoms.map { ($0.nodeID,OpenTypeWorkerAtom($0)) })
        delimiters = Dictionary(uniqueKeysWithValues:projection.delimiters.map { ($0.nodeID,$0) })
    }

    init(request: LayoutRequest, metrics: PreparedOpenTypeMetrics, shared: SharedOpenTypeTextProjection,
         prepared: PreparedOpenTypeSharedText) throws {
        let cap = min(65_536, min(request.notation.budgets.drawOperations, request.notation.budgets.tokens))
        let count = shared.atoms.reduce(0) { $0 + $1.scalars.count } + shared.delimiters.count
        guard count <= cap, prepared.runs.count <= request.notation.budgets.nodes else { throw ContractError.limitExceeded("Shared mixed projection budget") }
        self.request = request; self.metrics = metrics
        self.mixedRuns = Dictionary(uniqueKeysWithValues: prepared.runs.map { ($0.owner, $0) })
        self.mixedCovered = Set(prepared.runs.flatMap(\.covered)); self.mixedExpanded = true
        self.systemFonts = prepared.systemFonts
        self.hasMixed = true; self.captureClusters = false
        collectAccounting = false; outputLimit = cap; reservedProjectionScalars = count; remainingRules = cap - count
        nodes = Dictionary(uniqueKeysWithValues: request.notation.draft.nodes.map { ($0.id, $0) })
        atoms = Dictionary(uniqueKeysWithValues: shared.atoms.map { ($0.nodeID, OpenTypeWorkerAtom($0)) })
        delimiters = Dictionary(uniqueKeysWithValues: shared.delimiters.map { ($0.nodeID, $0) })
    }

    /// One painted operation: the paint is set in its own pushed state.
    private func paint(_ color: DisplayColor?, _ operations: inout [DisplayOperation],
                       _ body: (inout [DisplayOperation]) throws -> Void) rethrows {
        guard let color else { try body(&operations); return }
        operations.append(.pushState); operations.append(.setFillColor(color))
        try body(&operations)
        operations.append(.popState)
    }

    mutating func run() throws -> LayoutResult {
        var box = try build(request.notation.draft.root,style:.init(math:request.notation.draft.mode == .display ? .display : .text,cramped:false),depth:0)
        guard box.unresolvedMiddles == 0 else {
            throw Unsupported(message:"Unresolved middle outside its original transparent fence body",spans:[])
        }
        try charge(box.glyphs.count + box.rules.count + box.backgrounds.count)
        var operations: [DisplayOperation] = []
        for fill in box.backgrounds {
            guard [fill.x,fill.y,fill.width,fill.height].allSatisfy(\.isFinite), fill.width > 0, fill.height > 0 else {
                throw ContractError.limitExceeded("Unrepresentable OpenType background placement")
            }
            try paint(fill.paint, &operations) {
                $0.append(.fillRule(try .init(origin:.init(x:DrawingPoints(fill.x),y:DrawingPoints(fill.y)),
                    width:DrawingPoints(fill.width),height:DrawingPoints(fill.height)),node:fill.node))
            }
        }
        for item in box.glyphs {
            guard [item.size,item.x,item.y].allSatisfy(\.isFinite) else { throw ContractError.limitExceeded("Nonfinite O1 glyph placement") }
            let glyph = PositionedGlyph(glyph:item.glyph,position:try .init(x:DrawingPoints(item.x),y:DrawingPoints(item.y)))
            try paint(item.paint, &operations) {
                if let axis = item.mirror { try Self.beginMirror(axis, &$0) }
                if !item.clusterNodes.isEmpty {
                    outputClusters.append(.init(operationIndex: $0.count, nodes: item.clusterNodes, spans: item.clusterSpans))
                }
                $0.append(.glyphs(.init(font:item.font ?? metrics.identity.font.id,pointSize:try DrawingPoints(item.size),glyphs:[glyph],node:item.node)))
                if item.mirror != nil { $0.append(.popState) }
            }
        }
        for rule in box.rules {
            guard [rule.x,rule.y,rule.width,rule.height].allSatisfy(\.isFinite), rule.width > 0, rule.height > 0 else {
                throw ContractError.limitExceeded("Unrepresentable OpenType rule placement")
            }
            try paint(rule.paint, &operations) {
                $0.append(.fillRule(try .init(origin:.init(x:DrawingPoints(rule.x),y:DrawingPoints(rule.y)),
                    width:DrawingPoints(rule.width),height:DrawingPoints(rule.height)),node:rule.node))
            }
        }
        for polygon in box.polygons {
            guard !polygon.vertices.isEmpty, polygon.vertices.count <= 12 else {
                throw ContractError.limitExceeded("Native polygon vertex bound")
            }
            try charge(polygon.vertices.count+1)
            let points = try polygon.vertices.map { try MathPoint(x:DrawingPoints($0.x.value+polygon.x),y:DrawingPoints($0.y.value+polygon.y)) }
            let elements: [PathElement] = [.move(points[0])] + points.dropFirst().map { .line($0) } + [.close]
            paint(polygon.paint, &operations) { $0.append(.fillPath(elements,node:polygon.node)) }
        }
        for path in box.paths {
            try charge(path.drawing.elementCount + 1)
            try paint(path.paint, &operations) {
                if let axis = path.mirror { try Self.beginMirror(axis, &$0) }
                $0.append(.pushState)
                $0.append(.clip(try .init(origin: .init(x: DrawingPoints(path.drawing.clip.minX), y: DrawingPoints(path.drawing.clip.minY)),
                    width: DrawingPoints(path.drawing.clip.maxX - path.drawing.clip.minX),
                    height: DrawingPoints(path.drawing.clip.maxY - path.drawing.clip.minY))))
                $0.append(.fillPath(try path.drawing.elements(), node: path.node))
                $0.append(.popState)
                if path.mirror != nil { $0.append(.popState) }
            }
        }
        let drawn = [box.ink, box.hiddenInk].compactMap { $0 }
        let ink = drawn.dropFirst().reduce(drawn.first) { $0?.union($1) } ?? Ink(minX:0,minY:0,maxX:0,maxY:0)
        // A negative whole-formula advance is clamped to zero, as on KaTeX fonts.
        if box.width < 0 { box.width = 0 }
        let axisSize = try metrics.size(for:rootMathStyle(),nominal:request.nominalSize)
        let formula = try FormulaMetrics(advance:DrawingPoints(box.width),ascent:DrawingPoints(max(0,box.top)),descent:DrawingPoints(max(0,-box.bottom)),
            mathAxis:metrics.data.points(metrics.data.length(.axisHeight),at:axisSize),
            inkBounds:.init(origin:.init(x:DrawingPoints(ink.minX),y:DrawingPoints(ink.minY)),width:DrawingPoints(ink.maxX-ink.minX),height:DrawingPoints(ink.maxY-ink.minY)))
        let list = try DisplayList(profile:request.profile,
            resources:hasMixed ? SystemTextFallback.closure(request.resources, adding: systemFonts) : metrics.closure,metrics:formula,
            producer:.layoutEngine(revision:hasMixed ? "RC1.S2.C.opentype-layout.shared-text.v15" : OpenTypeLayout.revision(for:request.profile)),operations:operations,budgets:request.notation.budgets,
            knownNodes:Set(nodes.keys))
        selections = box.selections
        constructionSelections = box.constructionSelections
        fixedDelimiterSelections = box.fixedSelections
        physicalAccentSelections = box.physicalSelections
        return try .init(request:request,displayList:list)
    }

    private mutating func rootMathStyle() throws -> MathStyle {
        var style: MathStyle = request.notation.draft.mode == .display ? .display : .text
        var id = request.notation.draft.root, depth = 0
        while true {
            try charge(1)
            guard depth <= min(128,request.notation.budgets.depth), let node = nodes[id] else {
                throw ContractError.limitExceeded("OpenType root style depth/node lookup")
            }
            if let explicit = node.mathStyle { style = explicit }
            switch node.kind {
            case .group(let child): id = child
            case .row(let children) where children.count == 1: id = children[0]
            default: return style
            }
            depth += 1
        }
    }

    private mutating func charge(_ n: Int) throws {
        guard n >= 0, n <= work else { throw ContractError.limitExceeded("O1 aggregate geometry work") }
        work -= n
    }
    /// KaTeX's phantom.js, smash.js and lap.js over the laid-out body.
    private mutating func boxCommand(_ intent: BoxIntent, body: OpenTypeBox, size: DrawingPoints, node: NodeID) throws -> OpenTypeBox {
        func shifted(_ body: OpenTypeBox, up: Double) throws -> OpenTypeBox {
            let content = Self.atomic(body)
            var box = OpenTypeBox()
            box.spacingStyle = content.spacingStyle; box.spacingSize = content.spacingSize
            try append(content, to: &box, y: up)
            box.width = content.width; box.logicalTop = content.top + up; box.logicalBottom = content.bottom + up
            return box
        }
        switch intent {
        case .raised(let length):
            return try shifted(body, up: OpenTypeSourceLength.points(length, nominal: request.nominalSize, local: size, data: metrics.data, settings: settings))
        case .verticallyCentered:
            let axis = try metrics.data.points(metrics.data.length(.axisHeight), at: size).value
            return try shifted(body, up: -0.5 * ((body.top - axis) - (-body.bottom + axis)))
        case .shadowed(let atomClass):
            let content = Self.atomic(body)
            var box = OpenTypeBox()
            box.spacingStyle = content.spacingStyle; box.spacingSize = content.spacingSize
            try append(content, to: &box, x: 0.02 * size.value, y: -0.01 * size.value)
            try append(content, to: &box)
            box.width = content.width; box.logicalTop = content.top; box.logicalBottom = content.bottom
            box.atomClass = atomClass
            return box
        case .reflected:
            let content = Self.atomic(body)
            return Self.mirrored(content, about: content.width / 2)
        case .phantom:
            // A fragment: invisible, and its atoms stay in the enclosing math list.
            var box = Self.invisible(body)
            box.fragments = body.fragments?.map(Self.invisible)
            return box
        case .horizontalPhantom:
            var box = Self.atomic(Self.invisible(body)); box.logicalTop = 0; box.logicalBottom = 0
            return box
        case .verticalPhantom:
            var box = Self.atomic(Self.invisible(body)); box.width = 0
            return box
        case .smash(let height, let depth):
            var box = Self.atomic(body)
            let top = height ? 0 : box.top, bottom = depth ? 0 : box.bottom
            if let ink = box.ink {
                box.hiddenInk = box.hiddenInk.map { $0.union(ink) } ?? ink
                box.ink = Ink(minX:ink.minX,minY:min(top,bottom),maxX:ink.maxX,maxY:max(top,bottom))
            }
            box.logicalTop = max(top,bottom); box.logicalBottom = min(top,bottom)
            return box
        case .lap(let alignment):
            let content = Self.atomic(body)
            var box = OpenTypeBox()
            box.spacingStyle = content.spacingStyle; box.spacingSize = content.spacingSize
            let shift = switch alignment {
            case .left: -content.width
            case .center: -content.width / 2
            case .right: 0.0
            }
            try append(content, to: &box, x: shift)
            box.width = 0
            return box
        case .framed(let background, let ruled, let border):
            // enclose.ts: fboxsep (0.3em) on every side, plus fboxrule (0.04em)
            // above and below when ruled; the rule runs inside the box's edge.
            let content = Self.atomic(body)
            let em = size.value, sep = 0.3 * em, rule = ruled ? settings.rule(0.04 * em, em: em) : 0
            let width = content.width + 2 * sep, top = content.top + sep + rule, bottom = content.bottom - sep - rule
            var box = OpenTypeBox()
            box.spacingStyle = content.spacingStyle; box.spacingSize = content.spacingSize
            let pieces = (background?.paint != nil ? 1 : 0) + (ruled ? 4 : 0)
            guard remainingRules >= pieces else { throw ContractError.limitExceeded("Aggregate rule budget") }
            remainingRules -= pieces
            if let paint = background?.paint {
                box.backgrounds.append(.init(x: 0, y: bottom, width: width, height: top - bottom, node: node, paint: paint))
            }
            if ruled {
                let paint = border?.paint
                box.rules.append(.init(x: 0, y: bottom, width: width, height: rule, node: node, paint: paint))
                box.rules.append(.init(x: 0, y: top - rule, width: width, height: rule, node: node, paint: paint))
                box.rules.append(.init(x: 0, y: bottom + rule, width: rule, height: top - bottom - 2 * rule, node: node, paint: paint))
                box.rules.append(.init(x: width - rule, y: bottom + rule, width: rule, height: top - bottom - 2 * rule, node: node, paint: paint))
            }
            if pieces > 0 { box.ink = Ink(minX: 0, minY: bottom, maxX: width, maxY: top) }
            try append(content, to: &box, x: sep)
            box.width = width; box.logicalTop = top; box.logicalBottom = bottom
            return box
        case .enclosed(let notation, let characterBox):
            let content = Self.atomic(body)
            let em = size.value
            let xHeight = try metrics.data.points(metrics.data.length(.accentBaseHeight), at: size).value
            let rule = settings.rule(try metrics.data.points(metrics.data.length(.fractionRuleThickness), at: size).value, em: em)
            let plan = EncloseGeometry.plan(notation, characterBox: characterBox, body: content.width,
                height: content.top, depth: -content.bottom, em: em, xHeight: xHeight, rule: rule,
                lineWeight: 0.06 * em, clearance: 0.35 * xHeight)
            let pieces = plan.rules.count + plan.polygons.reduce(0) { $0 + $1.count + 1 }
            guard remainingRules >= pieces else { throw ContractError.limitExceeded("Aggregate rule budget") }
            remainingRules -= pieces
            var box = OpenTypeBox()
            box.spacingStyle = content.spacingStyle; box.spacingSize = content.spacingSize
            for r in plan.rules {
                box.rules.append(.init(x: r.x, y: r.y, width: r.width, height: r.height, node: node))
                let ink = Ink(minX: r.x, minY: r.y, maxX: r.x + r.width, maxY: r.y + r.height)
                box.ink = box.ink.map { $0.union(ink) } ?? ink
            }
            for polygon in plan.polygons {
                box.polygons.append(.init(vertices: try polygon.map { try MathPoint(x: DrawingPoints($0.x), y: DrawingPoints($0.y)) },
                                          x: 0, y: 0, node: node))
                let xs = polygon.map(\.x), ys = polygon.map(\.y)
                guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { continue }
                let ink = Ink(minX: minX, minY: minY, maxX: maxX, maxY: maxY)
                box.ink = box.ink.map { $0.union(ink) } ?? ink
            }
            // The strokes of \cancel never change the box: its measures stay the body's.
            let strokesOnly = [.upDiagonalStrike, .downDiagonalStrike, .crossStrike].contains(notation)
            if strokesOnly, let ink = box.ink { box.hiddenInk = ink; box.ink = nil }
            try append(content, to: &box, x: plan.bodyX)
            box.width = plan.width; box.logicalTop = plan.height; box.logicalBottom = -plan.depth
            if strokesOnly { box.logicalTop = content.top; box.logicalBottom = content.bottom }
            return box
        }
    }

    /// One ordinary atom, as KaTeX's makeSpan(["mord"], …) wrapper.
    private static func atomic(_ body: OpenTypeBox) -> OpenTypeBox {
        var box = body
        box.atomClass = .ordinary; box.fragments = nil; box.isExplicitGlue = false; box.isClasslessMiddle = false
        box.anchor = nil; box.accentScriptBase = nil; box.operatorItalicCorrection = nil
        return box
    }

    private static func beginMirror(_ axis: Double, _ operations: inout [DisplayOperation]) throws {
        operations.append(.pushState)
        operations.append(.transform(try AffineTransform(a: -1, b: 0, c: 0, d: 1,
            translation: .init(x: DrawingPoints(2 * axis), y: DrawingPoints(0)))))
    }

    /// reflectbox.ts: the box mirrored about the vertical line at `axis`.
    /// Rules and polygons are mirrored in place; a glyph or path carries the
    /// mirror, and two mirrors make a shift.
    private static func mirrored(_ body: OpenTypeBox, about axis: Double) -> OpenTypeBox {
        var box = body
        func flip(_ x: Double) -> Double { 2 * axis - x }
        box.glyphs = body.glyphs.map { p in
            let shift = p.mirror.map { 2 * (axis - $0) } ?? 0
            var placed = OpenTypePlacement(glyph:p.glyph,size:p.size,x:p.x+shift,y:p.y,node:p.node,font:p.font,clusterNodes:p.clusterNodes,clusterSpans:p.clusterSpans)
            placed.paint = p.paint; placed.mirror = p.mirror == nil ? axis : nil
            return placed
        }
        box.paths = body.paths.map { p in
            let shift = p.mirror.map { 2 * (axis - $0) } ?? 0
            return .init(drawing: p.drawing.translated(shift, 0), node: p.node, paint: p.paint, mirror: p.mirror == nil ? axis : nil)
        }
        box.rules = body.rules.map { .init(x:flip($0.x)-$0.width,y:$0.y,width:$0.width,height:$0.height,node:$0.node,paint:$0.paint) }
        box.backgrounds = body.backgrounds.map { .init(x:flip($0.x)-$0.width,y:$0.y,width:$0.width,height:$0.height,node:$0.node,paint:$0.paint) }
        box.polygons = body.polygons.map { p in
            .init(vertices: p.vertices.map { (try? MathPoint(x: DrawingPoints(-$0.x.value), y: $0.y)) ?? $0 },
                  x: flip(p.x), y: p.y, node: p.node, paint: p.paint)
        }
        func ink(_ i: Ink?) -> Ink? { i.map { Ink(minX: flip($0.maxX), minY: $0.minY, maxX: flip($0.minX), maxY: $0.maxY) } }
        box.ink = ink(body.ink); box.hiddenInk = ink(body.hiddenInk)
        return box
    }

    /// The same measures with nothing drawn.
    private static func invisible(_ body: OpenTypeBox) -> OpenTypeBox {
        var box = body
        let top = body.top, bottom = body.bottom
        box.glyphs = []; box.rules = []; box.backgrounds = []; box.polygons = []; box.paths = []; box.ink = nil; box.hiddenInk = nil
        box.logicalTop = top; box.logicalBottom = bottom
        return box
    }

    private mutating func append(_ child: OpenTypeBox, to box: inout OpenTypeBox, x: Double = 0, y: Double = 0) throws {
        try charge(child.glyphs.count + child.rules.count + child.backgrounds.count + child.selections.count + child.polygons.count + child.paths.count)
        try charge(child.constructionSelections.count)
        if structural {
            try charge(child.fixedSelections.count)
            guard child.unresolvedMiddles <= 16_384-box.unresolvedMiddles else {
                throw ContractError.limitExceeded("Pending middle node budget")
            }
            box.unresolvedMiddles += child.unresolvedMiddles
        }
        if structural {
            try charge(child.physicalSelections.count)
            guard child.physicalSelections.count <= 16_384-box.physicalSelections.count else {
                throw ContractError.limitExceeded("Physical accent inspection records")
            }
            for selection in child.physicalSelections { box.physicalSelections.append(try selection.translated(x:x,y:y)) }
        }
        for p in child.glyphs {
            var placed = OpenTypePlacement(glyph:p.glyph,size:p.size,x:p.x+x,y:p.y+y,node:p.node,font:p.font,clusterNodes:p.clusterNodes,clusterSpans:p.clusterSpans)
            placed.paint = p.paint; placed.mirror = p.mirror.map { $0 + x }; box.glyphs.append(placed)
        }
        for p in child.rules { box.rules.append(.init(x:p.x+x,y:p.y+y,width:p.width,height:p.height,node:p.node,paint:p.paint)) }
        for p in child.paths { box.paths.append(.init(drawing: p.drawing.translated(x, y), node: p.node, paint: p.paint, mirror: p.mirror.map { $0 + x })) }
        for p in child.backgrounds { box.backgrounds.append(.init(x:p.x+x,y:p.y+y,width:p.width,height:p.height,node:p.node,paint:p.paint)) }
        for p in child.polygons { box.polygons.append(.init(vertices:p.vertices,x:p.x+x,y:p.y+y,node:p.node,paint:p.paint)) }
        for selection in child.selections { box.selections.append(try selection.translated(x:x,y:y)) }
        for selection in child.constructionSelections { box.constructionSelections.append(try selection.translated(x:x,y:y)) }
        for selection in child.fixedSelections { box.fixedSelections.append(try selection.translated(x:x,y:y)) }
        if let ink = child.ink?.translated(x,y) { box.ink = box.ink.map { $0.union(ink) } ?? ink }
        if let hidden = child.hiddenInk?.translated(x,y) { box.hiddenInk = box.hiddenInk.map { $0.union(hidden) } ?? hidden }
        if let top = child.logicalTop { box.logicalTop = max(box.logicalTop ?? top+y,top+y) }
        if let bottom = child.logicalBottom { box.logicalBottom = min(box.logicalBottom ?? bottom+y,bottom+y) }
    }

    private mutating func build(_ id: NodeID, style inherited: OpenTypeStyle, depth: Int) throws -> OpenTypeBox {
        var pending: [OpenTypeBuildStep] = [.enter(id,inherited,depth,nil)]
        var values: [OpenTypeBox] = []
        while let step = pending.popLast() {
            switch step {
            case .enter(let id, let inherited, let depth, let dotlessOwner):
                try enterBuild(id, inherited: inherited, depth: depth, dotlessOwner: dotlessOwner,
                               pending: &pending, values: &values)
            case .finish(let node, let style, let size, let first, let count):
                try finishBuild(node, style: style, size: size, first: first, count: count, values: &values)
            }
        }
        guard values.count == 1 else { throw ContractError.invalid("O1 traversal root result") }
        return values.removeLast()
    }

    // Separate the iterative traversal's two phases so the enter-phase stack
    // is released before reduction and its geometry helpers run.
    @inline(never)
    private mutating func enterBuild(_ id: NodeID, inherited: OpenTypeStyle, depth: Int, dotlessOwner: NodeID?,
                                     pending: inout [OpenTypeBuildStep], values: inout [OpenTypeBox]) throws {
        try charge(1)
        guard depth <= min(128,request.notation.budgets.depth), let node = nodes[id] else {
            throw ContractError.limitExceeded("O1 depth/node lookup")
        }
        // Explicit declarations remain noncramped. Keep this size read
        // before kind dispatch, including unsupported-node failures.
        var style = node.mathStyle.map { inherited.explicit($0) } ?? inherited
        if let textSize = node.mathSize { style = style.sized(textSize) }
        let size = try metrics.size(for:style.math,at:style.size,nominal:request.nominalSize)
        let first = values.count
        if let run = mixedRuns[id] {
            guard mixedExpanded || size == request.nominalSize else { throw Unsupported(message:"Styled text at a scaled math size is not selected",spans:node.origin.spans) }
            guard mixedExpanded || style.size == .normalsize else { throw Unsupported(message:"Styled text under a sizing command is not selected",spans:node.origin.spans) }
            let scale = size.value / request.nominalSize.value
            guard scale.isFinite, scale > 0 else { throw ContractError.limitExceeded("Unrepresentable text scale") }
            var box = OpenTypeBox(); box.width = run.advance * scale; box.atomClass = .ordinary
            box.spacingStyle = style.math; box.spacingSize = size
            for g in run.glyphs {
                guard let owner = g.nodes.first, !g.spans.isEmpty else { throw ContractError.invalid("Unbound mixed cluster") }
                try charge(1)
                box.glyphs.append(.init(glyph:g.glyph,size:size.value,x:g.x*scale,y:g.y*scale,node:owner,font:g.font ?? run.face,
                    clusterNodes:captureClusters ? g.nodes : [],clusterSpans:captureClusters ? g.spans : []))
                if g.inkWidth > 0 && g.inkHeight > 0 {
                    let ink = Ink(minX:(g.x+g.inkX)*scale,minY:(g.y+g.inkY)*scale,maxX:(g.x+g.inkX+g.inkWidth)*scale,maxY:(g.y+g.inkY+g.inkHeight)*scale)
                    box.ink = box.ink.map { $0.union(ink) } ?? ink
                }
            }
            values.append(box); return
        }
        if mixedCovered.contains(id) {
            var box = OpenTypeBox(); box.atomClass = .ordinary; box.spacingStyle = style.math; box.spacingSize = size
            values.append(box); return
        }
        if let rule = node.rule {
            func points(_ length: FeatureLength) throws -> Double {
                try OpenTypeSourceLength.points(length, nominal: request.nominalSize, local: size, data: metrics.data, settings: settings)
            }
            let width = try points(rule.width), height = try points(rule.height), shift = try rule.shift.map(points) ?? 0
            guard remainingRules >= 1 else { throw ContractError.limitExceeded("Aggregate rule budget") }
            remainingRules -= 1
            var box = OpenTypeBox(); box.spacingStyle = style.math; box.spacingSize = size
            // An empty rule (\\vdots's strut) is only its extent.
            if width != 0 && height != 0 {
                box.rules.append(.init(x: 0, y: shift, width: width, height: height, node: node.id))
                box.ink = Ink(minX: 0, minY: shift, maxX: width, maxY: shift + height)
            }
            box.width = width; box.logicalTop = shift + height; box.logicalBottom = shift
            values.append(box); return
        }
        if let kern = node.kern {
            var box = OpenTypeBox(); box.isExplicitGlue = true
            box.spacingStyle = style.math; box.spacingSize = size
            switch kern {
            case .length(let length):
                box.width = try OpenTypeSourceLength.points(length, nominal: request.nominalSize, local: size, data: metrics.data, settings: settings)
            case .spacingGlyph(let width): box.width = width * size.value
            }
            values.append(box); return
        }
        if node.glueIntent != nil || node.spaceIntent != nil {
            guard case .row(let children) = node.kind, children.isEmpty,
                  !(node.glueIntent != nil && node.spaceIntent != nil) else {
                throw ContractError.invalid("Explicit space requires its original classless empty-row intent")
            }
            var box = OpenTypeBox(); box.isExplicitGlue = true
            box.spacingStyle = style.math; box.spacingSize = size
            if let glue = node.glueIntent {
                box.width = try OpenTypeExplicitSpaceGeometry.advance(glue,localSize:size)
            } else if let space = node.spaceIntent {
                box.width = try OpenTypeExplicitSpaceGeometry.advance(space,localSize:size,
                    nominalSize:metrics.size(for:.text,at:style.size,nominal:request.nominalSize))
            }
            values.append(box); return
        }
        let isRuleDecoration = structural && (node.decorationIntent?.kind == .overline || node.decorationIntent?.kind == .underline)
        let isAccentDecoration = structural && (node.decorationIntent.map {
            $0.kind.recipe == .fixedAccent || OpenTypeAccentPolicy.stretches($0.kind)
        } ?? false)
        let isSegmentDecoration = structural && (node.decorationIntent?.kind == .overlinesegment || node.decorationIntent?.kind == .underlinesegment)
        let isAdditionalDecoration = structural && node.decorationIntent.map { OpenTypeDecorationContract.decorationScalars[$0.kind] != nil } == true
        if (!isRuleDecoration && !isAccentDecoration && !isSegmentDecoration && !isAdditionalDecoration && node.decorationIntent != nil) || node.glueIntent != nil || node.spaceIntent != nil {
            throw Unsupported(message:"Decoration/explicit glue/space geometry not implemented",spans:node.origin.spans)
        }
        switch node.kind {
        case .atom:
            if structural, node.delimiterIntent != nil {
                values.append(try standaloneDelimiter(node,style:style,size:size)); return
            }
            if node.delimiterIntent != nil {
                throw Unsupported(message:"Standalone fixed/middle delimiter geometry not implemented",spans:node.origin.spans)
            }
            var box = try atom(id,style:style,size:size,dotlessOwner:dotlessOwner)
            box.spacingStyle = style.math
            box.spacingSize = size
            values.append(box)
        case .largeOperator:
            var box = try largeOperator(node,style:style,size:size); box.spacingStyle = style.math
            box.spacingSize = size
            values.append(box)
        case .group(let child):
            pending.append(.finish(node,style,size,first,1))
            let childStyle: OpenTypeStyle
            if isAdditionalDecoration, node.decorationIntent?.kind.recipe == .brace {
                childStyle = style.explicit(.display)
            } else {
                childStyle = (isRuleDecoration && node.decorationIntent?.kind == .overline)
                    || ((isAccentDecoration || isSegmentDecoration || isAdditionalDecoration) && node.decorationIntent?.kind.placement == .above)
                    ? OpenTypeStyle(math:style.math,cramped:true,size:style.size):style
            }
            let eligible: NodeID?
            if structural, isAccentDecoration, let intent = node.decorationIntent,
               intent.kind.placement == .above, intent.nucleus == .character { eligible = node.id }
            else if structural, node.decorationIntent == nil, node.operatorIntent == nil { eligible = dotlessOwner }
            else { eligible = nil }
            pending.append(.enter(child,childStyle,depth+1,eligible))
        case .row(let children):
            if let fence = node.fenceIntent {
                guard children == [fence.left,fence.body,fence.right] else {
                    throw Unsupported(message:"Fence requires exact original O3 children",spans:node.origin.spans)
                }
                pending.append(.finish(node,style,size,first,1))
                pending.append(.enter(fence.body,style,depth+1,nil))
            } else {
                pending.append(.finish(node,style,size,first,children.count))
                let eligible = structural && children.count == 1 && node.operatorIntent == nil ? dotlessOwner:nil
                for child in children.reversed() { pending.append(.enter(child,style,depth+1,eligible)) }
            }
        case .fraction(let numerator, let denominator, let forced, let bar):
            guard structural || bar else {
                throw Unsupported(message:"Fraction requires the finite O2 ruled-fraction profile",spans:node.origin.spans)
            }
            if !structural, let intent = node.generalizedFractionIntent,
               intent.thickness != .defaultRule || intent.leftDelimiterID != nil || intent.rightDelimiterID != nil {
                throw Unsupported(message:"Generalized fraction geometry not implemented",spans:node.origin.spans)
            }
            let local = structural ? node.generalizedFractionIntent.map { style.generalizedFraction($0.style) } ?? style.fraction(forced) : style.fraction(forced)
            pending.append(.finish(node,style,size,first,2))
            pending.append(.enter(denominator,local.denominator,depth+1,nil))
            pending.append(.enter(numerator,local.numerator,depth+1,nil))
        case .radical(let body, let index):
            pending.append(.finish(node,style,size,first,index == nil ? 1:2))
            if let index { pending.append(.enter(index,style.explicit(.scriptScript),depth+1,nil)) }
            pending.append(.enter(body,.init(math:style.math,cramped:true,size:style.size),depth+1,nil))
        case .table(let rows, let intent) where structural:
            try TableContract.validate(rows:rows,intent:intent,budgets:request.notation.budgets)
            if !structural, let authoring = intent.authoring,
               !authoring.horizontalRules.isEmpty || !authoring.verticalRules.isEmpty {
                throw Unsupported(message:"Table rules require a separately implemented native construction policy",spans:node.origin.spans)
            }
            var count = 0
            for row in rows {
                guard row.count <= TableContract.maximumCells-count else { throw ContractError.limitExceeded("Table cell budget") }
                count += row.count
            }
            pending.append(.finish(node,style,size,first,count))
            let cellStyle = style.explicit(intent.cellStyle)
            for row in rows.reversed() { for cell in row.reversed() {
                pending.append(.enter(cell,cellStyle,depth+1,nil))
            } }
        case .scripts(let base, let lower, let upper, let placement):
            if structural, placement == .limits, let side = try braceBasePlacement(base) {
                guard request.profile == .openTypeSharedText else {
                    throw Unsupported(message:"Brace/bracket label limits remain explicitly unimplemented; original children retained",spans:node.origin.spans)
                }
                guard (side == .above && upper != nil && lower == nil) || (side == .below && lower != nil && upper == nil) else {
                    throw Unsupported(message:"Brace/bracket attachment is outside the finite label policy; original children retained",spans:node.origin.spans)
                }
            }
            pending.append(.finish(node,style,size,first,1+(upper == nil ? 0:1)+(lower == nil ? 0:1)))
            // The old worker visits upper before lower, although the
            // notation carrier lists lower before upper.
            // cd.ts cdlabel: both labels of a vertical arrow in style.sup().
            if let lower { pending.append(.enter(lower,node.arrow?.isVertical == true ? style.upper : style.lower,depth+1,nil)) }
            if let upper { pending.append(.enter(upper,style.upper,depth+1,nil)) }
            pending.append(.enter(base,style,depth+1,nil))
        default:
            throw Unsupported(message:"Notation outside bounded OpenType O1",spans:node.origin.spans)
        }
    }

    @inline(never)
    private mutating func finishBuild(_ node: NotationNode, style: OpenTypeStyle, size: DrawingPoints,
                                      first: Int, count: Int, values: inout [OpenTypeBox]) throws {
        guard first <= values.count, values.count-first == count else {
            throw ContractError.invalid("O1 traversal result stack")
        }
        // Copy only the flat child boxes, without retaining an ArraySlice
        // of the value stack across removeLast or the reduction.
        let children = (first..<values.count).map { values[$0] }
        values.removeLast(count)
        if structural, children.contains(where:{ $0.unresolvedMiddles > 0 }) {
            switch node.kind {
            case .row where node.fenceIntent != nil: break
            case .row where node.atomClassOverride == nil && node.operatorIntent == nil: break
            default:
                throw Unsupported(message:"Participating middle crosses a nontransparent structural boundary",spans:node.origin.spans)
            }
        }
        var result: OpenTypeBox
        switch node.kind {
        case .group:
            if let intent = node.boxIntent {
                result = try boxCommand(intent, body: children[0], size: size, node: node.id)
                break
            }
            if structural, let decoration = node.decorationIntent {
                if decoration.kind == .overline || decoration.kind == .underline {
                    result = try ruleDecoration(node,kind:decoration.kind,body:children[0],size:size)
                } else if decoration.kind == .overlinesegment || decoration.kind == .underlinesegment {
                    result = try segmentDecoration(node,intent:decoration,body:children[0],size:size)
                } else if structural, OpenTypeDecorationContract.decorationScalars[decoration.kind] != nil {
                    result = try additionalDecoration(node,intent:decoration,body:children[0],style:style,size:size)
                } else {
                    result = try accent(node,intent:decoration,body:children[0],style:style,size:size)
                }
                break
            }
            var box = children[0]; box.atomClass = node.atomClassOverride ?? .ordinary
            if node.operatorIntent != nil { box.atomClass = .operator }
            box.fragments = nil; box.isExplicitGlue = false; box.isClasslessMiddle = false
            if node.operatorIntent?.definition?.kind == .operatorNameBody {
                box.anchor = nil; box.operatorItalicCorrection = 0
            }
            result = box
        case .row:
            if node.mathChoice == true {
                result = children[style.math.mathChoiceIndex]
            } else if let fence = node.fenceIntent {
                result = try buildFence(node,fence:fence,body:children[0],style:style,size:size)
            } else {
                var box = try row(children,style:style,size:size)
                if let override = node.atomClassOverride { box.atomClass = override }
                if node.operatorIntent != nil { box.atomClass = .operator }
                if node.atomClassOverride != nil || node.operatorIntent != nil {
                    box.fragments = nil; box.isExplicitGlue = false
                }
                if hasMixed, node.textIntent?.scopeContent != nil {
                    box.fragments = nil; box.isExplicitGlue = false; box.atomClass = .ordinary
                }
                if node.operatorIntent?.definition?.kind == .operatorNameBody {
                    box.anchor = nil; box.operatorItalicCorrection = 0
                }
                result = box
            }
        case .fraction(_, _, let forced, _):
            if structural {
                result = try structuralFraction(node,numerator:children[0],denominator:children[1],
                    style:node.generalizedFractionIntent.map { style.generalizedFraction($0.style) } ?? style.fraction(forced))
            } else {
                result = try fraction(node.id,numerator:children[0],denominator:children[1],style:style.fraction(forced))
            }
        case .radical(_, let index):
            result = try radical(node,body:children[0],degree:index == nil ? nil:children[1],style:style,size:size)
        case .table(let rows, let intent) where structural:
            result = try table(node,rows:rows,intent:intent,children:children,ownerSize:size,textSize:style.size)
        case .scripts(let base, let lower, let upper, _) where node.stacked != nil:
            result = try stackedScript(node, base: base, children[0], upper: upper == nil ? nil : children[1],
                                       lower: lower == nil ? nil : children[upper == nil ? 1 : 2], size: size)
        case .scripts(_, .some, .some, _) where node.arrow?.isVertical == true:
            let labelSize = try metrics.size(for: style.upper.math, at: style.size, nominal: request.nominalSize)
            result = try diagramVerticalArrow(arrow: children[0], left: children[2], right: children[1], size: size, labelSize: labelSize)
        case .scripts(_, let lower, .some, _) where node.arrow != nil:
            let labelSize = try metrics.size(for: style.upper.math, at: style.size, nominal: request.nominalSize)
            result = try extensibleArrow(node, upper: children[1], lower: lower == nil ? nil : children[2], size: size, labelSize: labelSize)
        case .scripts(let base, let lower, let upper, let placement):
            let above = upper == nil ? nil:children[1]
            let below = lower == nil ? nil:children[upper == nil ? 1:2]
            if request.profile == .openTypeSharedText, placement == .limits,
               let side = try braceBasePlacement(base), let label = side == .above ? above : below {
                result = try braceLabel(base:children[0],label:label,placement:side,size:size)
            } else if try usesLimits(base:base,placement:placement,style:style.math) {
                result = try limits(base:children[0],upper:above,lower:below,size:size)
            } else { result = try scripts(base:children[0],upper:above,lower:below,style:style,size:size,sourceBase:base) }
        default:
            throw ContractError.invalid("O1 traversal reduction kind")
        }
        if let paint = node.color?.paint { result = Self.painted(result, paint) }
        result.spacingStyle = style.math
        result.spacingSize = size
        values.append(result)
    }

    /// mclass.ts \overset, \underset and \stackrel over the face's limits:
    /// \stackrel centres a single-symbol base on the axis.
    private mutating func stackedScript(_ node: NotationNode, base id: NodeID, _ base: OpenTypeBox,
                                        upper: OpenTypeBox?, lower: OpenTypeBox?, size: DrawingPoints) throws -> OpenTypeBox {
        guard let stacked = node.stacked else { throw ContractError.invalid("Missing stacked script") }
        var current = id, symbol = false
        for _ in 0..<128 {
            guard let child = nodes[current], child.operatorIntent == nil, child.atomClassOverride == nil else { break }
            switch child.kind {
            case .atom(let text, _, _, _): symbol = text.unicodeScalars.count == 1
            case .group(let next): current = next; continue
            case .row(let ids) where ids.count == 1: current = ids[0]; continue
            default: break
            }
            break
        }
        var shift = 0.0
        if stacked.shiftsSymbolBase, symbol {
            let axis = try metrics.data.points(metrics.data.length(.axisHeight), at: size).value
            shift = axis - (base.top + base.bottom) / 2
        }
        // A fresh box drops the base's italic correction, as op.ts's slant is 0 off a symbol.
        var plain = OpenTypeBox(); plain.width = base.width
        plain.spacingStyle = base.spacingStyle; plain.spacingSize = base.spacingSize
        try append(base, to: &plain, y: shift)
        plain.logicalTop = base.top + shift; plain.logicalBottom = base.bottom + shift
        var result = try limits(base: plain, upper: upper, lower: lower, size: size)
        result.atomClass = node.atomClassOverride ?? .ordinary
        return result
    }

    /// cd.ts's vertical arrow: the \Big arrow and a label on either side.
    private mutating func diagramVerticalArrow(arrow: OpenTypeBox, left: OpenTypeBox, right: OpenTypeBox,
                                               size: DrawingPoints, labelSize: DrawingPoints) throws -> OpenTypeBox {
        var result = OpenTypeBox()
        result.spacingStyle = arrow.spacingStyle; result.spacingSize = arrow.spacingSize
        try append(Self.atomic(arrow), to: &result)
        for (label, isLeft) in [(left, true), (right, false)] {
            let place = try DiagramArrowGeometry.label(left: isLeft, width: label.width, depth: -label.bottom,
                arrowWidth: arrow.width, arrowDepth: -arrow.bottom, em: size.value, labelEm: labelSize.value,
                strut: DiagramArrowGeometry.openTypeStrut)
            try append(Self.atomic(label), to: &result, x: place.x, y: place.baseline)
        }
        result.width = arrow.width; result.logicalTop = arrow.top; result.logicalBottom = arrow.bottom
        result.atomClass = .ordinary
        return result
    }

    /// KaTeX's arrow.ts with its stretchy.ts paths, on the OpenType face's axis.
    private mutating func extensibleArrow(_ node: NotationNode, upper: OpenTypeBox, lower: OpenTypeBox?,
                                          size: DrawingPoints, labelSize: DrawingPoints) throws -> OpenTypeBox {
        guard let arrow = node.arrow else { throw ContractError.invalid("Missing extensible arrow") }
        let axis = try metrics.data.points(metrics.data.length(.axisHeight), at: size).value
        let plan = try ExtensibleArrowGeometry.plan(arrow,
            upper: .init(width: upper.width, height: upper.top, depth: -upper.bottom),
            lower: lower.map { .init(width: $0.width, height: $0.top, depth: -$0.bottom) },
            em: size.value, labelEm: labelSize.value, axis: axis)
        let cost = plan.paths.reduce(0) { $0 + $1.elementCount + 1 }
        guard remainingRules >= plan.paths.count else { throw ContractError.limitExceeded("Aggregate rule budget") }
        remainingRules -= plan.paths.count
        try charge(cost)
        var result = OpenTypeBox()
        try append(Self.atomic(upper), to: &result, x: plan.upperX, y: plan.upperBaseline)
        var top = max(plan.arrowTop, plan.upperBaseline + upper.top)
        var bottom = min(plan.arrowBottom, plan.upperBaseline + upper.bottom)
        if let lower {
            try append(Self.atomic(lower), to: &result, x: plan.lowerX, y: plan.lowerBaseline)
            top = max(top, plan.lowerBaseline + lower.top); bottom = min(bottom, plan.lowerBaseline + lower.bottom)
        }
        for path in plan.paths {
            result.paths.append(.init(drawing: path, node: node.id))
            if let ink = try path.conservativeInk() { result.ink = result.ink.map { $0.union(ink) } ?? ink }
        }
        result.width = plan.width; result.logicalTop = top; result.logicalBottom = bottom
        result.atomClass = .relation
        return result
    }

    /// KaTeX's color.js: the paint reaches every drawn piece not already
    /// painted by an inner color, fragments included.
    private static func painted(_ box: OpenTypeBox, _ color: DisplayColor) -> OpenTypeBox {
        var result = box
        for i in result.glyphs.indices where result.glyphs[i].paint == nil { result.glyphs[i].paint = color }
        for i in result.rules.indices where result.rules[i].paint == nil { result.rules[i].paint = color }
        for i in result.polygons.indices where result.polygons[i].paint == nil { result.polygons[i].paint = color }
        for i in result.paths.indices where result.paths[i].paint == nil { result.paths[i].paint = color }
        result.fragments = box.fragments?.map { painted($0, color) }
        return result
    }

    private mutating func atom(_ id: NodeID, style: OpenTypeStyle, size: DrawingPoints, dotlessOwner: NodeID?) throws -> OpenTypeBox {
        guard let atom = atoms[id] else { throw ContractError.invalid("Missing validated O1 semantic atom") }
        var box = OpenTypeBox(); box.atomClass = atom.atomClass
        for scalar in atom.scalars {
            try charge(1)
            let original = try metrics.glyph(for: scalar)
            let glyph: OpenTypeGlyphMeasurement
            if structural, atom.scalars.count == 1, let owner = dotlessOwner,
               let accent = nodes[owner], let intent = accent.decorationIntent,
               intent.nucleus == .character, intent.kind.placement == .above,
               let substitute = try metrics.physicalSubstitution(for:original.glyph,role:.aboveAccentDotlessBase) {
                glyph = substitute
                guard let node = nodes[id] else { throw ContractError.invalid("Missing original accent nucleus node") }
                try charge(1)
                box.physicalSelections.append(try .init(role:.aboveAccentDotlessBase,nodeID:id,accentOwner:owner,
                    sourceOrigin:node.origin,logicalScalar:scalar,style:style.math,cramped:style.cramped,original:original,substitute:substitute,
                    originalConstruction:nil,pointSize:size,nucleusPointSize:size,baseInkTop:nil,resource:metrics.identity,
                    origin:.init(x:DrawingPoints(box.width),y:.zero)))
            } else if let variant = metrics.scriptPrime(for:original,style:style.math) {
                glyph = variant
            } else { glyph = original }
            func p(_ v: FontDesignUnits) throws -> Double { try metrics.data.points(v,at:size).value }
            let x = try p(glyph.inkX), y = try p(glyph.inkY), w = try p(glyph.inkWidth), h = try p(glyph.inkHeight)
            if w > 0 && h > 0 {
                let ink = Ink(minX:box.width+x,minY:y,maxX:box.width+x+w,maxY:y+h)
                box.ink = box.ink.map { $0.union(ink) } ?? ink
            }
            box.glyphs.append(.init(glyph:glyph.glyph,size:size.value,x:box.width,y:0,node:id))
            box.width += try p(glyph.advance)
            if atom.scalars.count == 1 { box.anchor = .init(glyph:glyph.glyph,size:size.value) }
        }
        return box
    }

    private mutating func row(_ boxes: [OpenTypeBox], style: OpenTypeStyle, size: DrawingPoints) throws -> OpenTypeBox {
        var fragments: [OpenTypeBox] = []
        try charge(boxes.count)
        for box in boxes {
            let count = box.fragments?.count ?? 1
            guard count <= 16_384-fragments.count else {
                throw ContractError.limitExceeded("Row fragment node budget")
            }
            try charge(count)
            if let children = box.fragments { fragments.append(contentsOf:children) }
            else { fragments.append(box) }
        }
        guard fragments.allSatisfy({ $0.fragments == nil }) else {
            throw ContractError.invalid("Row requires flat atomic fragments")
        }
        let plan = try OpenTypeExplicitRowSpacing.plan(fragments.map {
            .init(atomClass:($0.isExplicitGlue || $0.isClasslessMiddle) ? nil:$0.atomClass,
                  style:$0.spacingStyle ?? style.math,localSize:$0.spacingSize ?? size)
        })
        var result = OpenTypeBox()
        for i in fragments.indices {
            result.width += plan.leading[i]
            try append(fragments[i],to:&result,x:result.width)
            result.width += fragments[i].width
            guard result.width.isFinite else { throw ContractError.limitExceeded("Nonfinite signed row advance") }
        }
        result.fragments = fragments
        result.isExplicitGlue = !fragments.isEmpty && fragments.allSatisfy(\.isExplicitGlue)
        if fragments.count == 1 {
            result.anchor = fragments[0].anchor
            result.atomClass = plan.effectiveClasses[0] ?? .ordinary
            result.operatorItalicCorrection = fragments[0].operatorItalicCorrection
        }
        return result
    }

    /// A table whose rows end with equation labels: the body centred between
    /// two label columns, each label flush right on its row's baseline.
    private mutating func table(_ node: NotationNode, rows: [[NodeID]], intent: TableIntent,
                               children: [OpenTypeBox], ownerSize: DrawingPoints, textSize: MathSize) throws -> OpenTypeBox {
        guard let labelIDs = intent.labels(rows) else {
            return try tableBody(node,rows:rows,intent:intent,children:children,ownerSize:ownerSize,textSize:textSize).box
        }
        var bodyChildren: [OpenTypeBox] = [], labels: [OpenTypeBox] = [], next = 0
        for row in rows {
            guard next + row.count <= children.count else { throw ContractError.invalid("Missing actual table cell result") }
            bodyChildren += children[next..<(next+row.count-1)]; labels.append(children[next+row.count-1])
            next += row.count
        }
        _ = labelIDs
        let body: OpenTypeBox, baselines: [Double]
        if intent.environment == .tagged {
            guard bodyChildren.count == 1 else { throw ContractError.invalid("A tagged formula has one cell") }
            body = bodyChildren[0]; baselines = [0]
        } else {
            (body, baselines) = try tableBody(node,rows:intent.body(rows),intent:intent,children:bodyChildren,ownerSize:ownerSize,textSize:textSize)
        }
        let labelWidth = labels.map(\.width).max() ?? 0, gap = ownerSize.value
        // As in the KaTeX layout: labels right, or left with leqno; the body
        // centred, or with fleqn starting the line.
        let layout = settings
        var result = OpenTypeBox(); result.width = (layout.fleqn ? 1 : 2)*(labelWidth+gap)+body.width
        try append(body,to:&result,x:layout.fleqn && !layout.leqno ? 0 : labelWidth+gap)
        for (label,baseline) in zip(labels,baselines) {
            try append(label,to:&result,x:layout.leqno ? 0 : result.width-label.width,y:baseline)
        }
        result.logicalTop = body.logicalTop; result.logicalBottom = body.logicalBottom
        return result
    }

    private mutating func tableBody(_ node: NotationNode, rows: [[NodeID]], intent: TableIntent,
                               children: [OpenTypeBox], ownerSize: DrawingPoints, textSize: MathSize) throws -> (box: OpenTypeBox, baselines: [Double]) {
        let cellSize = try metrics.size(for:intent.cellStyle,at:textSize,nominal:request.nominalSize)
        let nominal = request.nominalSize
        // Implicit array metrics are em constants in the enclosing options,
        // unlike authored absolute lengths, which explicitly unscale that frame.
        // Cell style resets affect actual cell metrics, not the table's frame.
        // The selected default has ten TeX points per em; smallmatrix's column
        // separation alone uses its reset script size (array.ts:312-333).
        let implicitPoint = ownerSize.value/10
        let stretch = intent.stretch
        // cd.ts: a 3ex baselineskip (KaTeX's 0.431em x-height, an implicit em
        // constant like the others), a quarter em either side of each column
        // and \jot between rows.
        let diagram = intent.environment == .cd
        let baselineSkip = diagram ? 3*0.43055*ownerSize.value : 12*implicitPoint*stretch
        let strutTop = 0.7*baselineSkip, strutDepth = 0.3*baselineSkip
        let halfColumn = intent.environment.isSmall ? 0.2778*cellSize.value : diagram ? 2.5*implicitPoint : 5*implicitPoint
        var gaps = Array(repeating:2*halfColumn,count:max(0,intent.columnAlignments.count-1))
        if intent.environment.isAlignment {
            let noPairSpace = intent.environment == .alignedat || intent.environment.unnumbered == .alignatStar
            for i in gaps.indices { gaps[i] = i.isMultiple(of:2) || noPairSpace ? 0 : ownerSize.value }
        }
        var rowGaps = Array(repeating:0.0,count:max(0,rows.count-1))
        if intent.environment.isAlignment || diagram || [.gathered,.gatherStar].contains(intent.environment.unnumbered) {
            let jot = 3*implicitPoint
            rowGaps = Array(repeating:jot,count:rowGaps.count)
        }
        var depthMinima = Array(repeating:strutDepth,count:rows.count)
        var trailingRowGap = 0.0
        for distance in intent.authoring?.rowDistances ?? [] {
            let value = try OpenTypeSourceLength.points(distance.length,nominal:nominal,local:cellSize,data:metrics.data, settings: settings)
            guard rows.indices.contains(distance.row) else { throw ContractError.invalid("Lost original authored row distance") }
            if value > 0 {
                // Positive arraycr is a depth minimum, not unconditional added
                // spacing when an actual deep cell already exceeds that strut.
                depthMinima[distance.row] = max(depthMinima[distance.row],strutDepth+value)
            } else if distance.row < rowGaps.count { rowGaps[distance.row] += value }
            else if value < 0 {
                if structural { trailingRowGap += value }
                else { throw Unsupported(message:"Negative trailing table row distance requires explicit outer-frame policy",spans:distance.origin.spans) }
            }
        }
        var cells: [[OpenTypeTableGeometry.Cell]] = [], next = 0
        for row in rows {
            var line: [OpenTypeTableGeometry.Cell] = []
            for id in row {
                guard next < children.count else { throw ContractError.invalid("Missing actual table cell result") }
                guard children[next].width >= 0 else { throw Unsupported(message:"Negative intrinsic table cell advance is outside native metrics",spans:nodes[id]?.origin.spans ?? node.origin.spans) }
                line.append(try .init(nodeID:id,extent:structural(children[next])))
                next += 1
            }
            cells.append(line)
        }
        guard next == children.count else { throw ContractError.invalid("Extra table geometry outside original children") }
        let axis = try metrics.data.points(metrics.data.length(.axisHeight),at:ownerSize).value
        let plan: OpenTypeTableGeometry.Plan
        if structural {
            let hcounts = try OpenTypeTableRuleGeometry.counts(intent.authoring?.horizontalRules ?? [],boundaries:rows.count+1)
            let vcounts = try OpenTypeTableRuleGeometry.counts(intent.authoring?.verticalRules ?? [],boundaries:intent.columnAlignments.count+1)
            let separatorGaps = vcounts.map { Double(max(0,$0-1))*OpenTypeTableRuleGeometry.verticalRepeatGapEm*ownerSize.value }
            plan = try OpenTypeTableGeometry.planSourceFrame(rows:cells,alignments:intent.columnAlignments,columnGaps:gaps,
                rowGaps:rowGaps,strutTop:strutTop,strutDepth:strutDepth,axis:axis,rowDepthMinimums:depthMinima,trailingRowGap:trailingRowGap,
                horizontalRuleCounts:hcounts,ruleGap:OpenTypeTableRuleGeometry.horizontalRepeatGapEm*ownerSize.value,
                columnBoundaryGaps:separatorGaps,
                trailingEmptyRow:diagram ? (jot:3*implicitPoint,extent:strutTop+strutDepth) : nil)
        } else {
            plan = try OpenTypeTableGeometry.plan(rows:cells,alignments:intent.columnAlignments,columnGaps:gaps,
                rowGaps:rowGaps,strutTop:strutTop,strutDepth:strutDepth,axis:axis,rowDepthMinimums:depthMinima)
        }
        try charge(plan.cells.count+rows.count+gaps.count)
        let padding = intent.isArray && !rows.isEmpty ? halfColumn:0
        var result = OpenTypeBox(); result.width = plan.advance+2*padding
        for (index,placement) in plan.cells.enumerated() {
            try append(children[index],to:&result,x:placement.x+padding,y:placement.baseline)
        }
        result.logicalBottom = plan.logicalBottom; result.logicalTop = plan.logicalTop
        // KaTeX's mord around a diagram reaches at least to its baseline.
        if diagram { result.logicalBottom = min(0,result.logicalBottom ?? 0); result.logicalTop = max(0,result.logicalTop ?? 0) }
        if structural, let authoring = intent.authoring,
           !authoring.horizontalRules.isEmpty || !authoring.verticalRules.isEmpty {
            let strokes = try OpenTypeTableRuleGeometry.plan(table:plan,horizontal:authoring.horizontalRules,vertical:authoring.verticalRules,
                padding:padding,halfColumn:halfColumn,thickness:settings.rule(OpenTypeTableRuleGeometry.thicknessEm*ownerSize.value, em: ownerSize.value),
                repeatGap:OpenTypeTableRuleGeometry.verticalRepeatGapEm*ownerSize.value,
                operationLimit:min(AuthoringContract.maximumTableDecorationOperations,min(remainingRules,remainingTableDecorations)))
            try charge(strokes.count+authoring.horizontalRules.count+authoring.verticalRules.count)
            remainingRules -= strokes.count; remainingTableDecorations -= strokes.count
            for stroke in strokes {
                result.rules.append(.init(x:stroke.x,y:stroke.y,width:stroke.width,height:stroke.height,node:node.id))
                let ink = Ink(minX:stroke.x,minY:stroke.y,maxX:stroke.x+stroke.width,maxY:stroke.y+stroke.height)
                result.ink = result.ink.map { $0.union(ink) } ?? ink
            }
        }
        return (result, plan.rowBaselines)
    }

    private mutating func accent(_ node: NotationNode, intent: DecorationIntent, body: OpenTypeBox,
                                style: OpenTypeStyle, size: DrawingPoints) throws -> OpenTypeBox {
        guard body.width >= 0 else { throw Unsupported(message:"Negative intrinsic accent base advance is outside native metrics",spans:node.origin.spans) }
        let scalar = try OpenTypeAccentPolicy.scalar(for:intent.kind)
        let physical: [(glyph: OpenTypeGlyphMeasurement, original: OpenTypeGlyphMeasurement?, x: Double)]
        let accentAttachment: Double
        var originalPlan: OpenTypeStretchPlan? = nil
        let nucleusSize = try DrawingPoints(intent.nucleus == .character ? body.anchor?.size ?? size.value:size.value)
        let height: OpenTypeAccentPhysicalPolicy.Height?
        if structural, intent.kind.placement == .above {
            let baseline = intent.nucleus == .character ? body.anchor?.baseline ?? 0:0
            height = try OpenTypeAccentPhysicalPolicy.height(inkTop:body.ink.map { $0.maxY-baseline },nucleusSize:nucleusSize,
                unitsPerEm:metrics.identity.font.unitsPerEm,threshold:metrics.data.length(.flattenedAccentBaseHeight))
        } else { height = nil }
        func chosen(_ original: OpenTypeGlyphMeasurement) throws -> OpenTypeGlyphMeasurement {
            guard height?.flatten == true else { return original }
            return try metrics.physicalSubstitution(for:original.glyph,role:.flattenedAboveAccentChosenMark) ?? original
        }
        if OpenTypeAccentPolicy.stretches(intent.kind) {
            guard remainingRules > 0, remainingStretchParts > 0, remainingStretchWork > 0, work > 0 else {
                throw ContractError.limitExceeded("Aggregate accent construction budget")
            }
            let c = try metrics.horizontalConstruction(for:scalar)
            let target = try OpenTypeConstructionScale.targetAtLeast(body.width,size:size,unitsPerEm:metrics.identity.font.unitsPerEm)
            let plan: OpenTypeStretchPlan
            do {
                // A wide accent over a body wider than every variant, with no
                // assembly to grow, takes the largest variant centred over it,
                // as the TeX engines, Firefox and MathJax do.
                let limits = try OpenTypeStretchLimits(parts:min(remainingStretchParts,remainingRules),work:min(remainingStretchWork,work))
                do { plan = try OpenTypeStretchPlanner.planHorizontal(construction:c,target:target,limits:limits) }
                catch OpenTypeStretchFailure.insufficientConstruction {
                    plan = try OpenTypeStretchPlanner.planHorizontalFiniteVariant(construction:c,target:target,limits:limits)
                }
            } catch OpenTypeStretchFailure.insufficientConstruction {
                throw Unsupported(message:"Accent exceeds actual finite horizontal variants and has no sufficient assembly",spans:node.origin.spans)
            } catch OpenTypeStretchFailure.extenderless {
                throw Unsupported(message:"Accent assembly has no extender growth",spans:node.origin.spans)
            } catch OpenTypeStretchFailure.nonGrowing {
                throw Unsupported(message:"Accent assembly is non-growing",spans:node.origin.spans)
            } catch OpenTypeStretchFailure.invalidConstruction(let reason) {
                throw Unsupported(message:"Accent has unusable horizontal MATH data: "+reason,spans:node.origin.spans)
            }
            try charge(plan.workEntries)
            remainingStretchWork -= plan.workEntries; remainingStretchParts -= plan.glyphs.count
            remainingRules -= plan.glyphs.count
            originalPlan = plan
            physical = try plan.glyphs.map {
                let original = try metrics.glyph($0.glyph,in:plan.constructionKey)
                let glyph = try chosen(original)
                return (glyph,glyph.glyph == original.glyph ? nil:original,try metrics.data.points($0.offset,at:size).value)
            }
            if plan.kind == .variant, let glyph = physical.first?.glyph {
                let attachment = try OpenTypeAccentPolicy.attachment(advance:glyph.advance,explicit:metrics.data.topAccentAttachment(of:glyph.glyph))
                accentAttachment = try metrics.data.points(attachment,at:size).value
            } else {
                accentAttachment = try metrics.data.points(plan.extent,at:size).value/2
            }
        } else {
            guard remainingRules > 0 else { throw ContractError.limitExceeded("Aggregate accent output budget") }
            remainingRules -= 1
            let original = try metrics.glyph(for:scalar)
            let glyph = try chosen(original)
            physical = [(glyph,glyph.glyph == original.glyph ? nil:original,0)]
            let attachment = try OpenTypeAccentPolicy.attachment(advance:glyph.advance,explicit:metrics.data.topAccentAttachment(of:glyph.glyph))
            accentAttachment = try metrics.data.points(attachment,at:size).value
        }
        guard !physical.isEmpty, physical.allSatisfy({ $0.glyph.inkWidth.value > 0 && $0.glyph.inkHeight.value > 0 }) else {
            throw Unsupported(message:"Accent has no actual prepared outline extent",spans:node.origin.spans)
        }
        let baseAttachment: Double
        if intent.nucleus == .character, let anchor = body.anchor {
            let advance = try metrics.data.advance(of:anchor.glyph)
            let attachment = try OpenTypeAccentPolicy.attachment(advance:advance,explicit:metrics.data.topAccentAttachment(of:anchor.glyph))
            baseAttachment = try metrics.data.points(attachment,at:DrawingPoints(anchor.size)).value
        } else { baseAttachment = body.width/2 }
        let accentTop = try physical.map { try metrics.data.points(FontDesignUnits($0.glyph.inkY.value+$0.glyph.inkHeight.value),at:size).value }.max() ?? 0
        let baseline = try OpenTypeAccentPolicy.baseline(placement:intent.kind.placement,bodyTop:body.top,bodyBottom:body.bottom,
            accentTop:accentTop,accentBaseHeight:metrics.data.points(metrics.data.length(.accentBaseHeight),at:size).value,
            underGap:metrics.data.points(metrics.data.length(.underbarVerticalGap),at:size).value)
        var result = OpenTypeBox(); result.width = body.width
        try append(body,to:&result)
        if intent.nucleus == .character, intent.kind.placement == .above {
            result.accentScriptBase = try .init(owner:node.id,advance:body.width,originX:0,extent:body.extent(),anchor:body.anchor,
                operatorItalicCorrection:body.operatorItalicCorrection)
        }
        for item in physical {
            try charge(1)
            let g = item.glyph, x = baseAttachment-accentAttachment+item.x
            if let original = item.original {
                try charge(1)
                guard result.physicalSelections.count < 16_384 else { throw ContractError.limitExceeded("Physical accent inspection records") }
                result.physicalSelections.append(try .init(role:.flattenedAboveAccentChosenMark,nodeID:node.id,accentOwner:node.id,
                    sourceOrigin:node.origin,logicalScalar:scalar,style:style.math,cramped:style.cramped,original:original,substitute:g,
                    originalConstruction:originalPlan,pointSize:size,nucleusPointSize:nucleusSize,baseInkTop:height?.inkTop,
                    resource:metrics.identity,origin:.init(x:DrawingPoints(x),y:DrawingPoints(baseline))))
            }
            func p(_ value: FontDesignUnits) throws -> Double { try metrics.data.points(value,at:size).value }
            result.glyphs.append(.init(glyph:g.glyph,size:size.value,x:x,y:baseline,node:node.id))
            let ink = try Ink(minX:x+p(g.inkX),minY:baseline+p(g.inkY),
                maxX:x+p(FontDesignUnits(g.inkX.value+g.inkWidth.value)),
                maxY:baseline+p(FontDesignUnits(g.inkY.value+g.inkHeight.value)))
            result.ink = result.ink.map { $0.union(ink) } ?? ink
        }
        return result
    }

    private mutating func additionalDecoration(_ node: NotationNode, intent: DecorationIntent, body: OpenTypeBox,
                                              style: OpenTypeStyle, size: DrawingPoints) throws -> OpenTypeBox {
        guard body.width >= 0 else { throw Unsupported(message:"Negative native decoration body advance",spans:node.origin.spans) }
        guard let scalar = OpenTypeDecorationContract.decorationScalars[intent.kind] else {
            throw Unsupported(message:"Decoration lacks its exact v4 physical role",spans:node.origin.spans)
        }
        guard remainingRules > 0, remainingStretchParts > 0, remainingStretchWork > 0, work > 0 else {
            throw ContractError.limitExceeded("Aggregate horizontal decoration budget")
        }
        let construction = try metrics.decorationConstruction(for:intent.kind)
        let target = try OpenTypeConstructionScale.targetAtLeast(body.width,size:size,unitsPerEm:metrics.identity.font.unitsPerEm)
        let plan: OpenTypeStretchPlan
        do {
            plan = try OpenTypeStretchPlanner.planHorizontal(construction:construction,target:target,
                limits:.init(parts:min(remainingStretchParts,remainingRules),work:min(remainingStretchWork,work)))
        } catch OpenTypeStretchFailure.insufficientConstruction {
            throw Unsupported(message:""+intent.kind.rawValue+" exceeds its finite original horizontal construction",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.extenderless {
            throw Unsupported(message:"Decoration has no extender growth",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.nonGrowing {
            throw Unsupported(message:"Decoration assembly is non-growing",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.invalidConstruction(let reason) {
            throw Unsupported(message:"Original horizontal construction: "+reason,spans:node.origin.spans)
        }
        try charge(plan.workEntries)
        remainingStretchWork -= plan.workEntries; remainingStretchParts -= plan.glyphs.count; remainingRules -= plan.glyphs.count
        let physical = try plan.glyphs.map { try metrics.glyph($0.glyph,in:plan.constructionKey) }
        guard !physical.isEmpty, physical.allSatisfy({ $0.inkWidth.value > 0 && $0.inkHeight.value > 0 }) else {
            throw Unsupported(message:"Native decoration has no actual prepared outline",spans:node.origin.spans)
        }
        let bottom = try physical.map { try metrics.data.points($0.inkY,at:size).value }.reduce(.infinity, min)
        let top = try physical.map { try metrics.data.points(FontDesignUnits($0.inkY.value+$0.inkHeight.value),at:size).value }.reduce(-.infinity, max)
        // The body is below an above mark, and above a below mark. Read the
        // corresponding actual MATH stretch-stack ink gap; no SVG/pixel recipe.
        let gap = try metrics.data.points(metrics.data.length(intent.kind.placement == .above ? .stretchStackGapBelowMin:.stretchStackGapAboveMin),at:size).value
        let geometry = try OpenTypeHorizontalDecorationGeometry.plan(body:structural(body),
            markExtent:metrics.data.points(plan.extent,at:size).value,markBottom:bottom,markTop:top,gap:gap,placement:intent.kind.placement)
        var result = OpenTypeBox(); result.width = geometry.advance
        try append(body,to:&result,x:geometry.bodyX)
        if intent.kind.recipe == .stretchAccent, intent.kind.placement == .above, intent.nucleus == .character {
            result.accentScriptBase = try .init(owner:node.id,advance:body.width,originX:geometry.bodyX,
                extent:body.extent(),anchor:body.anchor,operatorItalicCorrection:body.operatorItalicCorrection)
        }
        var placements: [OpenTypeDelimiterGlyphPlacement] = []
        let scale = size.value/Double(metrics.identity.font.unitsPerEm)
        for (index,part) in plan.glyphs.enumerated() {
            try charge(1)
            let glyph = physical[index], x = geometry.markX+(try metrics.data.points(part.offset,at:size).value)
            let y = geometry.baseline
            result.glyphs.append(.init(glyph:glyph.glyph,size:size.value,x:x,y:y,node:node.id))
            let ink = try Ink(minX:x+metrics.data.points(glyph.inkX,at:size).value,
                minY:y+metrics.data.points(glyph.inkY,at:size).value,
                maxX:x+metrics.data.points(FontDesignUnits(glyph.inkX.value+glyph.inkWidth.value),at:size).value,
                maxY:y+metrics.data.points(FontDesignUnits(glyph.inkY.value+glyph.inkHeight.value),at:size).value)
            result.ink = result.ink.map { $0.union(ink) } ?? ink
            placements.append(try .init(measurement:glyph,x:FontDesignUnits(x/scale),baseline:FontDesignUnits(y/scale)))
        }
        result.logicalBottom = geometry.logicalBottom; result.logicalTop = geometry.logicalTop
        result.constructionSelections.append(.init(kind:.horizontalDecoration,nodeID:node.id,sourceOrigin:node.origin,
            logicalScalar:scalar,style:style.math,cramped:style.cramped,pointSize:size,plan:plan,displayOperator:nil,
            placements:placements,origin:.init(x:.zero,y:.zero)))
        return result
    }

    private mutating func ruleDecoration(_ node: NotationNode, kind: DecorationKind,
                                        body: OpenTypeBox, size: DrawingPoints) throws -> OpenTypeBox {
        guard body.width >= 0 else { throw Unsupported(message:"Negative intrinsic rule base advance is outside native metrics",spans:node.origin.spans) }
        var p = try OpenTypeLineParameters(data:metrics.data,size:size,placement:kind.placement)
        p.thickness = settings.rule(p.thickness, em: size.value)
        let g = try OpenTypeLineDecorationGeometry.plan(kind:kind,body:structural(body),parameters:p)
        var result = OpenTypeBox(); result.width = body.width
        try append(body,to:&result)
        result.logicalBottom = g.logicalBottom; result.logicalTop = g.logicalTop
        if g.paintsRule {
            guard remainingRules > 0 else { throw ContractError.limitExceeded("Aggregate rule budget") }
            remainingRules -= 1
            result.rules.append(.init(x:0,y:g.ruleBottom,width:g.ruleWidth,height:g.ruleThickness,node:node.id))
            let ink = Ink(minX:0,minY:g.ruleBottom,maxX:g.ruleWidth,maxY:g.ruleBottom+g.ruleThickness)
            result.ink = result.ink.map { $0.union(ink) } ?? ink
        }
        return result
    }

    private mutating func segmentDecoration(_ node: NotationNode, intent: DecorationIntent,
                                           body: OpenTypeBox, size: DrawingPoints) throws -> OpenTypeBox {
        guard body.width >= 0 else { throw Unsupported(message:"Negative intrinsic segment base advance is outside native metrics",spans:node.origin.spans) }
        let kind = intent.kind
        let parameters = try OpenTypeLineParameters(data:metrics.data,size:size,placement:kind.placement)
        let axis = try metrics.data.points(metrics.data.length(.axisHeight),at:size).value
        let plan = try OpenTypeLineSegmentGeometry.plan(kind:kind,body:structural(body),localSize:size,axis:axis,parameters:parameters)
        let elements = plan.vertices.count+1
        guard elements <= remainingRules else { throw ContractError.limitExceeded("Aggregate polygon element budget") }
        remainingRules -= elements
        var result = OpenTypeBox(); result.width = plan.advance
        try append(body,to:&result,x:plan.bodyX)
        if intent.nucleus == .character, kind.placement == .above {
            // Source character-accent script delegation uses the inner body's
            // advance/anchor, independently of the segment's minimum span.
            result.accentScriptBase = try .init(owner:node.id,advance:body.width,originX:plan.bodyX,extent:body.extent(),anchor:body.anchor,
                operatorItalicCorrection:body.operatorItalicCorrection)
        }
        result.polygons.append(.init(vertices:plan.vertices,x:0,y:0,node:node.id))
        let bottom = plan.vertices.map(\.y.value).min() ?? 0, top = plan.vertices.map(\.y.value).max() ?? 0
        let ink = Ink(minX:0,minY:bottom,maxX:plan.advance,maxY:top)
        result.ink = result.ink.map { $0.union(ink) } ?? ink
        result.logicalBottom = plan.logicalBottom; result.logicalTop = plan.logicalTop
        return result
    }

    private mutating func structuralFraction(_ node: NotationNode, numerator: OpenTypeBox,
                                            denominator: OpenTypeBox, style: OpenTypeStyle) throws -> OpenTypeBox {
        guard case .fraction(_,_,_,let bar) = node.kind else { throw ContractError.invalid("Missing original fraction kind") }
        guard numerator.width >= 0, denominator.width >= 0 else { throw Unsupported(message:"Negative intrinsic fraction child advance is outside native metrics",spans:node.origin.spans) }
        let size = try metrics.size(for:style.math,at:style.size,nominal:request.nominalSize)
        let intent = node.generalizedFractionIntent
        var numerator = numerator
        if intent?.isContinued == true {
            let height = try OpenTypeSourceLength.points(FeatureLength(value:8.5,unit:.pt),nominal:request.nominalSize,local:size,data:metrics.data, settings: .standard)
            let depth = try OpenTypeSourceLength.points(FeatureLength(value:3.5,unit:.pt),nominal:request.nominalSize,local:size,data:metrics.data, settings: .standard)
            numerator.logicalTop = max(numerator.top,height)
            numerator.logicalBottom = min(numerator.bottom,-depth)
        }
        var core: OpenTypeBox
        if bar {
            let override: Double?
            if let intent, case .explicit(let length) = intent.thickness {
                override = try OpenTypeSourceLength.points(length,nominal:request.nominalSize,local:size,data:metrics.data, settings: settings)
            } else { override = nil }
            core = try fraction(node.id,numerator:numerator,denominator:denominator,style:style,thicknessOverride:override)
        } else {
            let p = try OpenTypeStackParameters(data:metrics.data,size:size,display:style.math == .display)
            let g = try OpenTypeBarlessFractionGeometry.plan(
                numerator:.init(advance:numerator.width,bottom:numerator.bottom,top:numerator.top),
                denominator:.init(advance:denominator.width,bottom:denominator.bottom,top:denominator.top),
                parameters:p,leftPadding:0,rightPadding:0)
            core = OpenTypeBox(); core.width = g.advance
            try append(numerator,to:&core,x:g.numeratorX,y:g.numeratorRise)
            try append(denominator,to:&core,x:g.denominatorX,y:-g.denominatorDrop)
            core.logicalBottom = g.logicalBottom; core.logicalTop = g.logicalTop
        }
        let left = try fractionDelimiter(node,definitionID:intent?.leftDelimiterID,left:true,body:core,style:style,size:size)
        let right: OpenTypeBox
        if intent?.isContinued == true { right = OpenTypeBox() }
        else { right = try fractionDelimiter(node,definitionID:intent?.rightDelimiterID,left:false,body:core,style:style,size:size) }
        var result = OpenTypeBox(); result.width = left.width+core.width+right.width
        try append(left,to:&result); try append(core,to:&result,x:left.width)
        try append(right,to:&result,x:left.width+core.width)
        return result
    }

    private mutating func fractionDelimiter(_ node: NotationNode, definitionID: String?, left: Bool,
                                          body: OpenTypeBox, style: OpenTypeStyle,
                                          size: DrawingPoints) throws -> OpenTypeBox {
        guard let id = definitionID else {
            var null = OpenTypeBox(); null.width = 0.12*request.nominalSize.value
            return null
        }
        guard OpenTypeStructuralContract.delimiterIDs.contains(id),
              let definition = OperatorDelimiterContract.delimiterDefinition(id:id) else {
            throw Unsupported(message:"Fraction delimiter outside exact selected logical contract",spans:node.origin.spans)
        }
        if definition.logicalText.isEmpty {
            var null = OpenTypeBox(); null.width = 0.12*request.nominalSize.value
            return null
        }
        let scalars = definition.logicalText.unicodeScalars
        guard scalars.count == 1, let scalar = scalars.first?.value,
              OpenTypeStructuralContract.logicalScalars.contains(scalar) else {
            throw Unsupported(message:"Fraction delimiter requires one selected original logical scalar",spans:node.origin.spans)
        }
        let target = try structuralFenceTarget(body:body,style:style,size:size)
        let plan = try structuralPlan(node:node,scalar:scalar,target:target,prepaid:0)
        let extent = try metrics.data.points(plan.extent,at:size).value
        let axis = try metrics.data.points(metrics.data.length(.axisHeight),at:size).value
        // Existing physical materialization is shared. The original fraction
        // node owns these implicit signs; there is no invented source fence.
        var box = try constructionBox(node,scalar:scalar,kind:left ? .fractionLeftDelimiter:.fractionRightDelimiter,
            plan:plan,bottom:axis-extent/2,style:style,size:size)
        box.anchor = nil; box.operatorItalicCorrection = nil
        return box
    }

    private mutating func fraction(_ id: NodeID, numerator: OpenTypeBox, denominator: OpenTypeBox,
                               style: OpenTypeStyle, thicknessOverride: Double? = nil) throws -> OpenTypeBox {
        let localSize = try metrics.size(for:style.math,at:style.size,nominal:request.nominalSize)
        let base = try OpenTypeFractionParameters(data:metrics.data,size:localSize,display:style.math == .display)
        let parameters: OpenTypeFractionParameters
        // genfrac.ts makeLineSpan: the bar is at least minRuleThickness thick.
        let thickness = settings.rule(thicknessOverride ?? base.thickness, em: localSize.value)
        if thickness != base.thickness {
            parameters = try .init(axis:base.axis,thickness:thickness,numeratorShift:base.numeratorShift,
                denominatorShift:base.denominatorShift,numeratorGap:base.numeratorGap,denominatorGap:base.denominatorGap)
        } else { parameters = base }
        let plan = try OpenTypeFractionGeometry.plan(
            numerator:.init(advance:numerator.width,bottom:numerator.bottom,top:numerator.top),
            denominator:.init(advance:denominator.width,bottom:denominator.bottom,top:denominator.top),parameters:parameters)
        var result = OpenTypeBox(); result.width = plan.advance
        try append(numerator,to:&result,x:plan.numeratorX,y:plan.numeratorRise)
        try append(denominator,to:&result,x:plan.denominatorX,y:-plan.denominatorDrop)
        result.logicalTop = plan.logicalTop; result.logicalBottom = plan.logicalBottom
        if plan.paintsRule {
            guard remainingRules > 0 else { throw ContractError.limitExceeded("O2 aggregate glyph/rule output budget") }
            remainingRules -= 1
            result.rules.append(.init(x:0,y:plan.ruleBottom,width:plan.advance,height:plan.ruleThickness,node:id))
            let ruleInk = Ink(minX:0,minY:plan.ruleBottom,maxX:plan.advance,maxY:plan.ruleBottom+plan.ruleThickness)
            result.ink = result.ink.map { $0.union(ruleInk) } ?? ruleInk
        }
        return result
    }

    private mutating func scripts(base: OpenTypeBox, upper: OpenTypeBox?, lower: OpenTypeBox?,
                              style: OpenTypeStyle, size: DrawingPoints, sourceBase: NodeID) throws -> OpenTypeBox {
        let parameters = try OpenTypeScriptParameters(data:metrics.data,size:size)
        let inner = structural && base.accentScriptBase?.owner == sourceBase ? base.accentScriptBase:nil
        let scriptAdvance = inner.map { $0.originX+$0.advance } ?? base.width
        let anchor: OpenTypeAnchor?
        let operatorCorrection: Double?
        let extent: OpenTypeScriptExtent
        if let inner {
            anchor = inner.anchor; operatorCorrection = inner.operatorItalicCorrection; extent = inner.extent
        } else {
            anchor = base.anchor; operatorCorrection = base.operatorItalicCorrection; extent = try base.extent()
        }
        let baseExtent: OpenTypeScriptExtent
        if let anchor, try metrics.data.isExtendedShape(anchor.glyph) {
            baseExtent = try .init(bottom:extent.bottom,top:extent.top,scalar:false)
        } else { baseExtent = extent }
        let plan = try OpenTypeScriptGeometry.vertical(base:baseExtent,upper:upper?.extent(),lower:lower?.extent(),cramped:style.cramped,parameters:parameters)
        var result = OpenTypeBox(); result.width = base.width; result.atomClass = base.atomClass
        try append(base,to:&result)
        if let upper {
            let correction: Double
            if let value = operatorCorrection { correction = value }
            else if let anchor, let value = try metrics.data.italicCorrection(of:anchor.glyph) {
                correction = try metrics.data.points(value,at:DrawingPoints(anchor.size)).value
            } else { correction = 0 }
            let x = scriptAdvance + correction + (try kern(base:base,script:upper,shift:plan.upperRise,upper:true,accentBase:inner))
            try append(upper,to:&result,x:x,y:plan.upperRise)
            result.width = max(result.width,x+upper.width+parameters.spaceAfter)
        }
        if let lower {
            let x = scriptAdvance + (try kern(base:base,script:lower,shift:plan.lowerDrop,upper:false,accentBase:inner))
            try append(lower,to:&result,x:x,y:-plan.lowerDrop)
            result.width = max(result.width,x+lower.width+parameters.spaceAfter)
        }
        return result
    }

    private mutating func braceBasePlacement(_ original: NodeID) throws -> DecorationPlacement? {
        var id = original, depth = 0
        while true {
            try charge(1)
            guard depth <= min(128,request.notation.budgets.depth), let node = nodes[id] else {
                throw ContractError.limitExceeded("Actual brace label owner lookup")
            }
            if let intent = node.decorationIntent { return intent.kind.recipe == .brace ? intent.kind.placement : nil }
            if node.operatorIntent != nil || node.fenceIntent != nil { return nil }
            switch node.kind {
            case .group(let child): id = child
            case .row(let children) where children.count == 1: id = children[0]
            default: return nil
            }
            depth += 1
        }
    }

    private mutating func usesLimits(base id: NodeID, placement: AttachmentPlacement, style: MathStyle) throws -> Bool {
        if placement == .side { return false }
        if placement == .limits { return true }
        var id = id, depth = 0
        while true {
            try charge(1)
            guard depth <= min(128,request.notation.budgets.depth), let node = nodes[id] else {
                throw ContractError.limitExceeded("Operator attachment lookup")
            }
            if let intent = node.operatorIntent { return intent.usesLimits(in:style) }
            switch node.kind {
            case .largeOperator(_,_,let limits): return limits == .always || (limits == .display && style == .display)
            case .group(let child): id = child
            case .row(let children) where children.count == 1: id = children[0]
            default: return false
            }
            depth += 1
        }
    }

    private func structural(_ box: OpenTypeBox) throws -> OpenTypeStructuralExtent {
        try .init(advance:box.width,bottom:box.bottom,top:box.top)
    }

    private mutating func braceLabel(base: OpenTypeBox, label: OpenTypeBox,
                                     placement: DecorationPlacement, size: DrawingPoints) throws -> OpenTypeBox {
        let plan = try OpenTypeBraceLabelGeometry.plan(base:structural(base), label:structural(label),
                                                       placement:placement, size:size)
        var result = OpenTypeBox(); result.width = plan.advance; result.atomClass = base.atomClass
        try append(base,to:&result,x:plan.baseX)
        try append(label,to:&result,x:plan.labelX,y:plan.labelBaseline)
        result.logicalBottom = plan.logicalBottom; result.logicalTop = plan.logicalTop
        return result
    }

    private mutating func limits(base: OpenTypeBox, upper: OpenTypeBox?, lower: OpenTypeBox?,
                                 size: DrawingPoints) throws -> OpenTypeBox {
        let correction: Double
        if let value = base.operatorItalicCorrection { correction = value }
        else if let anchor = base.anchor, let value = try metrics.data.italicCorrection(of:anchor.glyph) {
            correction = try metrics.data.points(value,at:DrawingPoints(anchor.size)).value
        } else { correction = 0 }
        let plan = try OpenTypeLimitGeometry.plan(base:structural(base),upper:upper.map(structural),lower:lower.map(structural),
            italicCorrection:correction,parameters:.init(data:metrics.data,size:size))
        var result = OpenTypeBox(); result.width = plan.advance; result.atomClass = base.atomClass
        try append(base,to:&result,x:plan.baseX)
        if let upper, let x = plan.upperX, let y = plan.upperBaseline { try append(upper,to:&result,x:x,y:y) }
        if let lower, let x = plan.lowerX, let y = plan.lowerBaseline { try append(lower,to:&result,x:x,y:y) }
        result.logicalBottom = plan.logicalBottom; result.logicalTop = plan.logicalTop
        return result
    }

    /// Shared new-profile planning only. A projected operator's base scalar is
    /// already charged; radical signs and automatic endpoints are not. All extra
    /// physical output and every planning operation retain aggregate ceilings.
    private mutating func structuralPlan(node: NotationNode, scalar: UInt32, target: FontDesignUnits,
                                         prepaid: Int) throws -> OpenTypeStretchPlan {
        guard (0...1).contains(prepaid), remainingRules+prepaid > 0,
              remainingStretchParts > 0, remainingStretchWork > 0, work > 0 else {
            throw OpenTypeLayoutFailure(code:.resourceExhausted,message:"Aggregate construction budget",spans:node.origin.spans)
        }
        let construction = try metrics.verticalConstruction(for:scalar)
        let plan: OpenTypeStretchPlan
        do {
            plan = try OpenTypeStretchPlanner.plan(construction:construction,target:target,
                limits:.init(parts:min(remainingStretchParts,remainingRules+prepaid),work:min(remainingStretchWork,work)))
        } catch OpenTypeStretchFailure.insufficientConstruction {
            throw Unsupported(message:"Has no sufficient ready variant or assembly",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.extenderless {
            throw Unsupported(message:"Assembly has no extender growth",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.nonGrowing {
            throw Unsupported(message:"Assembly is non-growing",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.invalidConstruction(let reason) {
            throw Unsupported(message:"Unusable construction: "+reason,spans:node.origin.spans)
        }
        try charge(plan.workEntries)
        remainingStretchWork -= plan.workEntries
        let extra = max(0,plan.glyphs.count-prepaid)
        guard extra <= remainingRules, plan.glyphs.count <= remainingStretchParts else {
            throw ContractError.limitExceeded("Aggregate physical output budget")
        }
        remainingRules -= extra; remainingStretchParts -= plan.glyphs.count
        return plan
    }

    private func constructionWidth(_ plan: OpenTypeStretchPlan) throws -> Double {
        try plan.glyphs.map { try metrics.glyph($0.glyph,in:plan.constructionKey).advance.value }.max() ?? 0
    }

    /// Bottom-aligned construction policy, with actual measured ink retained
    /// separately from MATH fullAdvance/overlap geometry. No renderer offset.
    private mutating func constructionBox(_ node: NotationNode, scalar: UInt32,
        kind: OpenTypeConstructionSelection.Kind, plan: OpenTypeStretchPlan,
        x: Double = 0, bottom: Double, style: OpenTypeStyle, size: DrawingPoints,
        displayOperator: OpenTypeDisplayOperatorPlan? = nil) throws -> OpenTypeBox {
        let width = try constructionWidth(plan)
        let upem = Double(metrics.identity.font.unitsPerEm)
        func p(_ v: Double) throws -> Double { try metrics.data.points(FontDesignUnits(v),at:size).value }
        var box = OpenTypeBox(), placements: [OpenTypeDelimiterGlyphPlacement] = []
        for part in plan.glyphs {
            try charge(1)
            let measurement = try metrics.glyph(part.glyph,in:plan.constructionKey)
            let localX = (width-measurement.advance.value)/2
            let baseline = bottom + (try p(part.offset.value-measurement.inkY.value))
            let pointX = x + (try p(localX))
            box.glyphs.append(.init(glyph:part.glyph,size:size.value,x:pointX,y:baseline,node:node.id))
            if measurement.inkWidth.value > 0, measurement.inkHeight.value > 0 {
                let ink = try Ink(minX:pointX+p(measurement.inkX.value),minY:baseline+p(measurement.inkY.value),
                    maxX:pointX+p(measurement.inkX.value+measurement.inkWidth.value),
                    maxY:baseline+p(measurement.inkY.value+measurement.inkHeight.value))
                box.ink = box.ink.map { $0.union(ink) } ?? ink
            }
            placements.append(try .init(measurement:measurement,x:FontDesignUnits(pointX/size.value*upem),
                baseline:FontDesignUnits(baseline/size.value*upem)))
            if plan.kind == .variant { box.anchor = .init(glyph:part.glyph,size:size.value,baseline:baseline) }
        }
        box.width = try p(width); box.logicalBottom = bottom; box.logicalTop = bottom + (try p(plan.extent.value))
        box.operatorItalicCorrection = try plan.italicCorrection.map { try metrics.data.points($0,at:size).value }
        box.constructionSelections = [.init(kind:kind,nodeID:node.id,sourceOrigin:node.origin,logicalScalar:scalar,
            style:style.math,cramped:style.cramped,pointSize:size,plan:plan,displayOperator:displayOperator,
            placements:placements,origin:.init(x:.zero,y:.zero))]
        return box
    }

    private mutating func radical(_ node: NotationNode, body: OpenTypeBox, degree: OpenTypeBox?,
                                  style: OpenTypeStyle, size: DrawingPoints) throws -> OpenTypeBox {
        var parameters = try OpenTypeRadicalParameters(data:metrics.data,size:size,display:style.math == .display)
        parameters.thickness = settings.rule(parameters.thickness, em: size.value)
        let bodyExtent = try structural(body)
        let target = try OpenTypeRadicalGeometry.target(body:bodyExtent,parameters:parameters)
        let designTarget = try OpenTypeConstructionScale.targetAtLeast(target,size:size,unitsPerEm:metrics.identity.font.unitsPerEm)
        let plan = try structuralPlan(node:node,scalar:0x221A,target:designTarget,prepaid:0)
        let extent = try metrics.data.points(plan.extent,at:size).value
        let width = try metrics.data.points(FontDesignUnits(constructionWidth(plan)),at:size).value
        let geometry = try OpenTypeRadicalGeometry.plan(body:bodyExtent,surdAdvance:width,surdExtent:extent,
            degree:degree.map(structural),parameters:parameters)
        let sign = try constructionBox(node,scalar:0x221A,kind:.radical,plan:plan,x:geometry.radicalX,
            bottom:geometry.radicalBottom,style:style,size:size)
        var result = OpenTypeBox(); result.width = geometry.advance
        try append(sign,to:&result)
        try append(body,to:&result,x:geometry.bodyX)
        if let degree, let x = geometry.degreeX, let y = geometry.degreeBaseline { try append(degree,to:&result,x:x,y:y) }
        if geometry.paintsRule {
            guard remainingRules > 0 else { throw ContractError.limitExceeded("Radical overbar output budget") }
            remainingRules -= 1
            result.rules.append(.init(x:geometry.bodyX,y:geometry.ruleBottom,width:geometry.ruleWidth,height:geometry.ruleThickness,node:node.id))
            let ink = Ink(minX:geometry.bodyX,minY:geometry.ruleBottom,maxX:geometry.bodyX+geometry.ruleWidth,
                maxY:geometry.ruleBottom+geometry.ruleThickness)
            result.ink = result.ink.map { $0.union(ink) } ?? ink
        }
        result.logicalBottom = geometry.logicalBottom; result.logicalTop = geometry.logicalTop
        return result
    }

    private mutating func largeOperator(_ node: NotationNode, style: OpenTypeStyle, size: DrawingPoints) throws -> OpenTypeBox {
        if node.operatorIntent?.definition?.kind == .builtInName {
            guard let projected = atoms[node.id], !projected.scalars.isEmpty,
                  projected.atomClass == .operator, projected.variant == .normal else {
                throw ContractError.invalid("Named operator requires B's original upright logical projection")
            }
            // A function label keeps the real font baseline. It is not a large
            // symbol to center on the MATH axis or stretch to a display target.
            var result = try atom(node.id,style:style,size:size,dotlessOwner:nil)
            result.atomClass = .operator; result.anchor = nil
            result.operatorItalicCorrection = 0
            return result
        }
        guard let projected = atoms[node.id], projected.scalars.count == 1,
              let scalar = projected.scalars.first, let definition = node.operatorIntent?.definition,
              definition.kind == .symbol else {
            throw Unsupported(message:"Requires the original symbolic operator semantic record",spans:node.origin.spans)
        }
        let axis = try metrics.data.points(metrics.data.length(.axisHeight),at:size).value
        if style.math == .display, definition.growsInDisplay {
            let target = try metrics.data.scalarLength(.displayOperatorMinHeight)
            guard remainingStretchParts > 0, remainingStretchWork > 0, work > 0 else {
                throw OpenTypeLayoutFailure(code:.resourceExhausted,message:"Display operator planning budget",spans:node.origin.spans)
            }
            // This is a large operator, not a request to stretch a delimiter or
            // radical to a hard target. Preserve a finite ready-variant shortfall.
            let selection: OpenTypeDisplayOperatorPlan
            do {
                selection = try OpenTypeDisplayOperatorPlanner.plan(construction:metrics.verticalConstruction(for:scalar),minimum:target,
                    limits:.init(parts:1,work:min(remainingStretchWork,work)))
            } catch OpenTypeStretchFailure.insufficientConstruction {
                throw Unsupported(message:"Operator has no sufficient or non-base ready variant",spans:node.origin.spans)
            } catch OpenTypeStretchFailure.invalidConstruction(let reason) {
                throw Unsupported(message:"Unusable operator construction: "+reason,spans:node.origin.spans)
            }
            let plan = selection.physicalPlan
            try charge(plan.workEntries); remainingStretchWork -= plan.workEntries
            remainingStretchParts -= 1 // Its one projected scalar was prepaid.
            let extent = try metrics.data.points(plan.extent,at:size).value
            var box = try constructionBox(node,scalar:scalar,kind:.displayOperator,plan:plan,
                bottom:axis-extent/2,style:style,size:size,displayOperator:selection)
            box.atomClass = .operator
            return box
        }
        let base = try atom(node.id,style:style,size:size,dotlessOwner:nil)
        let shift = axis-(base.top+base.bottom)/2
        var result = OpenTypeBox(); result.width = base.width; result.atomClass = .operator
        try append(base,to:&result,y:shift)
        if let anchor = base.anchor {
            result.anchor = .init(glyph:anchor.glyph,size:anchor.size,baseline:shift)
            result.operatorItalicCorrection = try metrics.data.italicCorrection(of:anchor.glyph).map {
                try metrics.data.points($0,at:size).value
            }
        }
        return result
    }

    private mutating func standaloneDelimiter(_ node: NotationNode, style: OpenTypeStyle,
                                             size: DrawingPoints) throws -> OpenTypeBox {
        guard let projected = delimiters[node.id], projected.intent == node.delimiterIntent else {
            throw ContractError.invalid("Missing standalone delimiter")
        }
        switch projected.intent.size {
        case .fixed(_, let index):
            return try fixedDelimiter(node,projected:projected,index:index,style:style,hiddenMiddleOwner:nil)
        case .automatic(let fence, let participates):
            guard projected.intent.side == .middle else {
                throw ContractError.invalid("Automatic delimiter endpoint outside its original fence")
            }
            if !participates {
                return try fixedDelimiter(node,projected:projected,index:1,style:style,hiddenMiddleOwner:fence)
            }
            var box = OpenTypeBox(); box.atomClass = projected.intent.atomClass
            box.spacingStyle = style.math; box.spacingSize = size; box.isClasslessMiddle = true
            box.pendingMiddle = .init(node:node.id,fence:fence,style:style,size:size)
            box.unresolvedMiddles = 1
            return box
        }
    }

    private mutating func fixedDelimiter(_ node: NotationNode, projected: OpenTypeSemanticDelimiter,
                                        index: Int, style: OpenTypeStyle,
                                        hiddenMiddleOwner: NodeID?) throws -> OpenTypeBox {
        try charge(1)
        let size = request.nominalSize, axis = try metrics.data.length(.axisHeight)
        let target = try OpenTypeFixedDelimiterPlanner.target(sizeIndex:index,unitsPerEm:metrics.identity.font.unitsPerEm)
        var box = OpenTypeBox(); box.atomClass = projected.intent.atomClass
        box.spacingStyle = style.math
        box.spacingSize = try metrics.size(for:style.math,at:style.size,nominal:request.nominalSize)
        box.isClasslessMiddle = hiddenMiddleOwner != nil
        let geometry: OpenTypeFixedDelimiterPlacement.Geometry
        let physical: OpenTypeStretchPlan?
        if let scalar = projected.logicalScalar {
            guard remainingRules > 0, remainingStretchParts > 0, remainingStretchWork > 0, work > 0 else {
                throw OpenTypeLayoutFailure(code:.resourceExhausted,message:"Aggregate fixed-delimiter budget",spans:node.origin.spans)
            }
            // Fixed commands use the original logical glyph construction. A
            // hidden automatic middle retains its automatic physical routing.
            let c = try hiddenMiddleOwner == nil ? metrics.verticalConstruction(for:scalar) : metrics.construction(for:scalar)
            let plan: OpenTypeFixedDelimiterPlanner.Plan
            do {
                plan = try OpenTypeFixedDelimiterPlanner.plan(sizeIndex:index,nominalSize:size,data:metrics.data,construction:c,
                    limits:.init(parts:min(remainingStretchParts,remainingRules),work:min(remainingStretchWork,work)))
            } catch OpenTypeStretchFailure.insufficientConstruction {
                throw Unsupported(message:"Fixed delimiter has no sufficient native variant or assembly",spans:node.origin.spans)
            } catch OpenTypeStretchFailure.extenderless {
                throw Unsupported(message:"Fixed delimiter assembly has no extender growth",spans:node.origin.spans)
            } catch OpenTypeStretchFailure.nonGrowing {
                throw Unsupported(message:"Fixed delimiter assembly is non-growing",spans:node.origin.spans)
            } catch OpenTypeStretchFailure.invalidConstruction(let reason) {
                throw Unsupported(message:"Fixed delimiter has unusable MATH construction: " + reason,spans:node.origin.spans)
            }
            try charge(plan.physical.workEntries)
            remainingStretchWork -= plan.physical.workEntries
            remainingStretchParts -= plan.physical.glyphs.count
            remainingRules -= plan.physical.glyphs.count
            geometry = try OpenTypeFixedDelimiterPlacement.materialize(plan,metrics:metrics)
            physical = plan.physical
        } else {
            let advance = try FontDesignUnits(projected.intent.nullPolicy == .texNullSpace ? 0.12*Double(metrics.identity.font.unitsPerEm) : 0)
            geometry = .init(advance:advance,logicalBottom:.zero,logicalTop:.zero,placements:[])
            physical = nil
        }
        func p(_ value: FontDesignUnits) throws -> Double { try metrics.data.points(value,at:size).value }
        for item in geometry.placements {
            let g = item.measurement, x = item.x.value, y = item.baseline.value
            box.glyphs.append(try .init(glyph:g.glyph,size:size.value,x:p(item.x),y:p(item.baseline),node:node.id))
            if g.inkWidth.value > 0, g.inkHeight.value > 0 {
                let ink = try Ink(minX:p(FontDesignUnits(x+g.inkX.value)),minY:p(FontDesignUnits(y+g.inkY.value)),
                    maxX:p(FontDesignUnits(x+g.inkX.value+g.inkWidth.value)),
                    maxY:p(FontDesignUnits(y+g.inkY.value+g.inkHeight.value)))
                box.ink = box.ink.map { $0.union(ink) } ?? ink
            }
        }
        box.width = try p(geometry.advance); box.logicalTop = try p(geometry.logicalTop)
        box.logicalBottom = try p(geometry.logicalBottom)
        if let owner = hiddenMiddleOwner {
            box.selections = [try .init(nodeID:node.id,fenceID:owner,sourceOrigin:node.origin,logicalScalar:projected.logicalScalar,
                intent:projected.intent,style:style.math,cramped:style.cramped,pointSize:size,axis:axis,target:target,
                logicalBottom:geometry.logicalBottom,advance:geometry.advance,
                nullAdvance:DrawingPoints(physical == nil ? box.width:0),plan:physical,placements:geometry.placements,origin:.init(x:.zero,y:.zero))]
        } else {
            box.fixedSelections = [.init(nodeID:node.id,sourceOrigin:node.origin,logicalScalar:projected.logicalScalar,
                intent:projected.intent,style:style.math,cramped:style.cramped,pointSize:size,axis:axis,target:target,
                logicalBottom:geometry.logicalBottom,advance:geometry.advance,plan:physical,
                placements:geometry.placements,origin:.init(x:.zero,y:.zero))]
        }
        return box
    }

    private func structuralFenceTarget(body: OpenTypeBox, style: OpenTypeStyle,
                                       size: DrawingPoints) throws -> FontDesignUnits {
        let axis = try metrics.data.points(metrics.data.length(.axisHeight),at:size).value
        let height = 2*max(0,max(body.top-axis,axis-body.bottom))
        var target = try OpenTypeConstructionScale.targetAtLeast(height,size:size,unitsPerEm:metrics.identity.font.unitsPerEm)
        if style.math == .display {
            target = try .init(max(target.value,metrics.data.scalarLength(.delimitedSubFormulaMinHeight).value))
        }
        return target
    }

    private mutating func structuralFence(_ node: NotationNode, fence: FenceIntent, body: OpenTypeBox,
                                         style: OpenTypeStyle, size: DrawingPoints) throws -> OpenTypeBox {
        var content = body
        if body.unresolvedMiddles > 0 {
            var fragments = body.fragments ?? [body]
            guard fragments.count <= 16_384, fragments.allSatisfy({ $0.fragments == nil }) else {
                throw ContractError.limitExceeded("Middle requires bounded flat atomic fragments")
            }
            try charge(fragments.count)
            var replaced = 0
            for i in fragments.indices {
                if let marker = fragments[i].pendingMiddle {
                    guard marker.fence == node.id, fragments[i].unresolvedMiddles == 1 else {
                        throw ContractError.invalid("Middle differs from its original fence owner")
                    }
                    let target = try structuralFenceTarget(body:body,style:marker.style,size:marker.size)
                    var replacement = try delimiter(marker.node,fenceID:node.id,target:target,
                        axis:metrics.data.length(.axisHeight),style:marker.style,size:marker.size)
                    replacement.spacingStyle = marker.style.math; replacement.spacingSize = marker.size
                    replacement.isClasslessMiddle = true
                    fragments[i] = replacement; replaced += 1
                } else if fragments[i].unresolvedMiddles != 0 {
                    throw Unsupported(message:"Middle is hidden behind a nontransparent sizing boundary",spans:node.origin.spans)
                }
            }
            guard replaced == body.unresolvedMiddles else { throw ContractError.invalid("Incomplete middle replacement") }
            content = try row(fragments,style:style,size:size)
        }
        func local(_ id: NodeID) throws -> (OpenTypeStyle,DrawingPoints) {
            guard let endpoint = nodes[id] else { throw ContractError.invalid("Missing original fence endpoint") }
            let resolved = endpoint.mathStyle.map { style.explicit($0) } ?? style
            return (resolved,try metrics.size(for:resolved.math,at:resolved.size,nominal:request.nominalSize))
        }
        let (ls,lz) = try local(fence.left), (rs,rz) = try local(fence.right)
        let lt = try structuralFenceTarget(body:body,style:ls,size:lz)
        let rt = try structuralFenceTarget(body:body,style:rs,size:rz)
        let left = try delimiter(fence.left,fenceID:node.id,target:lt,axis:metrics.data.length(.axisHeight),style:ls,size:lz)
        let right = try delimiter(fence.right,fenceID:node.id,target:rt,axis:metrics.data.length(.axisHeight),style:rs,size:rz)
        var result = OpenTypeBox(); result.atomClass = .inner
        try append(left,to:&result); try append(content,to:&result,x:left.width)
        try append(right,to:&result,x:left.width+content.width)
        result.width = left.width+content.width+right.width
        return result
    }

    private mutating func buildFence(_ node: NotationNode, fence: FenceIntent, body: OpenTypeBox,
                                    style: OpenTypeStyle, size: DrawingPoints) throws -> OpenTypeBox {
        if structural { return try structuralFence(node,fence:fence,body:body,style:style,size:size) }
        let axis = try metrics.data.length(.axisHeight)
        let upem = Double(metrics.identity.font.unitsPerEm)
        let top = body.top / size.value * upem, bottom = body.bottom / size.value * upem
        var target = try FontDesignUnits(2 * max(0,max(top-axis.value,axis.value-bottom)))
        if style.math == .display {
            target = try FontDesignUnits(max(target.value,metrics.data.scalarLength(.delimitedSubFormulaMinHeight).value))
        }
        let left = try delimiter(fence.left, fenceID:node.id, target:target, axis:axis, style:style, size:size)
        let right = try delimiter(fence.right, fenceID:node.id, target:target, axis:axis, style:style, size:size)
        var result = OpenTypeBox()
        try append(left,to:&result)
        try append(body,to:&result,x:left.width)
        try append(right,to:&result,x:left.width+body.width)
        result.width = left.width + body.width + right.width
        result.atomClass = .inner
        // Composite anchor: scripts do not treat an arbitrary endpoint as the base scalar.
        return result
    }

    private mutating func delimiter(_ id: NodeID, fenceID: NodeID, target: FontDesignUnits,
                                    axis: FontDesignUnits, style: OpenTypeStyle, size: DrawingPoints) throws -> OpenTypeBox {
        try charge(1)
        guard let projected = delimiters[id], let node = nodes[id], node.delimiterIntent == projected.intent,
              case .automatic(let owner, _) = projected.intent.size, owner == fenceID else {
            throw ContractError.invalid("Missing original authenticated O3 fence endpoint")
        }
        var box = OpenTypeBox()
        guard let scalar = projected.logicalScalar else {
            let advance = projected.intent.nullPolicy == .texNullSpace ? 0.12 * request.nominalSize.value : 0
            box.width = advance
            box.selections = [try .init(nodeID:id,fenceID:fenceID,sourceOrigin:node.origin,logicalScalar:nil,
                intent:projected.intent,style:style.math,cramped:style.cramped,pointSize:size,axis:axis,target:target,
                logicalBottom:.zero,advance:FontDesignUnits(advance/size.value*Double(metrics.identity.font.unitsPerEm)),
                nullAdvance:DrawingPoints(advance),plan:nil,placements:[],origin:.init(x:.zero,y:.zero))]
            return box
        }
        let construction = try metrics.construction(for:scalar)
        guard remainingRules > 0, remainingStretchParts > 0, remainingStretchWork > 0, work > 0 else {
            throw OpenTypeLayoutFailure(code:.resourceExhausted,message:"O3 aggregate output/planning budget",spans:node.origin.spans)
        }
        let plan: OpenTypeStretchPlan
        var attemptAccounting: OpenTypeStretchAccounting? = nil
        let budgetsBefore = collectAccounting ? budgetSnapshot : nil
        defer {
            if let attemptAccounting, let budgetsBefore {
                automaticPlannerAttempts += 1
                lastAutomaticAttempt = .init(nodeID:id,fenceID:fenceID,sourceOrigin:node.origin,logicalScalar:scalar,
                    style:style.math,cramped:style.cramped,pointSize:size,axis:axis,attempt:attemptAccounting,
                    budgetsBefore:budgetsBefore,budgetsAfter:budgetSnapshot)
            }
        }
        do {
            let limits = try OpenTypeStretchLimits(parts:min(remainingStretchParts,remainingRules),work:min(remainingStretchWork,work))
            if collectAccounting {
                plan = try OpenTypeStretchPlanner.planObserved(construction:construction,target:target,limits:limits,accounting:&attemptAccounting)
            } else {
                plan = try OpenTypeStretchPlanner.plan(construction:construction,target:target,limits:limits)
            }
        } catch OpenTypeStretchFailure.insufficientConstruction {
            throw Unsupported(message:"O3 delimiter has no sufficient ready variant or assembly",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.extenderless {
            throw Unsupported(message:"O3 delimiter assembly has no extender growth",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.nonGrowing {
            throw Unsupported(message:"O3 delimiter assembly is non-growing",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.invalidConstruction(let reason) {
            throw Unsupported(message:"O3 unusable construction: " + reason,spans:node.origin.spans)
        } catch OpenTypeStretchFailure.budget(let reason) {
            throw OpenTypeLayoutFailure(code:.resourceExhausted,message:"O3 stretch budget: " + reason,spans:node.origin.spans)
        } catch OpenTypeStretchFailure.unrepresentable {
            throw OpenTypeLayoutFailure(code:.resourceExhausted,message:"O3 unrepresentable stretch arithmetic",spans:node.origin.spans)
        }
        try charge(plan.workEntries)
        remainingStretchWork -= plan.workEntries
        guard plan.glyphs.count <= remainingRules else { throw ContractError.limitExceeded("O3 aggregate glyph/rule output budget") }
        remainingRules -= plan.glyphs.count
        remainingStretchParts -= plan.glyphs.count
        var observations: [OpenTypeGlyphMeasurement] = []
        for part in plan.glyphs { observations.append(try metrics.glyph(part.glyph,in:plan.constructionKey)) }
        let width = observations.map(\.advance.value).max() ?? 0
        let logicalBottom = axis.value-plan.extent.value/2
        func p(_ value: Double) throws -> Double { try metrics.data.points(FontDesignUnits(value),at:size).value }
        var placements: [OpenTypeDelimiterGlyphPlacement] = []
        for (index, part) in plan.glyphs.enumerated() {
            let measurement = observations[index]
            let x = (width-measurement.advance.value)/2
            let baseline = logicalBottom+part.offset.value-measurement.inkY.value
            let pointX = try p(x), pointY = try p(baseline)
            box.glyphs.append(.init(glyph:part.glyph,size:size.value,x:pointX,y:pointY,node:id))
            if measurement.inkWidth.value > 0, measurement.inkHeight.value > 0 {
                let ink = try Ink(minX:p(x+measurement.inkX.value),minY:p(baseline+measurement.inkY.value),
                    maxX:p(x+measurement.inkX.value+measurement.inkWidth.value),
                    maxY:p(baseline+measurement.inkY.value+measurement.inkHeight.value))
                box.ink = box.ink.map { $0.union(ink) } ?? ink
            }
            placements.append(try .init(measurement:measurement,x:FontDesignUnits(x),baseline:FontDesignUnits(baseline)))
        }
        box.width = try p(width); box.logicalBottom = try p(logicalBottom)
        box.logicalTop = try p(logicalBottom+plan.extent.value)
        box.selections = [try .init(nodeID:id,fenceID:fenceID,sourceOrigin:node.origin,logicalScalar:scalar,
            intent:projected.intent,style:style.math,cramped:style.cramped,pointSize:size,axis:axis,target:target,
            logicalBottom:FontDesignUnits(logicalBottom),advance:FontDesignUnits(width),nullAdvance:.zero,
            plan:plan,placements:placements,origin:.init(x:.zero,y:.zero))]
        return box
    }

    private func kern(base: OpenTypeBox, script: OpenTypeBox, shift: Double, upper: Bool,
                      accentBase: OpenTypeAccentScriptBase? = nil) throws -> Double {
        func query(_ anchor: OpenTypeAnchor?, _ corner: OpenTypeFontData.Corner, _ y: Double) throws -> Double? {
            guard let anchor else { return nil }
            let relativeY = y-anchor.baseline
            let units = relativeY * Double(metrics.identity.font.unitsPerEm) / anchor.size
            guard units.isFinite else { throw ContractError.limitExceeded("Unrepresentable OpenType kern height") }
            guard let kern = try metrics.data.kern(of:anchor.glyph,corner:corner,at:FontDesignUnits(units)) else { return nil }
            return try metrics.data.points(kern,at:DrawingPoints(anchor.size)).value
        }
        let anchor: OpenTypeAnchor?
        let extent: OpenTypeScriptExtent
        if let accentBase { anchor = accentBase.anchor; extent = accentBase.extent }
        else { anchor = base.anchor; extent = try base.extent() }
        return try OpenTypeScriptGeometry.horizontalKern(base:extent,script:script.extent(),shift:shift,upper:upper,
            baseKern:{ try query(anchor,upper ? .topRight : .bottomRight,$0) },
            scriptKern:{ try query(script.anchor,upper ? .bottomLeft : .topLeft,$0) })
    }
}


/// Live shared-source mixed layout using the same bounded OpenType worker.
package struct OpenTypeSharedTextLayout {
    package let metrics: PreparedOpenTypeMetrics
    private let gate: OpenTypeRequestGate
    package init(metrics: PreparedOpenTypeMetrics, requestGate: OpenTypeRequestGate) throws {
        guard (metrics.profile == .openTypeSharedText), requestGate.profile == metrics.profile,
              metrics.ownerIdentity == requestGate.ownerIdentity, metrics.closure == requestGate.closure else {
            throw ContractError.invalid("Shared text layout owner mismatch")
        }
        self.metrics = metrics; self.gate = requestGate
    }
    package func layout(_ prepared: PreparedOpenTypeSharedText, projection: SharedOpenTypeTextProjection) throws -> LayoutResult {
        try gate.validate(prepared.mathRequest, token: prepared.token)
        let request = prepared.request
        guard prepared.owner == metrics.ownerIdentity, prepared.mathRequest.resources == metrics.closure,
              prepared.mathRequest.notation == request.notation, prepared.notation == request.notation,
              projection.notation == request.notation, request.profile == metrics.profile,
              request.nominalSize == prepared.mathRequest.nominalSize, request.resources.stage == .observed,
              case .openTypeSharedMathText(let identity) = request.resources.resolution, identity == metrics.identity else {
            throw ContractError.invalid("Shared text source, owner or resource mismatch")
        }
        let checked = try SharedOpenTypeTextProjector().project(prepared.notation, profile: prepared.profile)
        guard checked.atoms == projection.atoms, checked.delimiters == projection.delimiters else { throw ContractError.invalid("Shared text projection differs from its source") }
        var worker = try OpenTypeWorker(request: request, metrics: metrics, shared: checked, prepared: prepared)
        return try worker.run()
    }
}
