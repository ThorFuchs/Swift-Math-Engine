import RhoeMathModel
import RhoeMathFontData
import RhoeMathNotation

/// Opt-in one-font source-bound MATH geometry with closed per-profile capabilities.
/// B semantic validation is mandatory; this module never parses source or maps PUA.
public struct OpenTypeLayout: MathLayingOut {
    public static let revision = "W17.C.opentype-layout.v1"
    public static func revision(for profile: LayoutProfile) throws -> String {
        switch profile {
        case .openTypeO1: revision
        case .openTypeO1V2: "W18.C.opentype-layout.root-axis.v2"
        case .openTypeO2: "W18.C.opentype-layout.fractions.v1"
        case .openTypeO3: "W19.C.opentype-layout.delimiters.v1"
        case .openTypeW23: "W23.C.opentype-layout.common.v3"
        case .openTypeW24: "W24.C.opentype-layout.everyday.v1"
        case .openTypeMacroSymbolsV1: "RC1.S2.C.opentype-layout.macro.symbols.v1"
        case .openTypeMacroScriptsV1: "RC1.S2.C.opentype-layout.macro.symbols-scripts.v1"
        case .openTypeMacroStructuresV1: "RC1.S2.C.opentype-layout.macro.structures.v1"
        case .openTypeMacroStructuresV2: "RC1.S2.C.opentype-layout.macro.structures.v2"
        case .openTypeMacroDefinitionsV1: "RC1.S2.C.opentype-layout.macro.definitions.v1"
        case .openTypeMacroDefinitionsV2: "RC1.S2.C.opentype-layout.macro.definitions.v2"
        case .openTypeMacroBuiltinsV1: "RC1.S2.C.opentype-layout.macro.builtins.v1"
        case .openTypeW25: OpenTypeW25Contract.layoutProducer
        case .openTypeW25V2: OpenTypeW26Contract.layoutProducer
        case .openTypeW25V3: OpenTypeW26AccentContract.layoutProducer
        case .openTypeW25V4: OpenTypeW26DecorationContract.layoutProducer
        case .openTypeW25V5: OpenTypeW26DotlessContract.layoutProducer
        case .openTypeRC1BraceLabelsV1: "RC1.C.opentype-layout.brace-labels.v1"
        case .openTypeMacroSharedV1: "RC1.S2.C.opentype-layout.macro.shared.v1"
        case .openTypeMacroSharedV2: "RC1.S2.C.opentype-layout.macro.shared.v2"
        case .openTypeMacroSharedV9: "RC1.S2.C.opentype-layout.macro.shared.v9"
        case .openTypeMacroSharedV10: "RC1.S2.C.opentype-layout.macro.shared.v10"
        case .openTypeMacroSharedV15: "RC1.S2.C.opentype-layout.macro.shared.v15"; case .openTypeMacroSharedV14: "RC1.S2.C.opentype-layout.macro.shared.v14"; case .openTypeMacroSharedV13: "RC1.S2.C.opentype-layout.macro.shared.v13"; case .openTypeMacroSharedV12: "RC1.S2.C.opentype-layout.macro.shared.v12"
        case .openTypeMacroSharedV11: "RC1.S2.C.opentype-layout.macro.shared.v11"
        case .openTypeMacroSharedV8: "RC1.S2.C.opentype-layout.macro.shared.v8"
        case .openTypeMacroSharedV7: "RC1.S2.C.opentype-layout.macro.shared.v7"
        case .openTypeMacroSharedV6: "RC1.S2.C.opentype-layout.macro.shared.v6"
        case .openTypeMacroSharedV5: "RC1.S2.C.opentype-layout.macro.shared.v5"
        case .openTypeMacroSharedV4: "RC1.S2.C.opentype-layout.macro.shared.v4"
        case .openTypeMacroSharedV3: "RC1.S2.C.opentype-layout.macro.shared.v3"
        default: throw ContractError.invalid("Unadmitted OpenType layout profile")
        }
    }
    public let metrics: PreparedOpenTypeMetrics
    private let projection: OpenTypeSemanticProjection
    private let requestGate: OpenTypeRequestGate

    public init(metrics: PreparedOpenTypeMetrics, projection: OpenTypeSemanticProjection,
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

    public func layout(_ request: LayoutRequest) throws -> NativeOutcome {
        try layoutWithSelections(request).outcome
    }

    public func layoutWithSelections(_ request: LayoutRequest) throws -> OpenTypeLayoutEvaluation {
        try evaluation(request,collectAccounting:false)
    }

    /// Diagnostic entry, with the same outcome and one planner evaluation.
    /// Collection does not select new math behavior or bypass the current gate.
    public func layoutWithResourceAccounting(_ request: LayoutRequest) throws -> OpenTypeLayoutEvaluation {
        try evaluation(request,collectAccounting:true)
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
            let prefix = projection.profile == .openTypeW25V2 || projection.profile == .openTypeW25V3 || projection.profile == .openTypeW25V4 || (projection.profile == .openTypeW25V5 || (projection.profile == .openTypeRC1BraceLabelsV1 || (projection.profile == .openTypeMacroSharedV1 || projection.profile == .openTypeMacroSharedV2 || (projection.profile == .openTypeMacroSharedV3 || (projection.profile == .openTypeMacroSharedV4 || (projection.profile == .openTypeMacroSharedV5 || (projection.profile == .openTypeMacroSharedV6 || (projection.profile == .openTypeMacroSharedV7 || (projection.profile == .openTypeMacroSharedV8 || (projection.profile == .openTypeMacroSharedV9 || (projection.profile == .openTypeMacroSharedV10 || (projection.profile == .openTypeMacroSharedV11 || (projection.profile == .openTypeMacroSharedV12 || (projection.profile == .openTypeMacroSharedV13 || (projection.profile == .openTypeMacroSharedV14 || projection.profile == .openTypeMacroSharedV15))))))))))))))) ? "W26 stretch budget: "
                : projection.profile == .openTypeW25 ? "W25 stretch budget: "
                : projection.profile == .openTypeW23 ? "W23 stretch budget: " : "O3 stretch budget: "
            return .failed([diagnostic(.resourceExhausted,prefix + message)])
        } catch OpenTypeStretchFailure.unrepresentable {
            let message = projection.profile == .openTypeW25V2 || projection.profile == .openTypeW25V3 || projection.profile == .openTypeW25V4 || (projection.profile == .openTypeW25V5 || (projection.profile == .openTypeRC1BraceLabelsV1 || (projection.profile == .openTypeMacroSharedV1 || projection.profile == .openTypeMacroSharedV2 || (projection.profile == .openTypeMacroSharedV3 || (projection.profile == .openTypeMacroSharedV4 || (projection.profile == .openTypeMacroSharedV5 || (projection.profile == .openTypeMacroSharedV6 || (projection.profile == .openTypeMacroSharedV7 || (projection.profile == .openTypeMacroSharedV8 || (projection.profile == .openTypeMacroSharedV9 || (projection.profile == .openTypeMacroSharedV10 || (projection.profile == .openTypeMacroSharedV11 || (projection.profile == .openTypeMacroSharedV12 || (projection.profile == .openTypeMacroSharedV13 || (projection.profile == .openTypeMacroSharedV14 || projection.profile == .openTypeMacroSharedV15))))))))))))))) ? "W26 unrepresentable stretch arithmetic"
                : projection.profile == .openTypeW25 ? "W25 unrepresentable stretch arithmetic"
                : projection.profile == .openTypeW23 ? "W23 unrepresentable stretch arithmetic" : "O3 unrepresentable stretch arithmetic"
            return .failed([diagnostic(.resourceExhausted,message)])
        }
    }
    private func diagnostic(_ code: Diagnostic.Code, _ message: String, spans: [SourceSpan] = []) -> Diagnostic {
        .init(code:code,severity:.error,backend:.layout,sourceProfile:projection.document.draft.sources.primary.profile,spans:spans,message:message)
    }
}

private struct OpenTypePlacement {
    let glyph: GlyphID
    let size, x, y: Double
    let node: NodeID
    let font: FontID?
    let clusterNodes: [NodeID]
    let clusterSpans: [SourceSpan]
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
}
private struct OpenTypePolygonPlacement {
    let vertices: [MathPoint]
    let x, y: Double
    let node: NodeID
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
private struct OpenTypePaintedRect {
    let x, y, width, height: Double
    let node: NodeID
    let color: DisplayColor
}
private enum OpenTypeDrawIndex {
    case glyph(Int), rule(Int), polygon(Int), featurePath(Int), paintedRect(Int)
}
private struct OpenTypeBox {
    var width = 0.0
    var ink: Ink?
    var glyphs: [OpenTypePlacement] = []
    var rules: [OpenTypeRulePlacement] = []
    var polygons: [OpenTypePolygonPlacement] = []
    var featurePaths: [(drawing: FeaturePathDrawing, node: NodeID)] = []
    var paintedRects: [OpenTypePaintedRect] = []
    var drawingOrder: [OpenTypeDrawIndex] = []
    mutating func addGlyph(_ value: OpenTypePlacement) { glyphs.append(value); drawingOrder.append(.glyph(glyphs.count - 1)) }
    mutating func addRule(_ value: OpenTypeRulePlacement) { rules.append(value); drawingOrder.append(.rule(rules.count - 1)) }
    mutating func addPolygon(_ value: OpenTypePolygonPlacement) { polygons.append(value); drawingOrder.append(.polygon(polygons.count - 1)) }
    mutating func addFeaturePath(_ value: (drawing: FeaturePathDrawing, node: NodeID)) { featurePaths.append(value); drawingOrder.append(.featurePath(featurePaths.count - 1)) }
    mutating func addPaintedRect(_ value: OpenTypePaintedRect) { paintedRects.append(value); drawingOrder.append(.paintedRect(paintedRects.count - 1)) }
    var selections: [OpenTypeDelimiterSelection] = []
    var constructionSelections: [OpenTypeConstructionSelection] = []
    var fixedSelections: [OpenTypeFixedDelimiterSelection] = []
    var physicalSelections: [OpenTypePhysicalAccentSelection] = []
    var pendingMiddle: OpenTypePendingMiddle?
    var unresolvedMiddles = 0
    var isClasslessMiddle = false
    var accentScriptBase: OpenTypeAccentScriptBase?
    var operatorItalicCorrection: Double?
    // Selected KaTeX text-family digits retain their reference adjacency correction.
    var digitCorrectionFamily: KaTeXFontFace?
    var digitFollowingFamily: KaTeXFontFace?
    var digitItalicCorrection = 0.0
    var spacingStyle: MathStyle?
    var logicalTop: Double?
    var logicalBottom: Double?
    var anchor: OpenTypeAnchor?
    var atomClass = AtomClass.ordinary
    var isExplicitGlue = false
    var spacingSize: DrawingPoints?
    // W24 transparent rows keep flat atomic capsules with fragments=nil.
    // Groups/operators/structures end transparency; input depth therefore does
    // not become recursive Box ownership during cleanup or destruction.
    var fragments: [OpenTypeBox]?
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
    init(_ atom: TextOpenTypeProjection.Atom) {
        nodeID = atom.nodeID; scalars = atom.scalars; atomClass = atom.atomClass; variant = atom.variant
    }
    init(_ atom: TextOpenTypeStyledProjection.Atom) {
        nodeID = atom.nodeID; scalars = atom.scalars; atomClass = atom.atomClass; variant = atom.variant
    }
}

private struct OpenTypeWorker {
    let request: LayoutRequest
    let metrics: PreparedOpenTypeMetrics
    let nodes: [NodeID: NotationNode]
    let atoms: [NodeID: OpenTypeWorkerAtom]
    let textResources: PreparedOpenTypeText?
    let mixedRuns: [NodeID: PreparedOpenTypeMixedText.Run]
    let mixedCovered: Set<NodeID>
    let mixedExpanded: Bool
    let hasMixed: Bool
    let mixedScope: TextOpenTypeStyledScope
    let captureClusters: Bool
    let delimiters: [NodeID: OpenTypeSemanticDelimiter]
    var selections: [OpenTypeDelimiterSelection] = []
    var constructionSelections: [OpenTypeConstructionSelection] = []
    var fixedDelimiterSelections: [OpenTypeFixedDelimiterSelection] = []
    var physicalAccentSelections: [OpenTypePhysicalAccentSelection] = []
    var outputClusters: [OpenTypeTextClusterArchive.Cluster] = []
    private var common: Bool { request.profile == .openTypeW23 || everyday }
    private var everyday: Bool { (request.profile == .openTypeMacroStructuresV2 || (request.profile == .openTypeMacroDefinitionsV1 || (request.profile == .openTypeMacroDefinitionsV2 || request.profile == .openTypeMacroBuiltinsV1))) || request.profile == .openTypeMacroStructuresV1 || request.profile == .openTypeMacroScriptsV1 || request.profile == .openTypeMacroSymbolsV1 || request.profile == .openTypeW24 || structural }
    private var structural: Bool { request.profile == .openTypeW25 || structuralV2 }
    private var structuralV2: Bool { request.profile == .openTypeW25V2 || physicalAccents }
    private var physicalAccents: Bool { request.profile == .openTypeW25V3 || physicalDecorations }
    private var physicalDecorations: Bool { request.profile == .openTypeW25V4 || (request.profile == .openTypeW25V5 || (request.profile == .openTypeRC1BraceLabelsV1 || (request.profile == .openTypeMacroSharedV1 || request.profile == .openTypeMacroSharedV2 || (request.profile == .openTypeMacroSharedV3 || (request.profile == .openTypeMacroSharedV4 || (request.profile == .openTypeMacroSharedV5 || (request.profile == .openTypeMacroSharedV6 || (request.profile == .openTypeMacroSharedV7 || (request.profile == .openTypeMacroSharedV8 || (request.profile == .openTypeMacroSharedV9 || (request.profile == .openTypeMacroSharedV10 || (request.profile == .openTypeMacroSharedV11 || (request.profile == .openTypeMacroSharedV12 || (request.profile == .openTypeMacroSharedV13 || (request.profile == .openTypeMacroSharedV14 || request.profile == .openTypeMacroSharedV15))))))))))))))) }
    private var work = OpenTypeWorkerBudgetSnapshot.geometryWorkLimit
    private var remainingRules: Int
    private var remainingStretchWork = OpenTypeStretchLimits.maximumWork
    private var remainingStretchParts = OpenTypeStretchLimits.maximumParts
    private var featurePathBudget = FeatureWorkBudget()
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
            guard [.openTypeW23,.openTypeW24,.openTypeMacroSymbolsV1,.openTypeMacroScriptsV1,.openTypeMacroStructuresV1,.openTypeMacroStructuresV2,.openTypeMacroDefinitionsV1,.openTypeMacroDefinitionsV2,.openTypeMacroBuiltinsV1,.openTypeW25,.openTypeW25V2,.openTypeW25V3,.openTypeW25V4,.openTypeW25V5,.openTypeRC1BraceLabelsV1,.openTypeMacroSharedV1,.openTypeMacroSharedV2,.openTypeMacroSharedV3,.openTypeMacroSharedV4,.openTypeMacroSharedV5,.openTypeMacroSharedV6,.openTypeMacroSharedV7,.openTypeMacroSharedV8,.openTypeMacroSharedV9, .openTypeMacroSharedV10, .openTypeMacroSharedV11, .openTypeMacroSharedV13, .openTypeMacroSharedV14, .openTypeMacroSharedV15].contains(request.profile) || [.ordinary,.binary,.relation].contains(atom.atomClass) else {
                throw Unsupported(message:"Atom class outside finite O1 row policy",spans:[])
            }
        }
        self.request = request; self.metrics = metrics; self.textResources = nil; self.mixedRuns = [:]; self.mixedCovered = []; self.mixedExpanded = false; self.hasMixed = false; self.mixedScope = .legacy; self.captureClusters = false
        self.collectAccounting = collectAccounting; outputLimit = cap; reservedProjectionScalars = count
        remainingRules = cap - count
        nodes = Dictionary(uniqueKeysWithValues:request.notation.draft.nodes.map { ($0.id,$0) })
        atoms = Dictionary(uniqueKeysWithValues:projection.atoms.map { ($0.nodeID,OpenTypeWorkerAtom($0)) })
        delimiters = Dictionary(uniqueKeysWithValues:projection.delimiters.map { ($0.nodeID,$0) })
    }

    init(request: LayoutRequest, metrics: PreparedOpenTypeMetrics, textProjection: TextOpenTypeProjection,
         textResources: PreparedOpenTypeText) throws {
        let cap = min(65_536, min(request.notation.budgets.drawOperations, request.notation.budgets.tokens))
        var count = 0
        for atom in textProjection.atoms {
            guard atom.scalars.count <= cap - count else { throw ContractError.limitExceeded("OpenType text glyph budget") }
            count += atom.scalars.count
        }
        self.request = request; self.metrics = metrics; self.textResources = textResources; self.mixedRuns = [:]; self.mixedCovered = []; self.mixedExpanded = false; self.hasMixed = false; self.mixedScope = .legacy; self.captureClusters = false
        collectAccounting = false; outputLimit = cap; reservedProjectionScalars = count; remainingRules = cap - count
        nodes = Dictionary(uniqueKeysWithValues: request.notation.draft.nodes.map { ($0.id, $0) })
        atoms = Dictionary(uniqueKeysWithValues: textProjection.atoms.map { ($0.nodeID, OpenTypeWorkerAtom($0)) })
        delimiters = [:]
    }

    init(request: LayoutRequest, metrics: PreparedOpenTypeMetrics, projection: TextOpenTypeStyledProjection,
         mixed: PreparedOpenTypeMixedText, captureClusters: Bool = false) throws {
        let cap = min(65_536, min(request.notation.budgets.drawOperations, request.notation.budgets.tokens))
        let count = projection.atoms.reduce(0) { $0 + $1.scalars.count }
        guard count <= cap, mixed.runs.count <= request.notation.budgets.nodes else { throw ContractError.limitExceeded("Mixed projection budget") }
        self.request = request; self.metrics = metrics; self.textResources = nil
        self.mixedRuns = Dictionary(uniqueKeysWithValues: mixed.runs.map { ($0.owner, $0) })
        self.mixedCovered = Set(mixed.runs.flatMap(\.covered)); self.mixedExpanded = mixed.expanded; self.hasMixed = true; self.mixedScope = mixed.scope; self.captureClusters = captureClusters
        collectAccounting = false; outputLimit = cap; reservedProjectionScalars = count; remainingRules = cap-count
        nodes = Dictionary(uniqueKeysWithValues: request.notation.draft.nodes.map { ($0.id, $0) })
        atoms = Dictionary(uniqueKeysWithValues: projection.atoms.map { ($0.nodeID, OpenTypeWorkerAtom($0)) })
        delimiters = [:]
    }

    init(request: LayoutRequest, metrics: PreparedOpenTypeMetrics, shared: SharedOpenTypeTextProjection,
         prepared: PreparedOpenTypeSharedText) throws {
        let cap = min(65_536, min(request.notation.budgets.drawOperations, request.notation.budgets.tokens))
        let count = shared.atoms.reduce(0) { $0 + $1.scalars.count } + shared.delimiters.count
        guard count <= cap, prepared.runs.count <= request.notation.budgets.nodes else { throw ContractError.limitExceeded("Shared mixed projection budget") }
        self.request = request; self.metrics = metrics; self.textResources = nil
        self.mixedRuns = Dictionary(uniqueKeysWithValues: prepared.runs.map { ($0.owner, $0) })
        self.mixedCovered = Set(prepared.runs.flatMap(\.covered)); self.mixedExpanded = true
        self.hasMixed = true; self.mixedScope = .legacy; self.captureClusters = false
        collectAccounting = false; outputLimit = cap; reservedProjectionScalars = count; remainingRules = cap - count
        nodes = Dictionary(uniqueKeysWithValues: request.notation.draft.nodes.map { ($0.id, $0) })
        atoms = Dictionary(uniqueKeysWithValues: shared.atoms.map { ($0.nodeID, OpenTypeWorkerAtom($0)) })
        delimiters = Dictionary(uniqueKeysWithValues: shared.delimiters.map { ($0.nodeID, $0) })
    }

    mutating func run() throws -> LayoutResult {
        var box = try build(request.notation.draft.root,style:.init(math:request.notation.draft.mode == .display ? .display : .text,cramped:false),depth:0)
        if let width = request.equationWidth {
            let placement = try EquationWidthPlacement.plan(width:width.value,
                body:.init(width:box.width, minX:box.ink?.minX ?? 0, maxX:box.ink?.maxX ?? box.width),
                labels:[], left:false, gap:0)
            if box.width != width.value {
                var framed = OpenTypeBox()
                try append(box, to:&framed, x:placement.bodyX)
                framed.width = width.value; box = framed
            }
        }
        guard box.unresolvedMiddles == 0 else {
            throw Unsupported(message:"Unresolved middle outside its original transparent fence body",spans:[])
        }
        try charge(box.glyphs.count + box.rules.count)
        var operations: [DisplayOperation] = []
        let order: [OpenTypeDrawIndex]
        if box.paintedRects.isEmpty {
            order = box.glyphs.indices.map(OpenTypeDrawIndex.glyph) + box.rules.indices.map(OpenTypeDrawIndex.rule)
                + box.polygons.indices.map(OpenTypeDrawIndex.polygon) + box.featurePaths.indices.map(OpenTypeDrawIndex.featurePath)
        } else {
            guard box.drawingOrder.count == box.glyphs.count + box.rules.count + box.polygons.count + box.featurePaths.count + box.paintedRects.count else {
                throw ContractError.invalid("Incomplete ordered color-box drawing")
            }
            order = box.drawingOrder
        }
        for entry in order {
            switch entry {
            case .glyph(let index):
                let item = box.glyphs[index]
                guard [item.size,item.x,item.y].allSatisfy(\.isFinite) else { throw ContractError.limitExceeded("Nonfinite O1 glyph placement") }
                let glyph = PositionedGlyph(glyph:item.glyph,position:try .init(x:DrawingPoints(item.x),y:DrawingPoints(item.y)))
                if !item.clusterNodes.isEmpty { outputClusters.append(.init(operationIndex: operations.count, nodes: item.clusterNodes, spans: item.clusterSpans)) }
                operations.append(.glyphs(.init(font:item.font ?? metrics.identity.font.id,pointSize:try DrawingPoints(item.size),glyphs:[glyph],node:item.node)))
            case .rule(let index):
                let rule = box.rules[index]
                guard [rule.x,rule.y,rule.width,rule.height].allSatisfy(\.isFinite), rule.width > 0, rule.height > 0 else { throw ContractError.limitExceeded("Unrepresentable OpenType rule placement") }
                operations.append(.fillRule(try .init(origin:.init(x:DrawingPoints(rule.x),y:DrawingPoints(rule.y)), width:DrawingPoints(rule.width),height:DrawingPoints(rule.height)),node:rule.node))
            case .polygon(let index):
                let polygon = box.polygons[index]
                guard !polygon.vertices.isEmpty, polygon.vertices.count <= 12 else { throw ContractError.limitExceeded("W25 native polygon vertex bound") }
                try charge(polygon.vertices.count+1)
                let points = try polygon.vertices.map { try MathPoint(x:DrawingPoints($0.x.value+polygon.x),y:DrawingPoints($0.y.value+polygon.y)) }
                let elements: [PathElement] = [.move(points[0])] + points.dropFirst().map { .line($0) } + [.close]
                operations.append(.fillPath(elements,node:polygon.node))
            case .featurePath(let index):
                let item = box.featurePaths[index], clip = item.drawing.clip
                try charge(item.drawing.elementCount + 4)
                operations.append(.pushState)
                operations.append(.clip(try .init(origin:.init(x:DrawingPoints(clip.minX),y:DrawingPoints(clip.minY)), width:DrawingPoints(clip.maxX-clip.minX),height:DrawingPoints(clip.maxY-clip.minY))))
                operations.append(.fillPath(try item.drawing.elements(),node:item.node)); operations.append(.popState)
            case .paintedRect(let index):
                let rect = box.paintedRects[index]
                try charge(4)
                operations.append(.pushState); operations.append(.setFillColor(rect.color))
                operations.append(.fillRule(try .init(origin:.init(x:DrawingPoints(rect.x),y:DrawingPoints(rect.y)), width:DrawingPoints(rect.width),height:DrawingPoints(rect.height)),node:rect.node))
                operations.append(.popState)
            }
        }
        let ink = box.ink ?? Ink(minX:0,minY:0,maxX:0,maxY:0)
        if everyday, box.width < 0 {
            throw Unsupported(message:(structural ? "W25" : "W24") + " negative whole-formula advance is outside the public metric contract",
                              spans:nodes[request.notation.draft.root]?.origin.spans ?? [])
        }
        let axisSize: DrawingPoints
        if request.profile == .openTypeO1 { axisSize = request.nominalSize }
        else {
            let rootStyle = try rootMathStyle()
            axisSize = try metrics.size(for:rootStyle,nominal:request.nominalSize)
        }
        let formula = try FormulaMetrics(advance:DrawingPoints(box.width),ascent:DrawingPoints(max(0,box.top)),descent:DrawingPoints(max(0,-box.bottom)),
            mathAxis:metrics.data.points(metrics.data.length(.axisHeight),at:axisSize),
            inkBounds:.init(origin:.init(x:DrawingPoints(ink.minX),y:DrawingPoints(ink.minY)),width:DrawingPoints(ink.maxX-ink.minX),height:DrawingPoints(ink.maxY-ink.minY)))
        let painted = try PresentationPaint.apply(operations, notation: request.notation)
        operations = painted.operations
        outputClusters = outputClusters.map { .init(operationIndex: painted.indices[$0.operationIndex], nodes: $0.nodes, spans: $0.spans) }
        let list = try DisplayList(profile:request.profile,resources:hasMixed ? request.resources : metrics.closure,metrics:formula,
            producer:.layoutEngine(revision:hasMixed ? (request.profile == .openTypeMacroSharedV15 ? "RC1.S2.C.opentype-layout.shared-text.v15" : (request.profile == .openTypeMacroSharedV14 || request.profile == .openTypeMacroSharedV15) ? "RC1.S2.C.opentype-layout.shared-text.v14" : (request.profile == .openTypeMacroSharedV13 || (request.profile == .openTypeMacroSharedV14 || request.profile == .openTypeMacroSharedV15)) ? "RC1.S2.C.opentype-layout.shared-text.v13" : (request.profile == .openTypeMacroSharedV12 || (request.profile == .openTypeMacroSharedV13 || (request.profile == .openTypeMacroSharedV14 || request.profile == .openTypeMacroSharedV15))) ? "RC1.S2.C.opentype-layout.shared-text.v12" : request.profile == .openTypeMacroSharedV11 ? "RC1.S2.C.opentype-layout.shared-text.v11" : request.profile == .openTypeMacroSharedV10 ? "RC1.S2.C.opentype-layout.shared-text.v10" : request.profile == .openTypeMacroSharedV9 ? "RC1.S2.C.opentype-layout.shared-text.v9" : request.profile == .openTypeMacroSharedV8 ? "RC1.S2.C.opentype-layout.shared-text.v8" : request.profile == .openTypeMacroSharedV7 ? "RC1.S2.C.opentype-layout.shared-text.v7" : request.profile == .openTypeMacroSharedV6 ? "RC1.S2.C.opentype-layout.shared-text.v6" : request.profile == .openTypeMacroSharedV5 ? "RC1.S2.C.opentype-layout.shared-text.v5" : request.profile == .openTypeMacroSharedV4 ? "RC1.S2.C.opentype-layout.shared-text.v4" : request.profile == .openTypeMacroSharedV3 ? "RC1.S2.C.opentype-layout.shared-text.v3" : request.profile == .openTypeMacroSharedV1 ? "RC1.S2.C.opentype-layout.shared-text.v1" : mixedScope == .expandedRuledFractionsAndEmptyV1 ? "S2.C.STIX-unicode-fraction.v1" : mixedScope == .ruledFractionsAndEmptyV1 ? "S1.C.STIX-mixed-fraction.v1" : mixedExpanded ? "E26.C.STIX-mixed-text.v2" : "E26.C.STIX-mixed-text.v1") : textResources == nil ? OpenTypeLayout.revision(for:request.profile) : textResources?.revision == TextOpenTypeUnicodeResourcePolicy.revision ? "E26.C.opentype-unicode-text.v2" : "E26.C.opentype-text-layout.v1"),operations:operations,budgets:request.notation.budgets,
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
    private mutating func append(_ child: OpenTypeBox, to box: inout OpenTypeBox, x: Double = 0, y: Double = 0) throws {
        try charge(child.glyphs.count + child.rules.count + child.selections.count + child.polygons.count + child.featurePaths.count + child.paintedRects.count)
        if common { try charge(child.constructionSelections.count) }
        if structural {
            try charge(child.fixedSelections.count)
            guard child.unresolvedMiddles <= 16_384-box.unresolvedMiddles else {
                throw ContractError.limitExceeded("W25 pending middle node budget")
            }
            box.unresolvedMiddles += child.unresolvedMiddles
        }
        if physicalAccents {
            try charge(child.physicalSelections.count)
            guard child.physicalSelections.count <= 16_384-box.physicalSelections.count else {
                throw ContractError.limitExceeded("W26 physical accent inspection records")
            }
            for selection in child.physicalSelections { box.physicalSelections.append(try selection.translated(x:x,y:y)) }
        }
        let g = box.glyphs.count, r = box.rules.count, p = box.polygons.count, f = box.featurePaths.count, c = box.paintedRects.count
        for item in child.glyphs { box.glyphs.append(.init(glyph:item.glyph,size:item.size,x:item.x+x,y:item.y+y,node:item.node,font:item.font,clusterNodes:item.clusterNodes,clusterSpans:item.clusterSpans)) }
        for item in child.rules { box.rules.append(.init(x:item.x+x,y:item.y+y,width:item.width,height:item.height,node:item.node)) }
        for item in child.polygons { box.polygons.append(.init(vertices:item.vertices,x:item.x+x,y:item.y+y,node:item.node)) }
        for item in child.featurePaths { box.featurePaths.append((item.drawing.translated(x,y),item.node)) }
        for item in child.paintedRects { box.paintedRects.append(.init(x:item.x+x,y:item.y+y,width:item.width,height:item.height,node:item.node,color:item.color)) }
        for entry in child.drawingOrder {
            switch entry {
            case .glyph(let i): box.drawingOrder.append(.glyph(g + i))
            case .rule(let i): box.drawingOrder.append(.rule(r + i))
            case .polygon(let i): box.drawingOrder.append(.polygon(p + i))
            case .featurePath(let i): box.drawingOrder.append(.featurePath(f + i))
            case .paintedRect(let i): box.drawingOrder.append(.paintedRect(c + i))
            }
        }
        for selection in child.selections { box.selections.append(try selection.translated(x:x,y:y)) }
        for selection in child.constructionSelections { box.constructionSelections.append(try selection.translated(x:x,y:y)) }
        for selection in child.fixedSelections { box.fixedSelections.append(try selection.translated(x:x,y:y)) }
        if let ink = child.ink?.translated(x,y) { box.ink = box.ink.map { $0.union(ink) } ?? ink }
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
        let style = node.mathStyle.map { OpenTypeStyle(math:$0,cramped:false) } ?? inherited
        let size = try metrics.size(for:style.math,nominal:request.nominalSize)
        let first = values.count
        let isTextAccentScope = node.textIntent?.groupedAccent != nil
        if let run = mixedRuns[id], !isTextAccentScope {
            guard mixedExpanded || size == request.nominalSize else { throw Unsupported(message:"Styled text at a scaled math size is not selected",spans:node.origin.spans) }
            let scale = size.value / request.nominalSize.value
            guard scale.isFinite, scale > 0 else { throw ContractError.limitExceeded("Unrepresentable text scale") }
            var box = OpenTypeBox(); box.width = run.advance * scale; box.atomClass = .ordinary
            if let recipe = node.fontRecipe, StyledDigitContract.admits(recipe),
               recipe.physicalFace == .mainItalic, recipe.correction == .textFamilyAdjacency {
                box.digitCorrectionFamily = recipe.physicalFace; box.digitFollowingFamily = recipe.physicalFace
                box.digitItalicCorrection = try KaTeXMetrics.fontStyleCharacter(recipe).italic * size.value
            }
            box.spacingStyle = style.math; box.spacingSize = size
            for g in run.glyphs {
                guard let owner = g.nodes.first, !g.spans.isEmpty else { throw ContractError.invalid("Unbound mixed cluster") }
                try charge(1)
                box.addGlyph(.init(glyph:g.glyph,size:size.value,x:g.x*scale,y:g.y*scale,node:owner,font:g.font ?? run.face,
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
        if everyday, node.glueIntent != nil || node.spaceIntent != nil {
            guard case .row(let children) = node.kind, children.isEmpty,
                  !(node.glueIntent != nil && node.spaceIntent != nil) else {
                throw ContractError.invalid("W24 explicit space requires its original classless empty-row intent")
            }
            var box = OpenTypeBox(); box.isExplicitGlue = true
            box.spacingStyle = style.math; box.spacingSize = size
            if let glue = node.glueIntent {
                box.width = try OpenTypeExplicitSpaceGeometry.advance(glue,localSize:size)
            } else if let space = node.spaceIntent {
                box.width = try OpenTypeExplicitSpaceGeometry.advance(space,localSize:size,nominalSize:request.nominalSize)
            }
            values.append(box); return
        }
        let isRuleDecoration = structural && (node.decorationIntent?.kind == .overline || node.decorationIntent?.kind == .underline)
        let isAccentDecoration = structural && (node.decorationIntent.map {
            $0.kind.recipe == .fixedAccent || OpenTypeAccentPolicy.stretches($0.kind)
        } ?? false)
        let isSegmentDecoration = structural && (node.decorationIntent?.kind == .overlinesegment || node.decorationIntent?.kind == .underlinesegment)
        let isAdditionalDecoration = physicalDecorations && node.decorationIntent.map { OpenTypeW26DecorationContract.decorationScalars[$0.kind] != nil } == true
        if common, (!isRuleDecoration && !isAccentDecoration && !isSegmentDecoration && !isAdditionalDecoration && node.decorationIntent != nil) || node.glueIntent != nil || node.spaceIntent != nil {
            throw Unsupported(message:"W23 decoration/explicit glue/space geometry not implemented",spans:node.origin.spans)
        }
        switch node.kind {
        case .atom:
            if structural, node.delimiterIntent != nil {
                values.append(try standaloneDelimiter(node,style:style,size:size)); return
            }
            if common, node.delimiterIntent != nil {
                throw Unsupported(message:"W23 standalone fixed/middle delimiter geometry not implemented",spans:node.origin.spans)
            }
            var box = try atom(id,style:style,size:size,dotlessOwner:dotlessOwner)
            if common { box.spacingStyle = style.math }
            if everyday { box.spacingSize = size }
            values.append(box)
        case .largeOperator where common:
            var box = try largeOperator(node,style:style,size:size); box.spacingStyle = style.math
            if everyday { box.spacingSize = size }
            values.append(box)
        case .group(let child):
            pending.append(.finish(node,style,size,first,1))
            let childStyle: OpenTypeStyle
            if isAdditionalDecoration, node.decorationIntent?.kind.recipe == .brace {
                childStyle = .init(math:.display,cramped:false)
            } else {
                childStyle = (isRuleDecoration && node.decorationIntent?.kind == .overline)
                    || ((isAccentDecoration || isSegmentDecoration || isAdditionalDecoration) && node.decorationIntent?.kind.placement == .above)
                    ? OpenTypeStyle(math:style.math,cramped:true):style
            }
            let eligible: NodeID?
            if physicalAccents, isAccentDecoration, let intent = node.decorationIntent,
               intent.kind.placement == .above, intent.nucleus == .character { eligible = node.id }
            else if physicalAccents, node.decorationIntent == nil, node.operatorIntent == nil { eligible = dotlessOwner }
            else { eligible = nil }
            pending.append(.enter(child,childStyle,depth+1,eligible))
        case .row(let children):
            if let arrow = node.stretchArrowIntent {
                guard children.count == (arrow.hasLower ? 2 : 1) else { throw ContractError.invalid("Invalid labelled arrow") }
                pending.append(.finish(node,style,size,first,children.count))
                if arrow.hasLower { pending.append(.enter(children[1],style.lower,depth+1,nil)) }
                pending.append(.enter(children[0],style.upper,depth+1,nil))
            } else if let fence = node.fenceIntent {
                guard request.profile == .openTypeO3 || common, children == [fence.left,fence.body,fence.right] else {
                    throw Unsupported(message:"Fence requires exact original O3 children",spans:node.origin.spans)
                }
                pending.append(.finish(node,style,size,first,1))
                pending.append(.enter(fence.body,style,depth+1,nil))
            } else {
                pending.append(.finish(node,style,size,first,children.count))
                let eligible = physicalAccents && children.count == 1 && node.operatorIntent == nil ? dotlessOwner:nil
                for child in children.reversed() { pending.append(.enter(child,style,depth+1,eligible)) }
            }
        case .fraction(let numerator, let denominator, let forced, let bar):
            guard structural || ([.openTypeO2,.openTypeO3,.openTypeW23,.openTypeW24,.openTypeMacroStructuresV1,.openTypeMacroStructuresV2,.openTypeMacroDefinitionsV1,.openTypeMacroDefinitionsV2,.openTypeMacroBuiltinsV1].contains(request.profile) && bar) else {
                throw Unsupported(message:"Fraction requires the finite O2 ruled-fraction profile",spans:node.origin.spans)
            }
            if common && !structural, let intent = node.generalizedFractionIntent,
               intent.thickness != .defaultRule || intent.leftDelimiterID != nil || intent.rightDelimiterID != nil {
                throw Unsupported(message:"W23 generalized fraction geometry not implemented",spans:node.origin.spans)
            }
            let local = structural ? node.generalizedFractionIntent.map { style.generalizedFraction($0.style) } ?? style.fraction(forced) : style.fraction(forced)
            pending.append(.finish(node,style,size,first,2))
            pending.append(.enter(denominator,local.denominator,depth+1,nil))
            pending.append(.enter(numerator,local.numerator,depth+1,nil))
        case .radical(let body, let index) where common:
            pending.append(.finish(node,style,size,first,index == nil ? 1:2))
            if let index { pending.append(.enter(index,.init(math:.scriptScript,cramped:false),depth+1,nil)) }
            pending.append(.enter(body,.init(math:style.math,cramped:true),depth+1,nil))
        case .table(let rows, let intent) where structural:
            try TableContract.validate(rows:rows,intent:intent,budgets:request.notation.budgets)
            if !structuralV2, let authoring = intent.authoring,
               !authoring.horizontalRules.isEmpty || !authoring.verticalRules.isEmpty {
                throw Unsupported(message:"Table rules require a separately implemented native construction policy",spans:node.origin.spans)
            }
            var count = 0
            for row in rows {
                guard row.count <= TableContract.maximumCells-count else { throw ContractError.limitExceeded("W25 table cell budget") }
                count += row.count
            }
            guard intent.rowTags.count <= TableContract.maximumCells - count else { throw ContractError.limitExceeded("Equation label budget") }
            count += intent.rowTags.count
            pending.append(.finish(node,style,size,first,count))
            for tag in intent.rowTags.reversed() { pending.append(.enter(tag.label,.init(math:.text,cramped:false),depth+1,nil)) }
            let cellStyle = OpenTypeStyle(math:intent.cellStyle,cramped:false)
            for row in rows.reversed() { for cell in row.reversed() {
                pending.append(.enter(cell,cellStyle,depth+1,nil))
            } }
        case .scripts(let base, let lower, let upper, let placement) where placement == .side || common:
            if physicalDecorations, placement == .limits, let side = try braceBasePlacement(base) {
                guard (request.profile == .openTypeRC1BraceLabelsV1 || (request.profile == .openTypeMacroSharedV1 || request.profile == .openTypeMacroSharedV2 || (request.profile == .openTypeMacroSharedV3 || (request.profile == .openTypeMacroSharedV4 || (request.profile == .openTypeMacroSharedV5 || (request.profile == .openTypeMacroSharedV6 || (request.profile == .openTypeMacroSharedV7 || (request.profile == .openTypeMacroSharedV8 || (request.profile == .openTypeMacroSharedV9 || (request.profile == .openTypeMacroSharedV10 || (request.profile == .openTypeMacroSharedV11 || (request.profile == .openTypeMacroSharedV12 || (request.profile == .openTypeMacroSharedV13 || (request.profile == .openTypeMacroSharedV14 || request.profile == .openTypeMacroSharedV15)))))))))))))) else {
                    throw Unsupported(message:"W26 brace/bracket label limits remain explicitly unimplemented; original children retained",spans:node.origin.spans)
                }
                guard (side == .above && upper != nil && lower == nil) || (side == .below && lower != nil && upper == nil) else {
                    throw Unsupported(message:"Brace/bracket attachment is outside the finite label policy; original children retained",spans:node.origin.spans)
                }
            }
            pending.append(.finish(node,style,size,first,1+(upper == nil ? 0:1)+(lower == nil ? 0:1)))
            // The old worker visits upper before lower, although the
            // notation carrier lists lower before upper.
            if let lower { pending.append(.enter(lower,style.lower,depth+1,nil)) }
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
            if structural, let decoration = node.decorationIntent {
                if decoration.kind == .overline || decoration.kind == .underline {
                    result = try ruleDecoration(node,kind:decoration.kind,body:children[0],size:size)
                } else if decoration.kind == .overlinesegment || decoration.kind == .underlinesegment {
                    result = try segmentDecoration(node,intent:decoration,body:children[0],size:size)
                } else if physicalDecorations, OpenTypeW26DecorationContract.decorationScalars[decoration.kind] != nil {
                    result = try additionalDecoration(node,intent:decoration,body:children[0],style:style,size:size)
                } else {
                    result = try accent(node,intent:decoration,body:children[0],style:style,size:size)
                }
                break
            }
            var box = children[0]; box.atomClass = common ? node.atomClassOverride ?? .ordinary : .ordinary
            if common, node.operatorIntent != nil { box.atomClass = .operator }
            if everyday { box.fragments = nil; box.isExplicitGlue = false; box.isClasslessMiddle = false }
            if everyday, node.operatorIntent?.definition?.kind == .operatorNameBody {
                box.anchor = nil; box.operatorItalicCorrection = 0
            }
            result = box
        case .row:
            if let enclosure = node.presentationIntent?.enclosure {
                guard children.count == 1, case .row(let ids) = node.kind, ids.count == 1 else { throw ContractError.invalid("Invalid enclosure body") }
                let body = children[0]
                let xHeight: Double
                if enclosure == .sout || enclosure == .phase {
                    guard let units = metrics.data.typographicXHeight(), units.value > 0 else {
                        throw Unsupported(message:"Enclosure requires an authenticated font x-height",spans:node.origin.spans)
                    }
                    xHeight = try metrics.data.points(units, at: size).value
                } else { xHeight = 0.431 * size.value }
                if enclosure == .angl {
                    let rule = try metrics.data.points(metrics.data.length(.fractionRuleThickness), at: size).value
                    let geometry = try EnclosureGeometry.angl(width: body.width, height: max(0, body.top), depth: max(0, -body.bottom), em: size.value, rule: rule)
                    let elements = geometry.marks.reduce(0) { $0 + $1.vertices.count + 1 }
                    guard elements <= remainingRules else { throw ContractError.limitExceeded("Actuarial angle path budget") }
                    remainingRules -= elements; try charge(elements)
                    var box = OpenTypeBox(); box.width = geometry.width
                    try append(body, to: &box, x: geometry.offset)
                    for mark in geometry.marks {
                        box.addPolygon(.init(vertices:try EnclosureGeometry.points(mark),x:0,y:0,node:node.id))
                        box.ink = box.ink.map { $0.union(mark.ink) } ?? mark.ink
                    }
                    box.logicalTop = geometry.top; box.logicalBottom = geometry.bottom
                    box.atomClass = .ordinary; box.fragments = nil; result = box; break
                }
                if enclosure == .phase {
                    let phase = try EnclosureGeometry.phase(width: body.width, height: max(0, body.top), depth: max(0, -body.bottom),
                        em: size.value, nominal: request.nominalSize.value,
                        xHeight: xHeight * request.nominalSize.value / size.value)
                    let elements = phase.mark.vertices.count + 1
                    guard elements <= remainingRules else { throw ContractError.limitExceeded("Phase path element budget") }
                    remainingRules -= elements; try charge(elements)
                    var box = OpenTypeBox(); box.width = body.width + phase.offset
                    try append(body, to: &box, x: phase.offset)
                    box.addPolygon(.init(vertices:try EnclosureGeometry.points(phase.mark),x:0,y:0,node:node.id))
                    box.ink = box.ink.map { $0.union(phase.mark.ink) } ?? phase.mark.ink
                    box.logicalTop = max(body.top, phase.mark.ink.maxY); box.logicalBottom = min(body.bottom, phase.mark.ink.minY)
                    box.atomClass = .ordinary; box.fragments = nil; result = box; break
                }
                let marks = try EnclosureGeometry.marks(enclosure, width: body.width, height: max(0, body.top), depth: max(0, -body.bottom),
                    em: size.value, xHeight: xHeight, character: EnclosureGeometry.isCharacter(ids[0], nodes: nodes))
                let elements = marks.reduce(0) { $0 + $1.vertices.count + 1 }
                guard elements <= remainingRules else { throw ContractError.limitExceeded("Enclosure path element budget") }
                remainingRules -= elements; try charge(elements)
                var box = OpenTypeBox(); box.width = body.width
                try append(body, to: &box)
                for mark in marks {
                    box.addPolygon(.init(vertices:try EnclosureGeometry.points(mark),x:0,y:0,node:node.id))
                    box.ink = box.ink.map { $0.union(mark.ink) } ?? mark.ink
                }
                box.logicalTop = try EnclosureGeometry.logicalHeight(enclosure, bodyHeight: max(0, body.top), xHeight: xHeight, nominal: request.nominalSize.value, rule: 0.04)
                box.logicalBottom = body.bottom
                box.atomClass = .ordinary; box.fragments = nil; result = box
            } else if let presentation = node.presentationIntent, presentation.isBox {
                guard children.count == 1 else { throw ContractError.invalid("Invalid color-box body") }
                let body = children[0], em = size.value, pad = 0.3 * em
                let border = presentation.usesForegroundBorder || presentation.borderColor != nil ? 0.04 * em : 0
                let vertical = pad + border, width = body.width + 2 * pad
                let bottom = body.bottom - vertical, height = body.top - body.bottom + 2 * vertical
                guard width > 0, height > 0 else { throw ContractError.invalid("Invalid color-box geometry") }
                var box = OpenTypeBox(); box.width = width; box.logicalTop = body.top + vertical; box.logicalBottom = bottom
                if !presentation.usesForegroundBorder {
                    box.addPaintedRect(.init(x: 0, y: bottom, width: width, height: height, node: node.id, color: presentation.color))
                    if presentation.color.alpha > 0 { box.ink = Ink(minX: 0, minY: bottom, maxX: width, maxY: bottom + height) }
                }
                if presentation.usesForegroundBorder {
                    box.addRule(.init(x: 0, y: bottom, width: width, height: border, node: node.id))
                    box.addRule(.init(x: 0, y: bottom + height - border, width: width, height: border, node: node.id))
                    box.addRule(.init(x: 0, y: bottom + border, width: border, height: height - 2 * border, node: node.id))
                    box.addRule(.init(x: width - border, y: bottom + border, width: border, height: height - 2 * border, node: node.id))
                    box.ink = Ink(minX: 0, minY: bottom, maxX: width, maxY: bottom + height)
                } else if let stroke = presentation.borderColor, border > 0 {
                    box.addPaintedRect(.init(x: 0, y: bottom, width: width, height: border, node: node.id, color: stroke))
                    box.addPaintedRect(.init(x: 0, y: bottom + height - border, width: width, height: border, node: node.id, color: stroke))
                    box.addPaintedRect(.init(x: 0, y: bottom + border, width: border, height: height - 2 * border, node: node.id, color: stroke))
                    box.addPaintedRect(.init(x: width - border, y: bottom + border, width: border, height: height - 2 * border, node: node.id, color: stroke))
                    if stroke.alpha > 0 { box.ink = Ink(minX: 0, minY: bottom, maxX: width, maxY: bottom + height) }
                }
                try append(body, to: &box, x: pad)
                box.atomClass = .ordinary; box.fragments = nil; result = box
            } else if let arrow = node.stretchArrowIntent {
                result = try labelledArrow(node, arrow: arrow, upper: children[0],
                                           lower: arrow.hasLower ? children[1] : nil, size: size)
            } else if let fence = node.fenceIntent {
                result = try buildFence(node,fence:fence,body:children[0],style:style,size:size)
            } else {
                var box = try row(children,style:style,size:size)
                if let accent = node.textIntent?.groupedAccent {
                    let command = accent.command
                    guard let run = mixedRuns[node.id], let xHeight = run.accentXHeight,
                          xHeight.isFinite, xHeight > 0 else { throw ContractError.invalid("Missing authenticated grouped accent") }
                    let scale = size.value / request.nominalSize.value
                    guard scale.isFinite, scale > 0 else { throw ContractError.limitExceeded("Unrepresentable grouped accent scale") }
                    var mark = OpenTypeBox(); mark.width = run.advance * scale
                    for g in run.glyphs {
                        guard let owner = g.nodes.first, !g.spans.isEmpty else { throw ContractError.invalid("Unbound grouped accent glyph") }
                        try charge(1)
                        mark.addGlyph(.init(glyph: g.glyph, size: size.value, x: g.x * scale, y: g.y * scale,
                            node: owner, font: g.font ?? run.face, clusterNodes: captureClusters ? g.nodes : [],
                            clusterSpans: captureClusters ? g.spans : []))
                        if g.inkWidth > 0 && g.inkHeight > 0 {
                            let ink = Ink(minX: (g.x + g.inkX) * scale, minY: (g.y + g.inkY) * scale,
                                maxX: (g.x + g.inkX + g.inkWidth) * scale, maxY: (g.y + g.inkY + g.inkHeight) * scale)
                            mark.ink = mark.ink.map { $0.union(ink) } ?? ink
                        }
                    }
                    let body = box
                    var result = OpenTypeBox(); result.atomClass = .ordinary
                    if command == .circled {
                        result.width = max(body.width, mark.width)
                        let y = (body.top + body.bottom - mark.top - mark.bottom) / 2
                        try append(body, to: &result, x: (result.width - body.width) / 2)
                        try append(mark, to: &result, x: (result.width - mark.width) / 2, y: y)
                    } else {
                        result.width = body.width
                        let y = command == .cedilla ? body.bottom : body.top - min(max(0, body.top), xHeight * scale) + max(0, -mark.bottom)
                        try append(body, to: &result)
                        try append(mark, to: &result, x: (body.width - mark.width) / 2, y: y)
                    }
                    box = result
                }
                if common, let override = node.atomClassOverride { box.atomClass = override }
                if common, node.operatorIntent != nil { box.atomClass = .operator }
                if everyday, node.atomClassOverride != nil || node.operatorIntent != nil {
                    box.fragments = nil; box.isExplicitGlue = false
                }
                if (textResources != nil || hasMixed), node.textIntent?.scopeContent != nil {
                    box.fragments = nil; box.isExplicitGlue = false; box.atomClass = .ordinary
                }
                if everyday, node.operatorIntent?.definition?.kind == .operatorNameBody {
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
        case .radical(_, let index) where common:
            result = try radical(node,body:children[0],degree:index == nil ? nil:children[1],style:style,size:size)
        case .table(let rows, let intent) where structural:
            result = try table(node,rows:rows,intent:intent,children:children,ownerSize:size)
        case .scripts(let base, let lower, let upper, let placement) where placement == .side || common:
            let above = upper == nil ? nil:children[1]
            let below = lower == nil ? nil:children[upper == nil ? 1:2]
            if (request.profile == .openTypeRC1BraceLabelsV1 || (request.profile == .openTypeMacroSharedV1 || request.profile == .openTypeMacroSharedV2 || (request.profile == .openTypeMacroSharedV3 || (request.profile == .openTypeMacroSharedV4 || (request.profile == .openTypeMacroSharedV5 || (request.profile == .openTypeMacroSharedV6 || (request.profile == .openTypeMacroSharedV7 || (request.profile == .openTypeMacroSharedV8 || (request.profile == .openTypeMacroSharedV9 || (request.profile == .openTypeMacroSharedV10 || (request.profile == .openTypeMacroSharedV11 || (request.profile == .openTypeMacroSharedV12 || (request.profile == .openTypeMacroSharedV13 || (request.profile == .openTypeMacroSharedV14 || request.profile == .openTypeMacroSharedV15)))))))))))))), placement == .limits,
               let side = try braceBasePlacement(base), let label = side == .above ? above : below {
                result = try braceLabel(base:children[0],label:label,placement:side,size:size)
            } else if common, try usesLimits(base:base,placement:placement,style:style.math) {
                var limitBase = children[0]
                if node.stackedAttachmentIntent?.command == .stackrel,
                   FeatureContract.nucleus(of: base, nodes: nodes) == .character {
                    let axis = try metrics.data.points(metrics.data.length(.axisHeight),at:size).value
                    let shift = axis - (limitBase.top + limitBase.bottom) / 2
                    var shifted = OpenTypeBox(); shifted.width = limitBase.width; shifted.atomClass = limitBase.atomClass
                    try append(limitBase,to:&shifted,y:shift)
                    if let anchor = limitBase.anchor {
                        shifted.anchor = .init(glyph:anchor.glyph,size:anchor.size,baseline:anchor.baseline + shift)
                    }
                    shifted.operatorItalicCorrection = limitBase.operatorItalicCorrection
                    limitBase = shifted
                }
                result = try limits(base:limitBase,upper:above,lower:below,size:size,
                    suppressItalic: node.stackedAttachmentIntent.map { $0.command != .stackrel } ?? false)
            } else { result = try scripts(base:children[0],upper:above,lower:below,style:style,size:size,sourceBase:base) }
        default:
            throw ContractError.invalid("O1 traversal reduction kind")
        }
        if common { result.spacingStyle = style.math }
        if everyday { result.spacingSize = size }
        values.append(result)
    }

    private mutating func atom(_ id: NodeID, style: OpenTypeStyle, size: DrawingPoints, dotlessOwner: NodeID?) throws -> OpenTypeBox {
        guard let atom = atoms[id] else { throw ContractError.invalid("Missing validated O1 semantic atom") }
        var box = OpenTypeBox(); box.atomClass = atom.atomClass
        for scalar in atom.scalars {
            try charge(1)
            let textLeaf = nodes[id]?.textIntent != nil && textResources != nil
            let original = try textLeaf ? textResources!.glyph(for: scalar) : metrics.glyph(for: scalar)
            let glyph: OpenTypeGlyphMeasurement
            if physicalAccents, atom.scalars.count == 1, let owner = dotlessOwner,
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
            } else { glyph = original }
            func p(_ v: FontDesignUnits) throws -> Double { try metrics.data.points(v,at:size).value }
            let x = try p(glyph.inkX), y = try p(glyph.inkY), w = try p(glyph.inkWidth), h = try p(glyph.inkHeight)
            if w > 0 && h > 0 {
                let ink = Ink(minX:box.width+x,minY:y,maxX:box.width+x+w,maxY:y+h)
                box.ink = box.ink.map { $0.union(ink) } ?? ink
            }
            if !(textLeaf && scalar == 0xa0 && glyph.inkWidth.value == 0 && glyph.inkHeight.value == 0) {
                box.addGlyph(.init(glyph:glyph.glyph,size:size.value,x:box.width,y:0,node:id))
            }
            box.width += try p(glyph.advance)
            if atom.scalars.count == 1 { box.anchor = .init(glyph:glyph.glyph,size:size.value) }
        }
        let hasStyledDigitFonts: Bool
        switch request.resources.resolution {
        case .openTypeSharedMathTextStyledDigits, .openTypeSharedTextFamilies(_, styledDigits: true): hasStyledDigitFonts = true
        default: hasStyledDigitFonts = false
        }
        if hasStyledDigitFonts, let recipe = nodes[id]?.fontRecipe, recipe.physicalFace == .mainItalic,
           recipe.correction == .textFamilyAdjacency, atom.atomClass == .ordinary {
            box.digitFollowingFamily = recipe.physicalFace
        }
        return box
    }

    private mutating func row(_ boxes: [OpenTypeBox], style: OpenTypeStyle, size: DrawingPoints) throws -> OpenTypeBox {
        if everyday {
            var fragments: [OpenTypeBox] = []
            try charge(boxes.count)
            for box in boxes {
                let count = box.fragments?.count ?? 1
                guard count <= 16_384-fragments.count else {
                    throw ContractError.limitExceeded("W24 row fragment node budget")
                }
                try charge(count)
                if let children = box.fragments { fragments.append(contentsOf:children) }
                else { fragments.append(box) }
            }
            guard fragments.allSatisfy({ $0.fragments == nil }) else {
                throw ContractError.invalid("W24 row requires flat atomic fragments")
            }
            if fragments.count > 1 {
                for i in 0..<(fragments.count - 1) {
                    if let family = fragments[i].digitCorrectionFamily, family == fragments[i + 1].digitFollowingFamily {
                        fragments[i].width -= fragments[i].digitItalicCorrection
                        fragments[i].digitItalicCorrection = 0
                    }
                }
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
                guard result.width.isFinite else { throw ContractError.limitExceeded("W24 nonfinite signed row advance") }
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
        if common {
            let classes = OpenTypeCommonSpacing.cancelled(boxes.map(\.atomClass))
            var result = OpenTypeBox()
            for i in boxes.indices {
                if i > 0 {
                    let rightStyle = boxes[i].spacingStyle ?? style.math
                    let tight = rightStyle == .script || rightStyle == .scriptScript
                    result.width += size.value * Double(OpenTypeCommonSpacing.mu(classes[i-1],classes[i],tight:tight))/18
                }
                let x = result.width
                try append(boxes[i],to:&result,x:x); result.width += boxes[i].width
            }
            if boxes.count == 1 {
                result.anchor = boxes[0].anchor; result.atomClass = classes[0]
                result.operatorItalicCorrection = boxes[0].operatorItalicCorrection
            }
            return result
        }
        var classes = boxes.map(\.atomClass)
        for i in classes.indices where classes[i] == .binary {
            if i == 0 || [.binary,.relation].contains(classes[i-1]) { classes[i] = .ordinary }
        }
        for i in classes.indices where classes[i] == .binary {
            if i == classes.count-1 || classes[i+1] == .relation { classes[i] = .ordinary }
        }
        var result = OpenTypeBox()
        for i in boxes.indices {
            if i > 0 && !style.small {
                let a = classes[i-1], b = classes[i]
                if (a == .ordinary && b == .binary) || (a == .binary && b == .ordinary) { result.width += size.value * 4 / 18 }
                else if (a == .ordinary && b == .relation) || (a == .relation && b == .ordinary) { result.width += size.value * 5 / 18 }
            }
            let x = result.width
            try append(boxes[i],to:&result,x:x); result.width += boxes[i].width
        }
        if boxes.count == 1 { result.anchor = boxes[0].anchor; result.atomClass = classes[0] }
        return result
    }

    private mutating func table(_ node: NotationNode, rows: [[NodeID]], intent: TableIntent,
                               children: [OpenTypeBox], ownerSize: DrawingPoints) throws -> OpenTypeBox {
        let cellSize = try metrics.size(for:intent.cellStyle,nominal:request.nominalSize)
        let nominal = request.nominalSize
        // Implicit array metrics are em constants in the enclosing options,
        // unlike authored absolute lengths, which explicitly unscale that frame.
        // Cell style resets affect actual cell metrics, not the table's frame.
        // The selected default has ten TeX points per em; smallmatrix's column
        // separation alone uses its reset script size (array.ts:312-333).
        let implicitPoint = ownerSize.value/10
        let stretch = intent.environment.isSmall ? 0.5 : intent.isCases ? 1.2 : intent.stretch?.value ?? 1
        let baselineSkip = 12*implicitPoint*stretch
        let strutTop = 0.7*baselineSkip, strutDepth = 0.3*baselineSkip
        let halfColumn = intent.environment.isSmall ? 0.2778*cellSize.value : 5*implicitPoint
        var gaps = Array(repeating:2*halfColumn,count:max(0,intent.columnAlignments.count-1))
        if intent.environment.isAlignment {
            let noPairSpace = intent.environment == .alignedat || intent.environment == .alignatStar
            for i in gaps.indices { gaps[i] = i.isMultiple(of:2) || noPairSpace ? 0 : ownerSize.value }
        }
        var rowGaps = Array(repeating:0.0,count:max(0,rows.count-1))
        if intent.environment.isAlignment || [.gathered,.gatherStar].contains(intent.environment) {
            let jot = 3*implicitPoint
            rowGaps = Array(repeating:jot,count:rowGaps.count)
        }
        var depthMinima = Array(repeating:strutDepth,count:rows.count)
        var trailingRowGap = 0.0
        for distance in intent.authoring?.rowDistances ?? [] {
            let value = try OpenTypeSourceLength.points(distance.length,nominal:nominal,local:cellSize,data:metrics.data)
            guard rows.indices.contains(distance.row) else { throw ContractError.invalid("Lost original authored row distance") }
            if value > 0 {
                // Positive arraycr is a depth minimum, not unconditional added
                // spacing when an actual deep cell already exceeds that strut.
                depthMinima[distance.row] = max(depthMinima[distance.row],strutDepth+value)
            } else if distance.row < rowGaps.count { rowGaps[distance.row] += value }
            else if value < 0 {
                if structuralV2 { trailingRowGap += value }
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
        guard next + intent.rowTags.count == children.count else { throw ContractError.invalid("Extra table geometry outside original children") }
        let axis = try metrics.data.points(metrics.data.length(.axisHeight),at:ownerSize).value
        let plan: OpenTypeTableGeometry.Plan
        if structuralV2 {
            let hcounts = try OpenTypeTableRuleGeometry.counts(intent.authoring?.horizontalRules ?? [],boundaries:rows.count+1)
            let vcounts = try OpenTypeTableRuleGeometry.counts(intent.authoring?.verticalRules ?? [],boundaries:intent.columnAlignments.count+1)
            let separatorGaps = vcounts.map { Double(max(0,$0-1))*OpenTypeTableRuleGeometry.verticalRepeatGapEm*ownerSize.value }
            plan = try OpenTypeTableGeometry.planSourceFrame(rows:cells,alignments:intent.columnAlignments,columnGaps:gaps,
                rowGaps:rowGaps,strutTop:strutTop,strutDepth:strutDepth,axis:axis,rowDepthMinimums:depthMinima,trailingRowGap:trailingRowGap,
                horizontalRuleCounts:hcounts,ruleGap:OpenTypeTableRuleGeometry.horizontalRepeatGapEm*ownerSize.value,
                columnBoundaryGaps:separatorGaps)
        } else {
            plan = try OpenTypeTableGeometry.plan(rows:cells,alignments:intent.columnAlignments,columnGaps:gaps,
                rowGaps:rowGaps,strutTop:strutTop,strutDepth:strutDepth,axis:axis,rowDepthMinimums:depthMinima)
        }
        try charge(plan.cells.count+rows.count+gaps.count)
        let padding = intent.isArray && !rows.isEmpty ? halfColumn:0
        let tagWidth = children.dropFirst(next).map(\.width).max() ?? 0
        let bodyWidth = plan.advance + 2*padding
        var placementStrokes: [OpenTypeTableRuleGeometry.Stroke]?
        if request.equationWidth != nil, structuralV2, let authoring = intent.authoring,
           !authoring.horizontalRules.isEmpty || !authoring.verticalRules.isEmpty {
            placementStrokes = try OpenTypeTableRuleGeometry.plan(table:plan, horizontal:authoring.horizontalRules, vertical:authoring.verticalRules,
                padding:padding, halfColumn:halfColumn, thickness:OpenTypeTableRuleGeometry.thicknessEm*ownerSize.value,
                repeatGap:OpenTypeTableRuleGeometry.verticalRepeatGapEm*ownerSize.value,
                operationLimit:min(AuthoringContract.maximumTableDecorationOperations,min(remainingRules,remainingTableDecorations)))
        }
        var widthPlacement: EquationWidthPlacement?
        if let width = request.equationWidth, !intent.rowTags.isEmpty,
           EquationWidthPlacement.isRoot(node.id, root:request.notation.draft.root, nodes:nodes) {
            var minX = 0.0, maxX = bodyWidth
            for (index, cell) in plan.cells.enumerated() {
                if let ink = children[index].ink {
                    minX = min(minX, cell.x + padding + ink.minX)
                    maxX = max(maxX, cell.x + padding + ink.maxX)
                }
            }
            for stroke in placementStrokes ?? [] { minX = min(minX, stroke.x); maxX = max(maxX, stroke.x + stroke.width) }
            let extents = children.dropFirst(next).map { EquationWidthPlacement.Extent(width:$0.width, minX:$0.ink?.minX ?? 0, maxX:$0.ink?.maxX ?? $0.width) }
            widthPlacement = try EquationWidthPlacement.plan(width:width.value,
                body:.init(width:bodyWidth, minX:minX, maxX:maxX), labels:extents,
                left:intent.tagsOnLeft == true, gap:ownerSize.value)
        }
        let bodyOffset = widthPlacement?.bodyX ?? (intent.tagsOnLeft == true ? tagWidth + ownerSize.value : 0)
        var result = OpenTypeBox(); result.width = bodyOffset + bodyWidth
        for (index,placement) in plan.cells.enumerated() {
            try append(children[index],to:&result,x:placement.x+padding+bodyOffset,y:placement.baseline)
        }
        result.logicalBottom = plan.logicalBottom; result.logicalTop = plan.logicalTop
        if !intent.rowTags.isEmpty {
            let start = intent.tagsOnLeft == true ? 0 : result.width + ownerSize.value
            for (index, tag) in intent.rowTags.enumerated() {
                let label = children[next + index]
                try append(label, to: &result, x: widthPlacement?.labelsX[index] ?? (start + tagWidth - label.width), y: plan.rowBaselines[tag.row])
            }
            if let width = request.equationWidth, widthPlacement != nil { result.width = width.value }
            else if intent.tagsOnLeft != true { result.width = start + tagWidth }
        }
        if structuralV2, let authoring = intent.authoring,
           !authoring.horizontalRules.isEmpty || !authoring.verticalRules.isEmpty {
            let strokes: [OpenTypeTableRuleGeometry.Stroke]
            if let placementStrokes { strokes = placementStrokes }
            else {
                strokes = try OpenTypeTableRuleGeometry.plan(table:plan,horizontal:authoring.horizontalRules,vertical:authoring.verticalRules,
                    padding:padding,halfColumn:halfColumn,thickness:OpenTypeTableRuleGeometry.thicknessEm*ownerSize.value,
                    repeatGap:OpenTypeTableRuleGeometry.verticalRepeatGapEm*ownerSize.value,
                    operationLimit:min(AuthoringContract.maximumTableDecorationOperations,min(remainingRules,remainingTableDecorations)))
            }
            try charge(strokes.count+authoring.horizontalRules.count+authoring.verticalRules.count)
            remainingRules -= strokes.count; remainingTableDecorations -= strokes.count
            for stroke in strokes {
                result.addRule(.init(x:stroke.x+bodyOffset,y:stroke.y,width:stroke.width,height:stroke.height,node:node.id))
                let ink = Ink(minX:stroke.x+bodyOffset,minY:stroke.y,maxX:stroke.x+bodyOffset+stroke.width,maxY:stroke.y+stroke.height)
                result.ink = result.ink.map { $0.union(ink) } ?? ink
            }
        }
        return result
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
        if physicalAccents, intent.kind.placement == .above {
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
                throw ContractError.limitExceeded("W25 aggregate accent construction budget")
            }
            let c = try metrics.horizontalConstruction(for:scalar)
            let target = try OpenTypeConstructionScale.targetAtLeast(body.width,size:size,unitsPerEm:metrics.identity.font.unitsPerEm)
            let plan: OpenTypeStretchPlan
            do {
                plan = try OpenTypeStretchPlanner.planHorizontal(construction:c,target:target,
                    limits:.init(parts:min(remainingStretchParts,remainingRules),work:min(remainingStretchWork,work)))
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
            guard remainingRules > 0 else { throw ContractError.limitExceeded("W25 aggregate accent output budget") }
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
                guard result.physicalSelections.count < 16_384 else { throw ContractError.limitExceeded("W26 physical accent inspection records") }
                result.physicalSelections.append(try .init(role:.flattenedAboveAccentChosenMark,nodeID:node.id,accentOwner:node.id,
                    sourceOrigin:node.origin,logicalScalar:scalar,style:style.math,cramped:style.cramped,original:original,substitute:g,
                    originalConstruction:originalPlan,pointSize:size,nucleusPointSize:nucleusSize,baseInkTop:height?.inkTop,
                    resource:metrics.identity,origin:.init(x:DrawingPoints(x),y:DrawingPoints(baseline))))
            }
            func p(_ value: FontDesignUnits) throws -> Double { try metrics.data.points(value,at:size).value }
            result.addGlyph(.init(glyph:g.glyph,size:size.value,x:x,y:baseline,node:node.id))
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
        guard let scalar = OpenTypeW26DecorationContract.decorationScalars[intent.kind] else {
            throw Unsupported(message:"Decoration lacks its exact v4 physical role",spans:node.origin.spans)
        }
        guard remainingRules > 0, remainingStretchParts > 0, remainingStretchWork > 0, work > 0 else {
            throw ContractError.limitExceeded("W26 aggregate horizontal decoration budget")
        }
        let construction = try metrics.decorationConstruction(for:intent.kind)
        let target = try OpenTypeConstructionScale.targetAtLeast(body.width,size:size,unitsPerEm:metrics.identity.font.unitsPerEm)
        let plan: OpenTypeStretchPlan
        do {
            plan = try OpenTypeStretchPlanner.planHorizontal(construction:construction,target:target,
                limits:.init(parts:min(remainingStretchParts,remainingRules),work:min(remainingStretchWork,work)))
        } catch OpenTypeStretchFailure.insufficientConstruction {
            throw Unsupported(message:"W26 "+intent.kind.rawValue+" exceeds its finite original horizontal construction",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.extenderless {
            throw Unsupported(message:"W26 decoration has no extender growth",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.nonGrowing {
            throw Unsupported(message:"W26 decoration assembly is non-growing",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.invalidConstruction(let reason) {
            // Preserve the historical W26 refusal. The current source profile
            // explicitly admits the same pinned vector path used by labelled
            // arrows when this one STIX assembly cannot meet its overlap rule.
            if request.profile == .openTypeMacroSharedV15, !metrics.identity.isCustom,
               [.overrightarrow, .underrightarrow, .overleftrightarrow, .underleftrightarrow].contains(intent.kind),
               reason == "active joint below minimum overlap" {
                return try compatibilityVectorDecoration(node, intent:intent, body:body, size:size)
            }
            throw Unsupported(message:"W26 original horizontal construction: "+reason,spans:node.origin.spans)
        }
        try charge(plan.workEntries)
        remainingStretchWork -= plan.workEntries; remainingStretchParts -= plan.glyphs.count; remainingRules -= plan.glyphs.count
        let physical = try plan.glyphs.map { try metrics.glyph($0.glyph,in:plan.constructionKey) }
        guard !physical.isEmpty, physical.allSatisfy({ $0.inkWidth.value > 0 && $0.inkHeight.value > 0 }) else {
            throw Unsupported(message:"Native decoration has no actual prepared outline",spans:node.origin.spans)
        }
        let bottom = try physical.map { try metrics.data.points($0.inkY,at:size).value }.min()!
        let top = try physical.map { try metrics.data.points(FontDesignUnits($0.inkY.value+$0.inkHeight.value),at:size).value }.max()!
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
            result.addGlyph(.init(glyph:glyph.glyph,size:size.value,x:x,y:y,node:node.id))
            let ink = try Ink(minX:x+metrics.data.points(glyph.inkX,at:size).value,
                minY:y+metrics.data.points(glyph.inkY,at:size).value,
                maxX:x+metrics.data.points(FontDesignUnits(glyph.inkX.value+glyph.inkWidth.value),at:size).value,
                maxY:y+metrics.data.points(FontDesignUnits(glyph.inkY.value+glyph.inkHeight.value),at:size).value)
            result.ink = result.ink.map { $0.union(ink) } ?? ink
            placements.append(try .init(measurement:glyph,x:FontDesignUnits(x/scale),baseline:FontDesignUnits(y/scale)))
        }
        result.logicalBottom = geometry.logicalBottom; result.logicalTop = geometry.logicalTop
        result.constructionSelections.append(try .init(kind:.horizontalDecoration,nodeID:node.id,sourceOrigin:node.origin,
            logicalScalar:scalar,style:style.math,cramped:style.cramped,pointSize:size,plan:plan,displayOperator:nil,
            placements:placements,origin:.init(x:.zero,y:.zero)))
        return result
    }

    private mutating func compatibilityVectorDecoration(_ node: NotationNode, intent: DecorationIntent,
                                                       body: OpenTypeBox, size: DrawingPoints) throws -> OpenTypeBox {
        let plan = try CompatibilityStretchGeometry.plan(intent, width:body.width,
            height:max(0, body.top), depth:max(0, -body.bottom), em:size.value)
        try featurePathBudget.charge(plan.paths, limit:request.notation.budgets.drawOperations, enforcePartLimit:true)
        let elements = plan.paths.reduce(0) { $0 + $1.elementCount }
        guard plan.paths.count <= remainingStretchParts, plan.paths.count <= remainingRules,
              elements <= remainingStretchWork else { throw ContractError.limitExceeded("Aggregate vector decoration budget") }
        remainingStretchParts -= plan.paths.count; remainingRules -= plan.paths.count; remainingStretchWork -= elements
        try charge(elements)
        var result = OpenTypeBox(); result.width = plan.width
        try append(body, to:&result, x:(plan.width - body.width) / 2)
        result.logicalTop = plan.height; result.logicalBottom = -plan.depth
        for path in plan.paths {
            result.addFeaturePath((path,node.id))
            if let ink = try path.conservativeInk() { result.ink = result.ink.map { $0.union(ink) } ?? ink }
        }
        if intent.kind.placement == .above, intent.nucleus == .character {
            result.accentScriptBase = try .init(owner:node.id,advance:body.width,originX:(plan.width-body.width)/2,
                extent:body.extent(),anchor:body.anchor,operatorItalicCorrection:body.operatorItalicCorrection)
        }
        return result
    }

    private mutating func ruleDecoration(_ node: NotationNode, kind: DecorationKind,
                                        body: OpenTypeBox, size: DrawingPoints) throws -> OpenTypeBox {
        guard body.width >= 0 else { throw Unsupported(message:"Negative intrinsic rule base advance is outside native metrics",spans:node.origin.spans) }
        let p = try OpenTypeLineParameters(data:metrics.data,size:size,placement:kind.placement)
        let g = try OpenTypeLineDecorationGeometry.plan(kind:kind,body:structural(body),parameters:p)
        var result = OpenTypeBox(); result.width = body.width
        try append(body,to:&result)
        result.logicalBottom = g.logicalBottom; result.logicalTop = g.logicalTop
        if g.paintsRule {
            guard remainingRules > 0 else { throw ContractError.limitExceeded("W25 aggregate rule budget") }
            remainingRules -= 1
            result.addRule(.init(x:0,y:g.ruleBottom,width:g.ruleWidth,height:g.ruleThickness,node:node.id))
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
        guard elements <= remainingRules else { throw ContractError.limitExceeded("W25 aggregate polygon element budget") }
        remainingRules -= elements
        var result = OpenTypeBox(); result.width = plan.advance
        try append(body,to:&result,x:plan.bodyX)
        if intent.nucleus == .character, kind.placement == .above {
            // Source character-accent script delegation uses the inner body's
            // advance/anchor, independently of the segment's minimum span.
            result.accentScriptBase = try .init(owner:node.id,advance:body.width,originX:plan.bodyX,extent:body.extent(),anchor:body.anchor,
                operatorItalicCorrection:body.operatorItalicCorrection)
        }
        result.addPolygon(.init(vertices:plan.vertices,x:0,y:0,node:node.id))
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
        let size = try metrics.size(for:style.math,nominal:request.nominalSize)
        let intent = node.generalizedFractionIntent
        var numerator = numerator
        if intent?.isContinued == true {
            let height = try OpenTypeSourceLength.points(FeatureLength(value:8.5,unit:.pt),nominal:request.nominalSize,local:size,data:metrics.data)
            let depth = try OpenTypeSourceLength.points(FeatureLength(value:3.5,unit:.pt),nominal:request.nominalSize,local:size,data:metrics.data)
            numerator.logicalTop = max(numerator.top,height)
            numerator.logicalBottom = min(numerator.bottom,-depth)
        }
        var core: OpenTypeBox
        if bar {
            let override: Double?
            if let intent, case .explicit(let length) = intent.thickness {
                override = try OpenTypeSourceLength.points(length,nominal:request.nominalSize,local:size,data:metrics.data)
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
        guard OpenTypeW25Contract.delimiterIDs.contains(id),
              let definition = OperatorDelimiterContract.delimiterDefinition(id:id) else {
            throw Unsupported(message:"Fraction delimiter outside exact selected logical contract",spans:node.origin.spans)
        }
        if definition.logicalText.isEmpty {
            var null = OpenTypeBox(); null.width = 0.12*request.nominalSize.value
            return null
        }
        let scalars = definition.logicalText.unicodeScalars
        guard scalars.count == 1, let scalar = scalars.first?.value,
              OpenTypeW25Contract.logicalScalars.contains(scalar) else {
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
        let localSize = try metrics.size(for:style.math,nominal:request.nominalSize)
        let base = try OpenTypeFractionParameters(data:metrics.data,size:localSize,display:style.math == .display)
        let parameters: OpenTypeFractionParameters
        if let thicknessOverride {
            parameters = try .init(axis:base.axis,thickness:thicknessOverride,numeratorShift:base.numeratorShift,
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
            result.addRule(.init(x:0,y:plan.ruleBottom,width:plan.advance,height:plan.ruleThickness,node:id))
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
        if common, let anchor, try metrics.data.isExtendedShape(anchor.glyph) {
            baseExtent = try .init(bottom:extent.bottom,top:extent.top,scalar:false)
        } else { baseExtent = extent }
        let plan = try OpenTypeScriptGeometry.vertical(base:baseExtent,upper:upper?.extent(),lower:lower?.extent(),cramped:style.cramped,parameters:parameters)
        var result = OpenTypeBox(); result.width = base.width; result.atomClass = base.atomClass
        try append(base,to:&result)
        if let upper {
            let correction: Double
            if common, let value = operatorCorrection { correction = value }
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
                throw ContractError.limitExceeded("W26 actual brace label owner lookup")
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
                throw ContractError.limitExceeded("W23 operator attachment lookup")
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

    /// Labelled arrows use the reference's portable vector arrow path, not a
    /// font glyph. Labels and limit placement retain this profile's MATH metrics.
    private mutating func labelledArrow(_ node: NotationNode, arrow: StretchArrowIntent, upper: OpenTypeBox,
                                        lower: OpenTypeBox?, size: DrawingPoints) throws -> OpenTypeBox {
        let target = max(upper.width + 0.6 * size.value, (lower?.width ?? 0) + 0.6 * size.value)
        let axis = try metrics.data.points(metrics.data.length(.axisHeight),at:size).value
        let height = LabelledArrowGeometry.height(arrow.command, em:size.value)
        let plan = try LabelledArrowGeometry.plan(arrow.command,width:target,axis:axis,em:size.value)
        try featurePathBudget.charge(plan.paths,limit:request.notation.budgets.drawOperations,enforcePartLimit:true)
        var base = OpenTypeBox(); base.width = plan.width; base.atomClass = .relation
        base.logicalBottom = axis-height/2; base.logicalTop = axis+height/2
        for path in plan.paths {
            base.addFeaturePath((path,node.id))
            if let ink = try path.conservativeInk() { base.ink = base.ink.map { $0.union(ink) } ?? ink }
        }
        return try limits(base:base,upper:upper,lower:lower,size:size,suppressItalic:true)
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
                                 size: DrawingPoints, suppressItalic: Bool = false) throws -> OpenTypeBox {
        let correction: Double
        if suppressItalic { correction = 0 }
        else if let value = base.operatorItalicCorrection { correction = value }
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
        guard common, (0...1).contains(prepaid), remainingRules+prepaid > 0,
              remainingStretchParts > 0, remainingStretchWork > 0, work > 0 else {
            throw OpenTypeLayoutFailure(code:.resourceExhausted,message:"W23 aggregate construction budget",spans:node.origin.spans)
        }
        let construction = try metrics.verticalConstruction(for:scalar)
        let plan: OpenTypeStretchPlan
        do {
            plan = try OpenTypeStretchPlanner.plan(construction:construction,target:target,
                limits:.init(parts:min(remainingStretchParts,remainingRules+prepaid),work:min(remainingStretchWork,work)))
        } catch OpenTypeStretchFailure.insufficientConstruction {
            throw Unsupported(message:"W23 has no sufficient ready variant or assembly",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.extenderless {
            throw Unsupported(message:"W23 assembly has no extender growth",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.nonGrowing {
            throw Unsupported(message:"W23 assembly is non-growing",spans:node.origin.spans)
        } catch OpenTypeStretchFailure.invalidConstruction(let reason) {
            throw Unsupported(message:"W23 unusable construction: "+reason,spans:node.origin.spans)
        }
        try charge(plan.workEntries)
        remainingStretchWork -= plan.workEntries
        let extra = max(0,plan.glyphs.count-prepaid)
        guard extra <= remainingRules, plan.glyphs.count <= remainingStretchParts else {
            throw ContractError.limitExceeded("W23 aggregate physical output budget")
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
            box.addGlyph(.init(glyph:part.glyph,size:size.value,x:pointX,y:baseline,node:node.id))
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
        box.constructionSelections = [try .init(kind:kind,nodeID:node.id,sourceOrigin:node.origin,logicalScalar:scalar,
            style:style.math,cramped:style.cramped,pointSize:size,plan:plan,displayOperator:displayOperator,
            placements:placements,origin:.init(x:.zero,y:.zero))]
        return box
    }

    private mutating func radical(_ node: NotationNode, body: OpenTypeBox, degree: OpenTypeBox?,
                                  style: OpenTypeStyle, size: DrawingPoints) throws -> OpenTypeBox {
        let parameters = try OpenTypeRadicalParameters(data:metrics.data,size:size,display:style.math == .display)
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
            guard remainingRules > 0 else { throw ContractError.limitExceeded("W23 radical overbar output budget") }
            remainingRules -= 1
            result.addRule(.init(x:geometry.bodyX,y:geometry.ruleBottom,width:geometry.ruleWidth,height:geometry.ruleThickness,node:node.id))
            let ink = Ink(minX:geometry.bodyX,minY:geometry.ruleBottom,maxX:geometry.bodyX+geometry.ruleWidth,
                maxY:geometry.ruleBottom+geometry.ruleThickness)
            result.ink = result.ink.map { $0.union(ink) } ?? ink
        }
        result.logicalBottom = geometry.logicalBottom; result.logicalTop = geometry.logicalTop
        return result
    }

    private mutating func largeOperator(_ node: NotationNode, style: OpenTypeStyle, size: DrawingPoints) throws -> OpenTypeBox {
        if everyday, node.operatorIntent?.definition?.kind == .builtInName {
            guard let projected = atoms[node.id], !projected.scalars.isEmpty,
                  projected.atomClass == .operator, projected.variant == .normal else {
                throw ContractError.invalid("W24 named operator requires B's original upright logical projection")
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
            throw Unsupported(message:"W23 requires the original symbolic operator semantic record",spans:node.origin.spans)
        }
        let axis = try metrics.data.points(metrics.data.length(.axisHeight),at:size).value
        if style.math == .display, definition.growsInDisplay {
            let target = try metrics.data.scalarLength(.displayOperatorMinHeight)
            guard remainingStretchParts > 0, remainingStretchWork > 0, work > 0 else {
                throw OpenTypeLayoutFailure(code:.resourceExhausted,message:"W23 display operator planning budget",spans:node.origin.spans)
            }
            // This is a large operator, not a request to stretch a delimiter or
            // radical to a hard target. Preserve a finite ready-variant shortfall.
            let selection: OpenTypeDisplayOperatorPlan
            do {
                selection = try OpenTypeDisplayOperatorPlanner.plan(construction:metrics.verticalConstruction(for:scalar),minimum:target,
                    limits:.init(parts:1,work:min(remainingStretchWork,work)))
            } catch OpenTypeStretchFailure.insufficientConstruction {
                throw Unsupported(message:"W23 operator has no sufficient or non-base ready variant",spans:node.origin.spans)
            } catch OpenTypeStretchFailure.invalidConstruction(let reason) {
                throw Unsupported(message:"W23 unusable operator construction: "+reason,spans:node.origin.spans)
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
            throw ContractError.invalid("Missing authenticated W25 standalone delimiter")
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
        box.spacingSize = try metrics.size(for:style.math,nominal:request.nominalSize)
        box.isClasslessMiddle = hiddenMiddleOwner != nil
        let geometry: OpenTypeFixedDelimiterPlacement.Geometry
        let physical: OpenTypeStretchPlan?
        if let scalar = projected.logicalScalar {
            guard remainingRules > 0, remainingStretchParts > 0, remainingStretchWork > 0, work > 0 else {
                throw OpenTypeLayoutFailure(code:.resourceExhausted,message:"W25 aggregate fixed-delimiter budget",spans:node.origin.spans)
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
            box.addGlyph(try .init(glyph:g.glyph,size:size.value,x:p(item.x),y:p(item.baseline),node:node.id))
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
            box.fixedSelections = [try .init(nodeID:node.id,sourceOrigin:node.origin,logicalScalar:projected.logicalScalar,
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
                throw ContractError.limitExceeded("W25 middle requires bounded flat atomic fragments")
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
            guard replaced == body.unresolvedMiddles else { throw ContractError.invalid("Incomplete W25 middle replacement") }
            content = try row(fragments,style:style,size:size)
        }
        func local(_ id: NodeID) throws -> (OpenTypeStyle,DrawingPoints) {
            guard let endpoint = nodes[id] else { throw ContractError.invalid("Missing original fence endpoint") }
            let resolved = endpoint.mathStyle.map { OpenTypeStyle(math:$0,cramped:false) } ?? style
            return (resolved,try metrics.size(for:resolved.math,nominal:request.nominalSize))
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
        if common, style.math == .display {
            target = try FontDesignUnits(max(target.value,metrics.data.scalarLength(.delimitedSubFormulaMinHeight).value))
        }
        let left = try delimiter(fence.left, fenceID:node.id, target:target, axis:axis, style:style, size:size)
        let right = try delimiter(fence.right, fenceID:node.id, target:target, axis:axis, style:style, size:size)
        var result = OpenTypeBox()
        try append(left,to:&result)
        try append(body,to:&result,x:left.width)
        try append(right,to:&result,x:left.width+body.width)
        result.width = left.width + body.width + right.width
        if common { result.atomClass = .inner }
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
            box.addGlyph(.init(glyph:part.glyph,size:size.value,x:pointX,y:pointY,node:id))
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
            let relativeY = common ? y-anchor.baseline : y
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

/// Explicit plain-text route into the existing OpenType layout worker. It uses
/// the separately issued live projection and measured text glyphs, while the
/// old OpenTypeLayout initializer and request gate remain unchanged.
public struct TextOpenTypeLayout: TextOpenTypeLayingOut {
    public let metrics: PreparedOpenTypeMetrics
    public let textResources: PreparedOpenTypeText
    private let gate: OpenTypeRequestGate

    public init(metrics: PreparedOpenTypeMetrics, textResources: PreparedOpenTypeText,
                requestGate: OpenTypeRequestGate) throws {
        guard metrics.profile == .openTypeW24, requestGate.profile == .openTypeW24,
              metrics.identity == (try OpenTypeMathResourceIdentity.stixW24()),
              metrics.ownerIdentity == requestGate.ownerIdentity,
              textResources.ownerIdentity == metrics.ownerIdentity,
              metrics.closure == requestGate.closure, textResources.closure == metrics.closure else {
            throw ContractError.invalid("OpenType text owner, font or resource policy mismatch")
        }
        self.metrics = metrics; self.textResources = textResources; self.gate = requestGate
    }

    public func layoutTextOpenType(_ projection: TextOpenTypeProjection, request: LayoutRequest) throws -> NativeOutcome {
        try gate.validate(request)
        guard request.profile == .openTypeW24, request.resources == metrics.closure,
              request.notation == projection.compilation.notation,
              case .unbounded = request.overflow else {
            throw ContractError.invalid("OpenType text requires its exact live request and owner")
        }
        let expectedPolicy = projection.compilation.request.selection == .inlineTextV2
            ? TextOpenTypeUnicodeResourcePolicy.revision : TextOpenTypeResourcePolicy.revision
        guard textResources.revision == expectedPolicy else {
            throw ContractError.invalid("OpenType text source and resource selections differ")
        }
        let checked = try TextOpenTypeProjector().project(projection.compilation)
        guard checked.atoms == projection.atoms else { throw ContractError.invalid("OpenType text projection differs from authenticated source") }
        func diagnostic(_ code: Diagnostic.Code, _ message: String) -> Diagnostic {
            .init(code: code, severity: .error, backend: .layout,
                  sourceProfile: projection.compilation.request.compile.sources.primary.profile, message: message)
        }
        do {
            var worker = try OpenTypeWorker(request: request, metrics: metrics,
                                            textProjection: checked, textResources: textResources)
            return .laidOut(try worker.run())
        } catch let failure as Unsupported {
            return .unsupported([diagnostic(.unsupportedFeature, failure.message)])
        } catch OpenTypeDecodeFailure.missing(let message) {
            return .unsupported([diagnostic(.missingGlyph, message)])
        } catch OpenTypeDecodeFailure.unsupported(let message) {
            return .unsupported([diagnostic(.unsupportedFeature, message)])
        } catch ContractError.limitExceeded(let message) {
            return .failed([diagnostic(.resourceExhausted, message)])
        }
    }
}

/// Explicit mixed STIX selection; delegates math geometry to the same bounded
/// OpenType worker while consuming only live, owner-bound shaped text runs.
public struct OpenTypeMixedTextLayout {
    public let metrics: PreparedOpenTypeMetrics
    private let gate: OpenTypeRequestGate
    public init(metrics: PreparedOpenTypeMetrics, requestGate: OpenTypeRequestGate) throws {
        guard metrics.profile == .openTypeW24, requestGate.profile == .openTypeW24,
              metrics.ownerIdentity == requestGate.ownerIdentity, metrics.closure == requestGate.closure else {
            throw ContractError.invalid("Mixed STIX layout owner mismatch")
        }
        self.metrics = metrics; self.gate = requestGate
    }
    public func layout(_ prepared: PreparedOpenTypeMixedText, projection: TextOpenTypeStyledProjection) throws -> LayoutResult {
        try evaluate(prepared, projection: projection, captureClusters: false).layout
    }
    /// Creates an inspectable sidecar bound to this exact layout and source.
    public func layoutWithSourceClusters(_ prepared: PreparedOpenTypeMixedText, projection: TextOpenTypeStyledProjection) throws -> OpenTypeTextClusterArchive {
        let evaluated = try evaluate(prepared, projection: projection, captureClusters: true)
        return try OpenTypeTextClusterArchive(layout: evaluated.layout, clusters: evaluated.clusters)
    }
    /// Recompute under the live token; decoded sidecars are not authority.
    public func verifySourceClusters(_ archive: OpenTypeTextClusterArchive, prepared: PreparedOpenTypeMixedText,
                                     projection: TextOpenTypeStyledProjection) throws {
        let actual = try layoutWithSourceClusters(prepared, projection: projection)
        guard archive == actual else { throw ContractError.invalid("Cluster sidecar differs from live source and shaping") }
    }
    private func evaluate(_ prepared: PreparedOpenTypeMixedText, projection: TextOpenTypeStyledProjection,
                          captureClusters: Bool) throws -> (layout: LayoutResult, clusters: [OpenTypeTextClusterArchive.Cluster]) {
        try gate.validate(prepared.mathRequest, token: prepared.token)
        let request = prepared.request
        guard prepared.owner == metrics.ownerIdentity, prepared.mathRequest.resources == metrics.closure,
              prepared.mathRequest.notation == request.notation, prepared.compilation.notation == request.notation,
              projection.compilation.notation == request.notation, request.profile == .openTypeW24,
              request.nominalSize == prepared.mathRequest.nominalSize, request.resources.stage == .observed,
              case .openTypeMathText(let identity) = request.resources.resolution, identity == metrics.identity else {
            throw ContractError.invalid("Mixed STIX source, owner or resource mismatch")
        }
        let projector = TextOpenTypeStyledProjector()
        guard prepared.scope == projection.scope else { throw ContractError.invalid("Mixed projection scope differs from preparation") }
        let checked = try prepared.scope == .expandedRuledFractionsAndEmptyV1 ? projector.projectExpandedWithRuledFractions(prepared.compilation)
            : prepared.scope == .ruledFractionsAndEmptyV1 ? projector.projectAccentsWithRuledFractions(prepared.compilation)
            : prepared.expanded ? projector.projectExpanded(prepared.compilation)
            : prepared.compilation.request.selection == .inlineTextV3
                ? projector.projectAccents(prepared.compilation) : projector.project(prepared.compilation)
        guard checked.scope == projection.scope, checked.atoms == projection.atoms else { throw ContractError.invalid("Mixed projection differs from its source") }
        var worker = try OpenTypeWorker(request: request, metrics: metrics, projection: checked, mixed: prepared,
                                        captureClusters: captureClusters)
        let result = try worker.run()
        return (result, worker.outputClusters)
    }
}

/// Live shared-source mixed layout using the same bounded OpenType worker.
public struct OpenTypeSharedTextLayout {
    public let metrics: PreparedOpenTypeMetrics
    private let gate: OpenTypeRequestGate
    public init(metrics: PreparedOpenTypeMetrics, requestGate: OpenTypeRequestGate) throws {
        guard (metrics.profile == .openTypeMacroSharedV1 || (metrics.profile == .openTypeMacroSharedV3 || (metrics.profile == .openTypeMacroSharedV4 || (metrics.profile == .openTypeMacroSharedV5 || (metrics.profile == .openTypeMacroSharedV6 || (metrics.profile == .openTypeMacroSharedV7 || (metrics.profile == .openTypeMacroSharedV8 || (metrics.profile == .openTypeMacroSharedV9 || (metrics.profile == .openTypeMacroSharedV10 || (metrics.profile == .openTypeMacroSharedV11 || (metrics.profile == .openTypeMacroSharedV12 || (metrics.profile == .openTypeMacroSharedV13 || (metrics.profile == .openTypeMacroSharedV14 || metrics.profile == .openTypeMacroSharedV15))))))))))))), requestGate.profile == metrics.profile,
              metrics.ownerIdentity == requestGate.ownerIdentity, metrics.closure == requestGate.closure else {
            throw ContractError.invalid("Shared text layout owner mismatch")
        }
        self.metrics = metrics; self.gate = requestGate
    }
    public func layout(_ prepared: PreparedOpenTypeSharedText, projection: SharedOpenTypeTextProjection) throws -> LayoutResult {
        try gate.validate(prepared.mathRequest, token: prepared.token)
        let request = prepared.request
        guard prepared.owner == metrics.ownerIdentity, prepared.mathRequest.resources == metrics.closure,
              prepared.mathRequest.notation == request.notation, prepared.compilation.notation == request.notation,
              projection.compilation.notation == request.notation, request.profile == metrics.profile,
              request.nominalSize == prepared.mathRequest.nominalSize, request.equationWidth == prepared.mathRequest.equationWidth,
              request.resources.stage == .observed else {
            throw ContractError.invalid("Shared text source, owner or resource mismatch")
        }
        let digitNodes = Set(request.notation.draft.nodes.filter { $0.fontRecipe.map(StyledDigitContract.admits) == true }.map(\.id))
        switch request.resources.resolution {
        case .openTypeSharedMathText(let identity) where identity == metrics.identity && digitNodes.isEmpty: break
        case .openTypeSharedMathTextStyledDigits(let identity) where identity == metrics.identity && !digitNodes.isEmpty:
            let provided = Set(prepared.runs.filter { digitNodes.contains($0.owner) }.map(\.owner))
            guard provided == digitNodes else { throw ContractError.invalid("Styled digit preparation is incomplete") }
        case .openTypeSharedTextFamilies(let identity, let styledDigits) where identity == metrics.identity && styledDigits == !digitNodes.isEmpty:
            if styledDigits {
                let provided = Set(prepared.runs.filter { digitNodes.contains($0.owner) }.map(\.owner))
                guard provided == digitNodes else { throw ContractError.invalid("Styled digit preparation is incomplete") }
            }
        default: throw ContractError.invalid("Shared text resource selection mismatch")
        }
        let checked = try SharedOpenTypeTextProjector().project(prepared.compilation)
        guard checked.atoms == projection.atoms, checked.delimiters == projection.delimiters else { throw ContractError.invalid("Shared text projection differs from its source") }
        var worker = try OpenTypeWorker(request: request, metrics: metrics, shared: checked, prepared: prepared)
        do { return try worker.run() }
        catch let failure as Unsupported where request.equationWidth != nil {
            throw OpenTypeProjectionFailure(code: .unsupportedFeature, message: failure.message)
        }
    }
}
