import SwiftMathModel
import SwiftMathFontData

/// Bounded compatibility geometry from validated notation and immutable prepared data.
/// No source parsing, native font lookup, UI measurement or browser dependency.
package struct KaTeXLayout: MathLayingOut {
    package static let revision = "W01.C.katex-layout.v2"
    package static let w24Revision = "W24.C.katex-layout.everyday.v1"
    package let metrics: PreparedKaTeXMetrics
    package var producerRevision: String {
        Self.w24Revision
    }
    package init(metrics: PreparedKaTeXMetrics) { self.metrics = metrics }

    package func layout(_ request: LayoutRequest) throws -> NativeOutcome {
        try layoutInternal(request, textSpace: nil)
    }


    /// The one grammar's notation when it contains text: the same prepared
    /// KaTeX text faces as the shared macro layout.
    package func layoutWithText(_ notation: ValidatedNotationDocument, spaces: PreparedStyledTextSpaces,
                                nominalSize: DrawingPoints, overflow: OverflowPolicy = .unbounded,
                                fallback: SystemTextFallback? = nil) throws -> NativeOutcome {
        guard spaces.resources == metrics.closure, spaces.unicodeSelection,
              spaces.sharedV9Accents == true, spaces.sharedV11Dotless == true, spaces.sharedV12Accents == true,
              let mainSpace = spaces.space(for: KaTeXFace.main.fontID) else {
            return .unsupported([diagnostic(.resourceMismatch, "Text layout requires its exact prepared KaTeX closure", sourceProfile: .katex0191)])
        }
        let request = try LayoutRequest(notation: notation, profile: .kaTeXSharedText,
                                        nominalSize: nominalSize, resources: spaces.resources, overflow: overflow)
        return try layoutInternal(request, textSpace: mainSpace, styledSpaces: spaces, fallback: fallback)
    }

    private func layoutInternal(_ request: LayoutRequest, textSpace: PreparedTextSpace?,
                                styledSpaces: PreparedStyledTextSpaces? = nil,
                                fallback: SystemTextFallback? = nil) throws -> NativeOutcome {
        if let rejection = try validateLayoutRequest(request, textSpace: textSpace, sharedText: styledSpaces != nil) {
            return rejection
        }
        func diagnostic(_ code: Diagnostic.Code, _ message: String, spans: [SourceSpan] = []) -> Diagnostic {
            self.diagnostic(code,message,spans:spans,sourceProfile:request.notation.draft.sources.primary.profile)
        }
        do {
            return .laidOut(try Worker(request: request, metrics: metrics, textSpace: textSpace, styledSpaces: styledSpaces,
                                       fallback: fallback).run())
        } catch let failure as EmptyFractionGeometry.Failure {
            return .failed([diagnostic(failure.code, failure.message, spans: failure.spans)])
        } catch let failure as Unsupported {
            return .unsupported([diagnostic(.unsupportedFeature, failure.message, spans: failure.spans)])
        } catch ContractError.limitExceeded(let message) {
            return .failed([diagnostic(.resourceExhausted, message)])
        } catch ContractError.invalid(let message) {
            return .failed([diagnostic(.invalidNotation, message)])
        }
    }
    // Complete identity and budget validation before entering the much larger
    // layout worker, so the validator's transient stack frame is not live
    // during a real small-stack Lab render. All checks retain their order.
    @inline(never)
    private func validateLayoutRequest(_ request: LayoutRequest, textSpace: PreparedTextSpace?,
                                       sharedText: Bool) throws -> NativeOutcome? {
        func diagnostic(_ code: Diagnostic.Code, _ message: String, spans: [SourceSpan] = []) -> Diagnostic {
            self.diagnostic(code,message,spans:spans,sourceProfile:request.notation.draft.sources.primary.profile)
        }
        let oldMatch = textSpace == nil && request.notation.draft.sources.primary.profile == SourceContract.sourceProfile
            && request.notation.draft.producer == .compatibilityCompiler(revision:SourceContract.compilerProducer)
        guard request.notation.draft.registry == (try SourceContract.sourceRegistry), sharedText || oldMatch else {
            return .unsupported([diagnostic(.resourceMismatch,"Layout requires its exact everyday source/profile/producer")])
        }
        guard (request.profile == metrics.context.layoutProfile || (sharedText && request.profile == .kaTeXSharedText)), request.resources == metrics.closure else {
            return .unsupported([diagnostic(.resourceMismatch, "Layout requires its exact prepared KaTeX profile/closure")])
        }
        guard request.notation.draft.atomContractRevision == FeatureContract.revision,
              sharedText || request.notation.schemaVersion == metrics.context.notationSchemaVersion else {
            return .unsupported([diagnostic(.resourceMismatch, "Notation requires its explicit preparation context/schema; historical contexts stay frozen")])
        }
        if request.notation.draft.registry != metrics.selection?.registry {
            return .unsupported([diagnostic(.resourceMismatch, "Font layout requires its selected registry identity")])
        }
        guard request.nominalSize.value <= 4096, request.notation.draft.nodes.count <= 16_384 else {
            return .unsupported([diagnostic(.resourceExhausted, "First-slice size/node limit exceeded")])
        }
        if !(0.02 * request.nominalSize.value > 0) {
            return .failed([diagnostic(.resourceExhausted, "Unrepresentable stretch physical style scale")])
        }
        return nil
    }
    private func diagnostic(_ code: Diagnostic.Code, _ message: String, spans: [SourceSpan] = [], sourceProfile: SourceProfile = .katex019) -> Diagnostic {
        .init(code: code, severity: .error, component: .layout, sourceProfile: sourceProfile, spans: spans, message: message)
    }
}

struct Unsupported: Error { let message: String; let spans: [SourceSpan] }

struct Style {
    let level: Int // display, text, script, scriptscript
    let cramped: Bool
    /// KaTeX's text size (Options.size); script styles derive theirs from it.
    var size: MathSize = .normalsize
    var math: MathStyle { [.display, .text, .script, .scriptScript][level] }
    /// KaTeX sizeMultiplier: sizeAtStyle(size, style).
    var multiplier: Double { size.atStyle(math).multiplier }
    /// KaTeX getGlobalMetrics: the metric set is chosen by the effective size.
    var parameters: KaTeXParameters { .init(style: size.atStyle(math).metricStyle) }
    var sup: Self { .init(level: min(3, max(2, level + 1)), cramped: cramped, size: size) }
    var sub: Self { .init(level: min(3, max(2, level + 1)), cramped: true, size: size) }
    var numerator: Self { .init(level: min(3, level + 1), cramped: cramped, size: size) }
    var denominator: Self { .init(level: min(3, level + 1), cramped: true, size: size) }
    var cramp: Self { .init(level: level, cramped: true, size: size) }
    /// havingStyle: a style switch keeps the current size.
    func explicit(_ value: MathStyle) -> Self {
        let level = switch value { case .display: 0; case .text: 1; case .script: 2; case .scriptScript: 3 }
        return .init(level: level, cramped: false, size: size)
    }
    /// units.ts: the options that em and ex are measured in.
    var textUnits: Self { level >= 2 ? .init(level: 1, cramped: false, size: size) : self }
    /// havingSize: script styles become text; display and crampedness stay.
    func sized(_ value: MathSize) -> Self { .init(level: min(level, 1), cramped: cramped, size: value) }
}

struct Ink {
    var minX, minY, maxX, maxY: Double
    func translated(_ x: Double, _ y: Double) -> Self {
        .init(minX: minX + x, minY: minY + y, maxX: maxX + x, maxY: maxY + y)
    }
    func union(_ other: Self) -> Self {
        .init(minX: min(minX, other.minX), minY: min(minY, other.minY),
              maxX: max(maxX, other.maxX), maxY: max(maxY, other.maxY))
    }
}

enum Primitive {
    case glyph(KaTeXFace, GlyphID, Double, Double, Double, NodeID)
    /// A glyph of an installed font for a text character no KaTeX font has.
    case systemGlyph(FontResource, GlyphID, Double, Double, Double, NodeID)
    case rule(Double, Double, Double, Double, NodeID)
    case radical(Int, Double, Double, Double, Double, Double, NodeID) // shape, em, width, x, top, extra vinculum (em)
    case featurePath(FeaturePathDrawing, NodeID)
    case operatorPath(OperatorPathShape, Double, Double, Double, Double, NodeID) // shape, middle SVG units, em, x, top
    /// A filled polygon: x and y of each vertex in turn.
    case polygon([Double], NodeID)
    /// A color command's paint for the primitives up to the matching endPaint.
    case beginPaint(DisplayColor)
    case endPaint
    /// The one primitive up to the matching endMirror drawn mirrored about
    /// the vertical line at this x (reflectbox.ts). Rules and polygons are
    /// mirrored in place and never stand inside.
    case beginMirror(Double)
    case endMirror

    var operationCost: Int {
        switch self {
        case .featurePath: 4
        case .beginPaint, .beginMirror: 2 // pushState, setFillColor or transform
        default: 1
        }
    }

    func translated(_ x: Double, _ y: Double) -> Self {
        switch self {
        case .featurePath(let path, let node): .featurePath(path.translated(x, y), node)
        case .glyph(let face, let glyph, let size, let px, let py, let node):
            .glyph(face, glyph, size, px + x, py + y, node)
        case .systemGlyph(let font, let glyph, let size, let px, let py, let node):
            .systemGlyph(font, glyph, size, px + x, py + y, node)
        case .rule(let px, let py, let w, let h, let node): .rule(px + x, py + y, w, h, node)
        case .radical(let shape, let em, let width, let px, let top, let extra, let node):
            .radical(shape, em, width, px + x, top + y, extra, node)
        case .operatorPath(let shape, let middle, let em, let px, let top, let node):
            .operatorPath(shape, middle, em, px + x, top + y, node)
        case .polygon(let coordinates, let node):
            .polygon(coordinates.enumerated().map { $0.offset % 2 == 0 ? $0.element + x : $0.element + y }, node)
        case .beginMirror(let axis): .beginMirror(axis + x)
        case .beginPaint, .endPaint, .endMirror: self
        }
    }

    /// The primitives mirrored about the vertical line at `axis`.
    static func mirrored(_ primitives: [Primitive], about axis: Double) -> [Primitive] {
        var result: [Primitive] = []
        var inner: Double?
        for primitive in primitives {
            switch primitive {
            case .rule(let x, let y, let w, let h, let node): result.append(.rule(2 * axis - x - w, y, w, h, node))
            case .polygon(let coordinates, let node):
                result.append(.polygon(coordinates.enumerated().map { $0.offset % 2 == 0 ? 2 * axis - $0.element : $0.element }, node))
            case .beginPaint, .endPaint: result.append(primitive)
            case .beginMirror(let other): inner = other
            case .endMirror: inner = nil
            default:
                // Two mirrors make a shift; one more mirror wraps the primitive.
                if let other = inner { result.append(primitive.translated(2 * (axis - other), 0)) }
                else { result += [.beginMirror(axis), primitive, .endMirror] }
            }
        }
        return result
    }
}

struct FeatureScriptAnchor { let width, height, depth, italic: Double }

/// Baseline of a pinned KaTeX text accent relative to its base baseline.
/// The below case follows accent.ts's first-baseline vlist and its clearance
/// of base height + base depth + accent depth. Layout owns this geometry;
/// selecting a below accent remains a separate source/resource decision.
func sharedTextAccentBaseline(placement: SharedTextUnicodeV12.Placement,
                              baseHeight: Double, baseDepth: Double,
                              accentDepth: Double, xHeight: Double) -> Double {
    switch placement {
    case .above: baseHeight - min(baseHeight, xHeight) + max(0, accentDepth)
    case .below: -baseDepth
    }
}

struct Box {
    var featureSkew = 0.0
    var featureScriptAnchor: FeatureScriptAnchor?
    var width = 0.0, height = 0.0, depth = 0.0, italic = 0.0
    var atom: AtomClass = .ordinary
    var ink: Ink?
    var primitives: [Primitive] = []
    // Transparent schema4 math lists are flattened before outer spacing/bin cancellation.
    // Fragments retain local style; authored groups and atomic bold-symbol wrappers stop it.
    var fragments: [Box]?
    var localStyle: Style?
    var correctionFamily: KaTeXFace?
    var followingFamily: KaTeXFace?
    /// buildCommon.tryCombineChars: adjacent symbols of one font class merge,
    /// and the merged node keeps only the last italic correction.
    var combineFace: KaTeXFace?
    /// op.ts centres a one-symbol operator by CSS `top` only: the box keeps
    /// its unshifted height and depth, and only limits see the shift.
    var operatorShift = 0.0
    var isSymbol = false
    var isGlue = false
    // Source middle has no implicit class but remains a non-space neighbor.
    // Semantic atom and physical geometry remain independent and unchanged.
    var isClasslessMiddle = false
    mutating func add(_ child: Box, x: Double, y: Double) {
        height = max(height, child.height + y); depth = max(depth, child.depth - y)
        if let bounds = child.ink?.translated(x, y) { ink = ink.map { $0.union(bounds) } ?? bounds }
        primitives.append(contentsOf: child.primitives.map { $0.translated(x, y) })
    }
    mutating func addRule(x: Double, y: Double, width: Double, height: Double, node: NodeID) {
        let bounds = Ink(minX: x, minY: y, maxX: x + width, maxY: y + height)
        ink = ink.map { $0.union(bounds) } ?? bounds
        self.height = max(self.height, y + height); depth = max(depth, -y)
        primitives.append(.rule(x, y, width, height, node))
    }
}

struct Worker {
    /// The render options' layout settings, carried by the notation.
    var settings: LayoutSettings { request.notation.draft.layout }
    let request: LayoutRequest
    let metrics: PreparedKaTeXMetrics
    var textSpace: PreparedTextSpace? = nil
    var styledSpaces: PreparedStyledTextSpaces? = nil
    /// Installed fonts for text characters that no KaTeX font has.
    var fallback: SystemTextFallback? = nil
    /// The one grammar's text-bearing layout: prepared text faces, Unicode
    /// and accented text.
    var sharedText: Bool { styledSpaces != nil }
    var nominal: Double { request.nominalSize.value }

    func run() throws -> LayoutResult {
        let draft = request.notation.draft
        let nodes = Dictionary(uniqueKeysWithValues: draft.nodes.map { ($0.id, $0) })
        var textStyles: [NodeID: TextStyleIntent] = [:]
        if styledSpaces != nil {
            var pending: [(NodeID, TextStyleIntent?)] = [(draft.root, nil)]
            while let (id, inherited) = pending.popLast() {
                guard let node = nodes[id] else { throw ContractError.invalid("Missing text style node") }
                var current = inherited
                if let scope = node.textIntent?.scopeContent { current = scope.effectiveStyle }
                if case .mathTransition = node.textIntent { current = nil }
                if node.textIntent?.leafContent != nil, let current { textStyles[id] = current }
                guard node.kind.children.count <= request.notation.budgets.nodes - pending.count else {
                    throw ContractError.limitExceeded("Styled text traversal")
                }
                for child in node.kind.children.reversed() { pending.append((child, current)) }
            }
        }
        var styles: [NodeID: Style] = [:]
        var nameScopes: [NodeID: BuiltinNameScope] = [:]
        var order: [NodeID] = []
        var stack: [(NodeID, Style, Int, MathAlphabet?)] = [(draft.root, .init(level: draft.mode == .display ? 0 : 1, cramped: false), 1, nil)]
        while let (id, inherited, depth, inheritedAlphabet) = stack.popLast() {
            guard depth <= 128 else { throw ContractError.limitExceeded("C layout depth limit 128") }
            guard let node = nodes[id] else { throw ContractError.invalid("Missing validated node") }
            let alphabet = node.fontScope ?? inheritedAlphabet
            nameScopes[id] = .init(alphabet: alphabet)
            var style = inherited
            if let explicit = node.mathStyle { style = style.explicit(explicit) }
            if let size = node.mathSize { style = style.sized(size) }
            if case .fraction(_, _, let override, _) = node.kind {
                if override == .display { style = style.explicit(.display) }
                if override == .text { style = style.explicit(.text) }
            }
            if let fraction = node.generalizedFractionIntent {
                style = FeatureGeometry.style(fraction, inherited: inherited)
            }
            styles[id] = style; order.append(id)
            for child in node.kind.children {
                let next: Style
                let nextAlphabet: MathAlphabet?
                switch node.kind {
                case .fraction(let numerator, _, _, _): next = child == numerator ? style.numerator : style.denominator
                // Pinned sqrt.ts: cramped radicand; degree always uncramped SCRIPTSCRIPT.
                case .radical(let radicand, _): next = child == radicand ? style.cramp : style.explicit(.scriptScript)
                // cd.ts cdlabel: both labels of a vertical arrow in style.sup().
                case .scripts(let base, _, _, _) where node.arrow?.isVertical == true: next = child == base ? style : style.sup
                case .scripts(let base, let lower, _, _): next = child == base ? style : (child == lower ? style.sub : style.sup)
                case .table(_, let intent): next = style.explicit(intent.cellStyle)
                // An hbox argument (\fbox, \colorbox, \fcolorbox, \angl, \raisebox)
                // is parsed as styling text: it keeps the text size in a script.
                case .group where node.boxIntent?.readsHboxArgument == true: next = style.explicit(.text)
                case .group where node.decorationIntent != nil:
                    let kind = try required(node.decorationIntent, "decoration").kind
                    next = kind.recipe == .brace ? style.explicit(.display)
                        : (kind.placement == .below) || kind == .underline ? style : style.cramp
                default: next = style
                }
                if case .table(_, let intent) = node.kind, intent.resetsCellFont { nextAlphabet = nil }
                else { nextAlphabet = alphabet }
                stack.append((child, next, depth + 1, nextAlphabet))
            }
        }
        var boxes: [NodeID: Box] = [:]
        var featureBudget = FeatureWorkBudget()
        var decorationBudget = TableDecorationBudget(drawOperations: request.notation.budgets.drawOperations)
        for id in order.reversed() {
            guard let node = nodes[id], let style = styles[id] else { throw ContractError.invalid("Missing layout state") }
            func child(_ id: NodeID) throws -> Box {
                guard let value = boxes[id] else { throw ContractError.invalid("Missing child layout") }
                return value
            }
            let em = nominal * style.multiplier
            var box: Box
            switch node.kind {
            case .table(let rows, let intent):
                box = try table(node, rows: rows, intent: intent, style: style, boxes: boxes,
                                nodes: nodes, decorationBudget: &decorationBudget)
            case .atom:
                box = try layoutAtom(node, style: style, nodes: nodes, textStyles: textStyles, nameScopes: nameScopes)
                // buildCommon.makeSymbol: a symbol in text mode has no italic correction.
                if node.textIntent?.leafContent != nil && box.italic != 0 {
                    box.width -= box.italic; box.italic = 0
                }
            case .group(let body) where node.boxIntent != nil:
                box = try boxCommand(try required(node.boxIntent, "box intent"), body: try child(body), style: style, node: node.id)
            case .group:
                box = try layoutSeparated_group(node, style: style, nodes: nodes, boxes: boxes, textStyles: textStyles, nameScopes: nameScopes, featureBudget: &featureBudget)
            case .row(let ids):
                if let space = node.spaceIntent {
                    box = try authoringSpace(space, node: node, style: style)
                    break
                }
                if node.mathChoice == true {
                    box = try child(ids[style.math.mathChoiceIndex])
                    break
                }
                if let rule = node.rule {
                    let width = try FeatureGeometry.lengthPoints(rule.width, nominal: nominal, style: style, settings: settings)
                    let height = try FeatureGeometry.lengthPoints(rule.height, nominal: nominal, style: style, settings: settings)
                    let shift = try rule.shift.map { try FeatureGeometry.lengthPoints($0, nominal: nominal, style: style, settings: settings) } ?? 0
                    box = Box()
                    // An empty rule (\\vdots's strut) is only its extent.
                    if width != 0 && height != 0 { box.addRule(x: 0, y: shift, width: width, height: height, node: node.id) }
                    box.width = width; box.height = height + shift; box.depth = -shift
                    break
                }
                if let kern = node.kern {
                    box = Box(); box.isGlue = true
                    switch kern {
                    case .length(let length): box.width = try FeatureGeometry.lengthPoints(length, nominal: nominal, style: style, settings: settings)
                    case .spacingGlyph(let width): box.width = width * em
                    }
                    break
                }
                if let glue = node.glueIntent {
                    box = Box(); box.width = glue.mu / 18 * style.parameters.quad * em; box.isGlue = true
                    break
                }
                if node.fenceIntent != nil {
                    box = try fence(node, nodes: nodes, styles: styles, boxes: boxes)
                    break
                }
                let values = try ids.map(child)
                try preflightCombination(values)
                box = try fontStyleRow(values, fallback: style)
                // A real text owner is one ordinary math atom. Its
                // internal letters and math transitions must not leak
                // as fragments into the enclosing math list.
                if textSpace != nil, node.textIntent?.scopeContent != nil {
                    box.fragments = nil; box.atom = .ordinary; box.isSymbol = false
                    box.correctionFamily = nil; box.followingFamily = nil; box.combineFace = nil; box.italic = 0
                }
            case .fraction:
                box = try layoutSeparated_fraction(node, style: style, nodes: nodes, boxes: boxes, textStyles: textStyles, nameScopes: nameScopes)
            case .radical:
                box = try layoutSeparated_radical(node, style: style, nodes: nodes, boxes: boxes, textStyles: textStyles, nameScopes: nameScopes)
            case .scripts(let base, let lower, let upper, _) where node.stacked != nil:
                box = try stackedScript(node, try required(node.stacked, "stacked script"), base: base, lower: try lower.map(child), upper: try upper.map(child),
                                        style: style, nodes: nodes, boxes: boxes)
            case .scripts(let base, let lower?, let upper?, _) where node.arrow?.isVertical == true:
                box = try diagramVerticalArrow(node, arrow: try child(base), left: try child(lower), right: try child(upper), style: style)
            case .scripts(_, let lower, let upper?, _) where node.arrow != nil:
                box = try extensibleArrow(node, try required(node.arrow, "arrow"), upper: try child(upper), lower: try lower.map(child),
                                          style: style, work: &featureBudget)
            case .scripts:
                box = try layoutSeparated_scripts(node, style: style, nodes: nodes, boxes: boxes, textStyles: textStyles, nameScopes: nameScopes)
            case .largeOperator:
                box = try layoutSeparated_largeOperator(node, style: style, nodes: nodes, boxes: boxes, textStyles: textStyles, nameScopes: nameScopes)
            }
            if let intent = node.operatorIntent,
               intent.definition?.kind != .symbol {
                if let character = mathopCharacter(node, nodes: nodes, boxes: boxes) { box = character }
                box = try sealOperator(box, intent: intent, style: style, node: node)
            }
            if let paint = node.color?.paint { box = painted(box, paint) }
            box.localStyle = style
            if let override = node.atomClassOverride { box.atom = override; box.fragments = nil; box.isClasslessMiddle = false }
            try preflightCombination([box])
            guard box.primitives.count <= request.notation.budgets.drawOperations else {
                throw ContractError.limitExceeded("C layout primitive budget")
            }
            boxes[id] = box
        }
        guard var root = boxes[draft.root] else { throw ContractError.invalid("Missing root layout") }
        // KaTeX lets a formula of negative width pull what follows; a formula's
        // public advance cannot be negative, so it is clamped to zero.
        if root.width < 0 { root.width = 0 }
        try preflightFeatureOutput(root.primitives)
        var operations: [DisplayOperation] = []
        var systemFonts: [FontResource] = []
        for primitive in root.primitives {
            switch primitive {
            case .featurePath(let path, let node):
                operations.append(.pushState)
                operations.append(.clip(try rect(path.clip.minX, path.clip.minY, path.clip.maxX - path.clip.minX, path.clip.maxY - path.clip.minY)))
                operations.append(.fillPath(try path.elements(), node: node))
                operations.append(.popState)
            case .glyph(let face, let glyph, let size, let x, let y, let node):
                operations.append(.glyphs(.init(font: face.fontID, pointSize: try DrawingPoints(size),
                    glyphs: [.init(glyph: glyph, position: try point(x, y))], node: node)))
            case .systemGlyph(let font, let glyph, let size, let x, let y, let node):
                systemFonts.append(font)
                operations.append(.glyphs(.init(font: font.id, pointSize: try DrawingPoints(size),
                    glyphs: [.init(glyph: glyph, position: try point(x, y))], node: node)))
            case .rule(let x, let y, let w, let h, let node):
                operations.append(.fillRule(try rect(x, y, w, h), node: node))
            case .radical(let shape, let em, let width, let x, let top, let extra, let node):
                operations.append(.fillPath(try RadicalGeometry.path(shape: shape, width: width, em: em, x: x, top: top, extra: extra), node: node))
            case .operatorPath(let shape, let middle, let em, let x, let top, let node):
                operations.append(.fillPath(try OperatorGeometry.path(shape: shape, middle: middle, em: em, x: x, top: top), node: node))
            case .polygon(let coordinates, let node):
                var elements: [PathElement] = []
                for index in stride(from: 0, to: coordinates.count, by: 2) {
                    let vertex = try point(coordinates[index], coordinates[index + 1])
                    elements.append(index == 0 ? .move(vertex) : .line(vertex))
                }
                elements.append(.close)
                operations.append(.fillPath(elements, node: node))
            case .beginPaint(let color):
                operations.append(.pushState); operations.append(.setFillColor(color))
            case .endPaint, .endMirror:
                operations.append(.popState)
            case .beginMirror(let axis):
                operations.append(.pushState)
                operations.append(.transform(try AffineTransform(a: -1, b: 0, c: 0, d: 1, translation: point(2 * axis, 0))))
            }
        }
        guard let rootNode = nodes[draft.root] else { throw ContractError.invalid("Missing F0 ink root") }
        let publicInk = try EmptyFractionInkBounds.rect(for: root, root: rootNode, nodes: nodes)
        let rootAxisMultiplier = styles[draft.root]?.multiplier ?? 1
        let formula = try FormulaMetrics(advance: DrawingPoints(root.width), ascent: DrawingPoints(max(0, root.height)),
            descent: DrawingPoints(max(0, root.depth)), mathAxis: DrawingPoints(nominal * 0.25 *
                rootAxisMultiplier),
            inkBounds: publicInk)
        let list = try DisplayList(profile: request.profile,
            resources: SystemTextFallback.closure(request.resources, adding: systemFonts), metrics: formula,
            producer: .layoutEngine(revision: sharedText ? "RC1.S2.C.katex.macro.shared.v15" : KaTeXLayout(metrics: metrics).producerRevision), operations: operations,
            budgets: request.notation.budgets, knownNodes: Set(draft.nodes.map(\.id)))
        return try LayoutResult(request: request, displayList: list)
    }

    private func fontGlyph(_ recipe: FontAtomRecipe, em: Double, atom: AtomClass, node: NotationNode) throws -> Box {
        guard metrics.selection?.recipeIDs.contains(recipe.id) == true, FontStyleContract.admits(recipe) else {
            throw unsupported(node, "Unknown or unselected finite font recipe")
        }
        if let gap = recipe.nativeGap { throw unsupported(node, "Finite font recipe native gap: " + gap.rawValue + " / " + recipe.id) }
        let m = try KaTeXMetrics.fontStyleCharacter(recipe)
        let face = KaTeXFace(fontFace: recipe.physicalFace)
        guard let prepared = metrics.glyph(recipe.physicalScalar, face: face) else {
            throw unsupported(node, "Finite font recipe has no exact prepared physical glyph")
        }
        var box = Box()
        // buildCommon.makeSymbol: under \mathit a symbol carries no italic correction.
        let italic = recipe.requestedAlphabet == .textItalic ? 0 : m.italic
        box.width = (m.advance + italic) * em; box.height = m.height * em; box.depth = m.depth * em
        box.italic = italic * em; box.atom = atom; box.featureSkew = m.skew * em
        if recipe.correction == .textFamilyAdjacency && face == .mainItalic && atom == .ordinary {
            // Independently specified CM text-italic controls establish this family.
            // Pinned bundled fallback recipes in other physical families retain raw
            // correction; the requested alphabet alone is not same-family proof.
            box.correctionFamily = face; box.followingFamily = face
        } else if face != .mathItalic && face != .main {
            box.combineFace = face
        }
        if prepared.inkWidth > 0 && prepared.inkHeight > 0 {
            box.ink = .init(minX: prepared.inkX * em, minY: prepared.inkY * em,
                maxX: (prepared.inkX + prepared.inkWidth) * em, maxY: (prepared.inkY + prepared.inkHeight) * em)
        }
        box.primitives = [.glyph(face, prepared.glyph, em, 0, 0, node.id)]
        box.isSymbol = true
        return box
    }
    @inline(never)
    func layoutSeparated_group(_ node: NotationNode, style: Style, nodes: [NodeID: NotationNode],
                                boxes: [NodeID: Box], textStyles: [NodeID: TextStyleIntent],
                                nameScopes: [NodeID: BuiltinNameScope], featureBudget: inout FeatureWorkBudget) throws -> Box {
        let id = node.id
        let em = nominal * style.multiplier
        func child(_ id: NodeID) throws -> Box {
            guard let value = boxes[id] else { throw ContractError.invalid("Missing child layout") }
            return value
        }
        var box: Box
        switch node.kind {
            case .group(let body):
                if sharedText, case .accent(let command, _, _) = node.textIntent {
                    var descendants = [body], leaves: [NodeID] = []
                    while let next = descendants.popLast() {
                        guard let descendant = nodes[next] else { throw ContractError.invalid("Missing accent base") }
                        if case .leaf = descendant.textIntent { leaves.append(next) }
                        descendants.append(contentsOf: descendant.kind.children)
                    }
                    guard leaves.count == 1, let baseNode = nodes[leaves[0]],
                          case .leaf(.ordinary, _, let text) = baseNode.textIntent,
                          text.unicodeScalars.count == 1, let scalar = text.unicodeScalars.first,
                          scalar.value != 0x69, scalar.value != 0x6a,
                          try textFace(textStyles[leaves[0]], node: node) == .main else {
                        throw unsupported(node, "Text accent requires one regular non-dotless text character")
                    }
                    let base = try child(body)
                    let recipe: KaTeXFeatureMetrics.Accent
                    if let text = try KaTeXFeatureMetrics.textAccent(command) { recipe = text } else {
                        let kind: DecorationKind
                        switch command {
                        case .acute: kind = .acute
                        case .grave: kind = .grave
                        case .macron: kind = .bar
                        case .breve: kind = .breve
                        case .dot: kind = .dot
                        case .diaeresis: kind = .ddot
                        case .ring: kind = .mathring
                        case .caron: kind = .check
                        case .doubleAcute: kind = .doubleAcute
                        case .circumflex, .tilde, .cedilla, .circled:
                            throw ContractError.invalid("Text accent without its text recipe")
                        }
                        recipe = try KaTeXFeatureMetrics.accent(kind, alphabet: nil)
                    }
                    guard let mark = metrics.glyph(recipe.scalar, face: recipe.face) else {
                        throw unsupported(node, "Exact text accent glyph is absent from the prepared closure")
                    }
                    try preflightCombination([base], additionalOperations: 1)
                    let m = recipe.metrics
                    // accent.ts: the vlist's kern is -clearance; \c hangs below the
                    // base, \textcircled overlays it (top .2em) and widens the box.
                    let full = command == .circled
                    let width = full ? max(base.width, m.advance * em) : base.width
                    let x = (width - m.advance * em) / 2 + (full ? 0 : base.featureSkew)
                    let y: Double
                    switch command {
                    case .cedilla: y = -base.depth
                    case .circled: y = max(0, m.depth) * em - 0.2 * em
                    default: y = base.height - min(base.height, style.parameters.xHeight * em) + max(0, m.depth) * em
                    }
                    // The .2em of \textcircled is a CSS top: it moves the circle, not the box.
                    let logicalY = full ? y + 0.2 * em : y
                    var result = Box(); result.width = width; result.add(base, x: (width - base.width) / 2, y: 0)
                    result.depth = max(base.depth, max(0, m.depth) * em - logicalY)
                    result.primitives.append(.glyph(recipe.face, mark.glyph, em, x, y, node.id))
                    result.height = max(base.height, logicalY + max(0, m.height) * em)
                    if mark.inkWidth > 0 && mark.inkHeight > 0 {
                        let bounds = Ink(minX: x + mark.inkX * em, minY: y + mark.inkY * em,
                            maxX: x + (mark.inkX + mark.inkWidth) * em, maxY: y + (mark.inkY + mark.inkHeight) * em)
                        result.ink = result.ink.map { $0.union(bounds) } ?? bounds
                    }
                    box = result; break
                }
                if node.decorationIntent != nil {
                    box = try decoration(node, base: child(body), style: style, scope: nameScopes[id] ?? .init(alphabet: nil), work: &featureBudget)
                    break
                }
                var value = try child(body); value.atom = .ordinary; value.italic = 0
                value.featureScriptAnchor = nil
                value.isClasslessMiddle = false
                value.isSymbol = false
                if let fragments = value.fragments, fragments.count != 1 {
                    value.correctionFamily = nil; value.followingFamily = nil; value.combineFace = nil
                }
                value.fragments = nil
                box = value
        default: throw ContractError.invalid("Unexpected separated layout node")
        }
        return box
    }

    @inline(never)
    func layoutSeparated_fraction(_ node: NotationNode, style: Style, nodes: [NodeID: NotationNode],
                                boxes: [NodeID: Box], textStyles: [NodeID: TextStyleIntent],
                                nameScopes: [NodeID: BuiltinNameScope]) throws -> Box {
        let id = node.id
        func child(_ id: NodeID) throws -> Box {
            guard let value = boxes[id] else { throw ContractError.invalid("Missing child layout") }
            return value
        }
        var box: Box
        switch node.kind {
            case .fraction(let numerator, let denominator, _, let bar):
                let n = try child(numerator), d = try child(denominator)
                if node.generalizedFractionIntent != nil {
                    box = try featureFraction(node, numerator: n, denominator: d, style: style)
                    break
                }
                let plan = try EmptyFractionGeometry.plan(numerator: n, denominator: d, style: style,
                                                          nominal: nominal, bar: bar, node: node, settings: settings)
                try preflightCombination([n, d], additionalOperations: plan.paintsRule ? 1 : 0)
                box = plan.box(numerator: n, denominator: d, node: id)
        default: throw ContractError.invalid("Unexpected separated layout node")
        }
        return box
    }

    @inline(never)
    func layoutSeparated_radical(_ node: NotationNode, style: Style, nodes: [NodeID: NotationNode],
                                boxes: [NodeID: Box], textStyles: [NodeID: TextStyleIntent],
                                nameScopes: [NodeID: BuiltinNameScope]) throws -> Box {
        let id = node.id
        let em = nominal * style.multiplier
        func child(_ id: NodeID) throws -> Box {
            guard let value = boxes[id] else { throw ContractError.invalid("Missing child layout") }
            return value
        }
        var box: Box
        switch node.kind {
            case .radical(let radicand, let index):
                let inner = try child(radicand), p = style.parameters, theta = p.rule * em
                if let actual = nodes[radicand] { try requireNonnegativeIntrinsic(inner, node: actual) }
                if let index, let actual = nodes[index] {
                    try requireNonnegativeIntrinsic(child(index), node: actual)
                }
                let degreeForBudget = try index.map(child)
                try preflightCombination([inner] + [degreeForBudget].compactMap { $0 }, additionalOperations: 1)
                let phi = style.level == 0 ? p.xHeight * em : theta
                let innerHeight = inner.height == 0 ? p.xHeight * em : inner.height
                var clearance = theta + phi / 4
                let needed = innerHeight + inner.depth + clearance + theta
                let candidates: [(KaTeXFace, Double)] = [(.main, 1), (.size1, 1.2), (.size2, 1.8), (.size3, 2.4), (.size4, 3)]
                guard let shape = candidates.firstIndex(where: {
                    guard let m = KaTeXMetrics.character(0x221a, face: $0.0) else { return false }
                    return (m.height + m.depth) * em > needed
                }) else { throw unsupported(node, "Tall radical assembly above Size4 is not implemented") }
                // delimiter.ts makeSqrtImage: an extraVinculum thickens the
                // 0.04em line to minRuleThickness and lengthens the surd by as much.
                let extra = max(0, settings.minRuleThickness - 0.04)
                let height = (candidates[shape].1 + extra) * em, rule = (0.04 + extra) * em
                if height - rule > innerHeight + inner.depth + clearance {
                    clearance = (clearance + height - rule - innerHeight - inner.depth) / 2
                }
                let top = innerHeight + clearance + rule
                let advance = (shape == 0 ? 0.833 : 1.0) * em
                var radical = Box()
                radical.width = max(advance + inner.width, (shape == 0 ? 0.853 : 1.02) * em)
                radical.add(inner, x: advance, y: 0)
                let bounds = RadicalGeometry.ink(shape: shape, width: radical.width, em: em, top: top, extra: extra)
                radical.ink = radical.ink.map { $0.union(bounds) } ?? bounds
                radical.height = max(inner.height, top + rule) // extra rule kern in pinned sqrt.ts
                radical.depth = max(inner.depth, height - top)
                radical.primitives.append(.radical(shape, em, radical.width, 0, top, extra, id))
                if let index {
                    // Port of KaTeX 0.19.0 sqrt.ts optional-index builder and
                    // katex.scss .sqrt > .katex-root (MIT; see upstream LICENSE).
                    // Degree metrics are already scaled to scriptscript by traversal.
                    // Use TeX body height/depth, never native ink or a screenshot offset.
                    let degree = try child(index)
                    let shift = 0.6 * (radical.height - radical.depth)
                    let leftKern = 5.0 / 18.0 * em
                    let rightKern = -10.0 / 18.0 * em
                    let bodyX = leftKern + degree.width + rightKern
                    var indexed = Box()
                    indexed.add(degree, x: leftKern, y: shift)
                    indexed.add(radical, x: bodyX, y: 0)
                    indexed.width = bodyX + radical.width
                    // Present-empty is still indexed: its zero-width degree retains
                    // both kerns, overhang and original node/source identities.
                    box = indexed
                } else {
                    box = radical
                }
        default: throw ContractError.invalid("Unexpected separated layout node")
        }
        return box
    }

    @inline(never)
    func layoutSeparated_scripts(_ node: NotationNode, style: Style, nodes: [NodeID: NotationNode],
                                boxes: [NodeID: Box], textStyles: [NodeID: TextStyleIntent],
                                nameScopes: [NodeID: BuiltinNameScope]) throws -> Box {
        func child(_ id: NodeID) throws -> Box {
            guard let value = boxes[id] else { throw ContractError.invalid("Missing child layout") }
            return value
        }
        var box: Box
        switch node.kind {
            case .scripts(let baseID, let lower, let upper, let placement):
                let base = try child(baseID)
                let lo = try lower.map(child), hi = try upper.map(child)
                if let actual = nodes[baseID] { try requireNonnegativeIntrinsic(base, node: actual) }
                if let lower, let lo, let actual = nodes[lower] { try requireNonnegativeIntrinsic(lo, node: actual) }
                if let upper, let hi, let actual = nodes[upper] { try requireNonnegativeIntrinsic(hi, node: actual) }
                try preflightCombination([base] + [lo, hi].compactMap { $0 })
                guard let baseNode = nodes[baseID] else { throw ContractError.invalid("Missing script base") }
                if let decoration = baseNode.decorationIntent,
                   decoration.kind.recipe == .brace, placement == .limits {
                    box = try braceLabel(node, base: base, lower: lo, upper: hi, kind: decoration.kind, style: style)
                    break
                }
                let useLimits: Bool
                if let intent = typedOperator(baseNode, nodes: nodes) {
                    guard metrics.operatorSelection?.operatorIDs.contains(intent.definitionID) == true else {
                        throw unsupported(baseNode, "Unselected finite operator intent")
                    }
                    useLimits = intent.usesLimits(in: style.math)
                } else if let policy = operatorPolicy(baseNode, nodes: nodes) {
                    useLimits = placement == .limits || (placement == .operatorDefault && (policy == .always || (policy == .display && style.level == 0)))
                } else {
                    guard placement == .side else { throw unsupported(node, "Limits require a supported large operator") }
                    useLimits = false
                }
                box = useLimits ? operatorLimits(base: base, lower: lo, upper: hi, style: style) :
                    scripts(base: base, lower: lo, upper: hi, style: style,
                            character: FeatureContract.nucleus(of: baseID, nodes: nodes) == .character || base.featureScriptAnchor != nil)
        default: throw ContractError.invalid("Unexpected separated layout node")
        }
        return box
    }

    @inline(never)
    func layoutSeparated_largeOperator(_ node: NotationNode, style: Style, nodes: [NodeID: NotationNode],
                                boxes: [NodeID: Box], textStyles: [NodeID: TextStyleIntent],
                                nameScopes: [NodeID: BuiltinNameScope]) throws -> Box {
        let id = node.id
        let em = nominal * style.multiplier
        func child(_ id: NodeID) throws -> Box {
            guard let value = boxes[id] else { throw ContractError.invalid("Missing child layout") }
            return value
        }
        var box: Box
        switch node.kind {
            case .largeOperator(let symbolID, let text, _):
                if let intent = node.operatorIntent {
                    box = try symbolOperator(intent, style: style, node: node, nameScope: nameScopes[id] ?? .init(alphabet: nil))
                    break
                }
                guard symbolID == "sum", text == "∑" else { throw unsupported(node, "Only the sum large operator is implemented") }
                var sum = try glyph(0x2211, face: style.level == 0 ? .size2 : .size1, em: em, atom: .operator, node: node)
                let y = style.parameters.axis * em - (sum.height - sum.depth) / 2
                var shifted = Box(); shifted.width = sum.width; shifted.atom = .operator; shifted.italic = sum.italic
                shifted.add(sum, x: 0, y: y); sum = shifted; box = sum
        default: throw ContractError.invalid("Unexpected separated layout node")
        }
        return box
    }

    // Keep the large atom branch off the cooperative worker's main layout frame.
    @inline(never)
    func layoutAtom(_ node: NotationNode, style: Style, nodes: [NodeID: NotationNode],
                    textStyles: [NodeID: TextStyleIntent], nameScopes: [NodeID: BuiltinNameScope]) throws -> Box {
        let id = node.id
        let em = nominal * style.multiplier
        var box: Box
        switch node.kind {
            case .atom(let text, let role, let atomClass, let variant):
                // A styled Unicode letter in text is drawn by its math font recipe.
                if let textSpace, let leaf = node.textIntent?.leafContent, node.fontRecipe == nil, node.compatibilityFace == nil {
                    box = try layoutTextLeaf(node, text: text, leaf: leaf, style: style, textStyles: textStyles, textSpace: textSpace)
                    break
                }
                if let relation = node.negatedRelationIntent {
                    guard request.profile == .katexEveryday || (request.profile == .kaTeXSharedText) else {
                        throw unsupported(node, "Negated relation requires the exact new everyday profile")
                    }
                    let alphabet = nameScopes[id]?.alphabet
                    guard alphabet == nil || alphabet == .roman || alphabet == .normal else {
                        throw unsupported(node, "Negated relation physical alphabet recipe is not yet qualified")
                    }
                    switch relation.kind {
                    case .notEqual:
                        let base = try glyph(0x3D,face:.main,em:em,atom:.relation,node:node)
                        var mark = try glyph(0xE020,face:.main,em:em,atom:.relation,node:node)
                        mark.width = 0 // \mathrlap
                        box = try NegatedRelationGeometry.notEqual(base:base,mark:mark)
                    case .notElementOf:
                        let base = try glyph(0x2208,face:.main,em:em,atom:.relation,node:node)
                        let slash = try glyph(0x2F,face:.main,em:em,atom:.ordinary,node:node)
                        box = try NegatedRelationGeometry.notElementOf(membership:base,slash:slash,
                            oneMu:style.parameters.quad/18*em)
                    }
                    break
                }
                if let name = node.operatorNameAtom {
                    guard let recipe = OperatorDelimiterContract.glyphRecipe(id: name.glyphRecipeID) else {
                        throw unsupported(node, "Unknown finite operator-name glyph")
                    }
                    box = try selectedGlyph(recipe, em: em, atom: .ordinary, node: node)
                    break
                }
                if node.delimiterIntent != nil {
                    box = try delimiter(node, style: style, target: nil)
                    break
                }
                if let recipe = node.fontRecipe {
                    box = try fontGlyph(recipe, em: em, atom: atomClass, node: node)
                    break
                }
                if let intent = node.compatibilityFace {
                    let admitted = metrics.context.admits(.init(text: text, role: role, atomClass: atomClass, variant: variant,
                        compatibilityFace: intent, coreText: node.coreText))
                    guard admitted, text.unicodeScalars.count == 1,
                          let scalar = text.unicodeScalars.first else {
                        throw unsupported(node, "Explicit atom requires its admitted preparation stage and closed face tuple")
                    }
                    box = try glyph(scalar.value, face: KaTeXFace(intent: intent), em: em, atom: atomClass, node: node)
                    if textItalicCapital(node.id, nodes: nodes, allowScripts: false) != nil {
                        box.correctionFamily = .mainItalic; box.followingFamily = .mainItalic
                    }
                    break
                }
                // The pinned non-ASCII ordinary delimiters are Main-Regular symbols.
                // Their source records predate compatibilityFace metadata; require
                // the exact selected recipe and prepared physical tuple here.
                if role == .symbol, variant == .normal, text.unicodeScalars.count == 1,
                   let scalar = text.unicodeScalars.first?.value, let recipe = node.origin.recipeID,
                   let expected = KaTeXLayout.ordinaryDelimiterRecipes[recipe],
                   expected.scalar == scalar, expected.atom == atomClass {
                    box = try operatorGlyph(scalar, face: .mainRegular, em: em, atom: atomClass, node: node)
                    break
                }
                guard role != .text, text.unicodeScalars.count == 1, let scalar = text.unicodeScalars.first,
                      (33...126).contains(scalar.value), variant == .normal || (role == .identifier && variant == .italic) else {
                    throw unsupported(node, "Only single ASCII mathematical atoms in normal/identifier italic are implemented")
                }
                box = try glyph(scalar.value, face: variant == .italic ? .mathItalic : .main,
                                em: em, atom: atomClass, node: node)
        default: throw ContractError.invalid("Expected atom layout node")
        }
        return box
    }

    // Text-only recipes do not consume stack for ordinary math atoms.
    @inline(never)
    func layoutTextLeaf(_ node: NotationNode, text: String, leaf: TextNodeIntent.LeafContent,
                        style: Style, textStyles: [NodeID: TextStyleIntent], textSpace: PreparedTextSpace) throws -> Box {
        let id = node.id
        let em = nominal * style.multiplier
        var box: Box
                    let face = try styledSpaces == nil ? KaTeXFace.main : textFace(textStyles[id], node: node)
                    switch leaf.kind {
                    case .space:
                        guard let selected = styledSpaces?.space(for: face.fontID) ?? (styledSpaces == nil ? textSpace : nil) else {
                            throw unsupported(node, "Styled text face has no observed blank in this closure")
                        }
                        box = Box(); box.width = selected.advanceEm * em; box.atom = .ordinary
                    case .ordinary:
                        guard text.unicodeScalars.count == 1, let scalar = text.unicodeScalars.first else {
                            throw unsupported(node, "Text characters must be single Unicode scalars")
                        }
                        if (request.profile == .kaTeXSharedText),
                           let decomposed = SharedTextUnicodeV12.kaTeXRecipe(for: scalar.value).map({ (base: $0.base, accent: $0.accent) }) {
                            guard [.main, .mainBold, .mainItalic, .mainBoldItalic].contains(face),
                                  let styledSpaces, styledSpaces.sharedV9Accents else {
                                throw unsupported(node, "Precomposed accent needs the selected measured roman text face")
                            }
                            let base = try styledTextGlyph(decomposed.base, face: face, em: em, node: node, resources: styledSpaces)
                            let accent = try styledTextGlyph(decomposed.accent, face: face, em: em, node: node, resources: styledSpaces)
                            try preflightCombination([base, accent], additionalOperations: 0)
                            let x = (base.width - accent.width) / 2 + base.featureSkew
                            let placement: SharedTextUnicodeV12.Placement = (request.profile == .kaTeXSharedText) ? (SharedTextUnicodeV12.kaTeXRecipe(for: scalar.value)?.placement ?? .above) : .above
                            let y = sharedTextAccentBaseline(placement: placement, baseHeight: base.height,
                                baseDepth: base.depth, accentDepth: accent.depth, xHeight: style.parameters.xHeight * em)
                            var result = Box(); result.width = base.width
                            result.add(base, x: 0, y: 0); result.add(accent, x: x, y: y)
                            box = result; break
                        }
                        if sharedText, scalar.value == 0x00d0, let styledSpaces {
                            // Eth: D with a bar across its stem, as OT1 TeX builds it.
                            var result = try styledTextGlyph(0x44, face: face, em: em, node: node, resources: styledSpaces)
                            let stem = face == .mainBold || face == .mainBoldItalic ? 0.06 : 0.04
                            result.addRule(x: -0.03 * em, y: 0.3 * em, width: 0.36 * em, height: stem * em, node: node.id)
                            box = result; break
                        }
                        if KaTeXTextSymbols.withoutKaTeXGlyph.contains(scalar.value) {
                            // Þ þ: no KaTeX font has them; the fixed fallback face draws them.
                            guard KaTeXFallback.metrics[scalar.value] != nil else {
                                throw unsupported(node, "No KaTeX font has a glyph for U+\(String(scalar.value, radix: 16, uppercase: true))")
                            }
                            box = try glyph(scalar.value, face: .stixFallback, em: em, atom: .ordinary, node: node)
                            box.italic = 0; break
                        }
                        guard (33...126).contains(scalar.value) || (sharedText && scalar.value == 0x00a3)
                                || (sharedText && KaTeXTextSymbols.scalars.contains(scalar.value))
                                || ((request.profile == .kaTeXSharedText) && SharedTextUnicodeV11.dotlessScalars.contains(scalar.value)) else {
                            box = try systemTextGlyph(scalar.value, face: face, em: em, node: node)
                            break
                        }
                        if let styledSpaces {
                            box = try styledTextGlyph(scalar.value, face: face, em: em, node: node, resources: styledSpaces)
                        } else {
                            box = try glyph(scalar.value, face: face, em: em, atom: .ordinary, node: node)
                        }
                    case .ligature: throw unsupported(node, "Text ligatures are not supported in this font")
                    }
        return box
    }

    func fontStyleRow(_ values: [Box], fallback: Style) throws -> Box {
        let fragments = values.flatMap { $0.fragments ?? [$0] }
        var children = fragments
        if children.count > 1 {
            for i in 0..<(children.count - 1) {
                if let family = children[i].correctionFamily, family == children[i + 1].followingFamily {
                    children[i].width -= children[i].italic
                    children[i].italic = 0
                } else if let face = children[i].combineFace, face == children[i + 1].combineFace,
                          children[i].atom == children[i + 1].atom,
                          children[i].featureSkew == children[i + 1].featureSkew {
                    children[i].width -= children[i].italic
                    children[i].italic = 0
                }
            }
            // buildCommon.tryCombineChars runs before the bin cancellation:
            // a merged run is one atom for classes and spacing.
            var merged: [Box] = []
            for child in children {
                if let last = merged.last, let face = last.combineFace, face == child.combineFace,
                   last.atom == child.atom, last.featureSkew == child.featureSkew,
                   last.localStyle?.multiplier == child.localStyle?.multiplier {
                    var unit = Box(); unit.atom = last.atom
                    unit.add(last, x: 0, y: 0); unit.add(child, x: last.width, y: 0)
                    unit.width = last.width + child.width
                    unit.height = max(last.height, child.height); unit.depth = max(last.depth, child.depth)
                    unit.italic = child.italic; unit.featureSkew = child.featureSkew
                    unit.combineFace = face; unit.localStyle = last.localStyle
                    merged[merged.count - 1] = unit
                } else {
                    merged.append(child)
                }
            }
            children = merged
        }
        for i in children.indices where children[i].atom == .binary {
            let left = children[..<i].last(where: { !$0.isGlue })
            let right = children[(i+1)...].first(where: { !$0.isGlue })
            // A classless existing neighbor is not the list endpoint. It
            // blocks class lookup without triggering relation cancellation.
            let cancelLeft = left == nil || left.map { !$0.isClasslessMiddle &&
                [.binary,.open,.relation,.operator,.punctuation].contains($0.atom) } == true
            let cancelRight = right == nil || right.map { !$0.isClasslessMiddle &&
                [.relation,.close,.punctuation].contains($0.atom) } == true
            if cancelLeft || cancelRight { children[i].atom = .ordinary }
        }
        var row = Box()
        for i in children.indices {
            if i > 0 && !children[i].isGlue {
                let local = children[i].localStyle ?? fallback
                let previous = children[..<i].last(where: { !$0.isGlue })
                if let previous, !previous.isClasslessMiddle, !children[i].isClasslessMiddle {
                    row.width += spacing(previous.atom,children[i].atom,tight:local.level >= 2)
                        * local.parameters.quad * nominal * local.multiplier
                }
            }
            row.add(children[i],x:row.width,y:0); row.width += children[i].width
        }
        row.fragments = fragments
        if fragments.count == 1, let only = fragments.first {
            row.featureSkew = only.featureSkew
            row.correctionFamily = only.correctionFamily; row.followingFamily = only.followingFamily
            row.combineFace = only.combineFace
            row.isClasslessMiddle = only.isClasslessMiddle
            row.isSymbol = only.isSymbol; row.italic = only.italic
        }
        return row
    }

    /// A text character that no KaTeX font has, from an installed font. As
    /// in KaTeX (getCharacterMetrics), the box takes its height and depth
    /// from 'M' in the requested face; the width is the glyph's own advance,
    /// which the browser sets.
    private func systemTextGlyph(_ scalar: UInt32, face: KaTeXFace, em: Double, node: NotationNode) throws -> Box {
        let style = SystemTextFallback.Style(
            family: [.sansSerif, .sansSerifBold, .sansSerifItalic].contains(face) ? .sans : face == .typewriter ? .monospace : .roman,
            bold: [.mainBold, .mainBoldItalic, .sansSerifBold].contains(face),
            italic: [.mainItalic, .mainBoldItalic, .sansSerifItalic].contains(face))
        guard let found = try fallback?.glyph(scalar, style: style), let m = KaTeXMetrics.character(77, face: face) else {
            throw unsupported(node, "The KaTeX fonts have no glyph for " + KaTeXFace.quoted(scalar))
        }
        var box = Box(); box.width = found.advanceEm * em; box.height = m.height * em; box.depth = m.depth * em
        box.italic = 0; box.atom = .ordinary
        if found.inkWidth > 0 && found.inkHeight > 0 {
            box.ink = .init(minX: found.inkX * em, minY: found.inkY * em,
                maxX: (found.inkX + found.inkWidth) * em, maxY: (found.inkY + found.inkHeight) * em)
        }
        box.primitives = [.systemGlyph(found.font, found.glyph, em, 0, 0, node.id)]; box.isSymbol = true
        return box
    }

    private func styledTextGlyph(_ scalar: UInt32, face: KaTeXFace, em: Double, node: NotationNode,
                                 resources: PreparedStyledTextSpaces) throws -> Box {
        let observedAdvance = KaTeXTextSymbols.physicalAdvanceScalars.contains(scalar) ? resources.glyph(scalar, for: face.fontID)?.advanceEm : nil
        let physicalAdvance = resources.sharedV11Dotless && face == .mainItalic ? SharedTextUnicodeV11.mainItalicPhysicalAdvance(for: scalar) ?? observedAdvance : observedAdvance
        let metricScalar: UInt32 = physicalAdvance == nil || observedAdvance != nil ? scalar : 77
        guard let raw = KaTeXMetrics.character(metricScalar, face: face),
              let measured = resources.glyph(scalar, for: face.fontID), measured.compatibilityMetricScalar == metricScalar,
              abs((physicalAdvance ?? raw.advance) - measured.advanceEm) <= (physicalAdvance == nil ? 0.0011 : 0.000001) else {
            throw unsupported(node, "No character metrics for \(KaTeXFace.quoted(scalar)) in style '\(face.rawValue)'")
        }
        // Pinned buildCommon.makeSymbol sets italic correction to zero in text mode.
        // In KaTeX HTML the metric fallback supplies vertical geometry, while
        // the browser lays out the actual font glyph at its physical advance.
        // Keep those planes separate for the explicit v11 dotless policy.
        var box = Box(); box.width = (physicalAdvance ?? raw.advance) * em; box.height = raw.height * em; box.depth = raw.depth * em
        box.italic = 0; box.atom = .ordinary; box.featureSkew = raw.skew * em
        if measured.inkWidth > 0 && measured.inkHeight > 0 {
            box.ink = .init(minX: measured.inkX * em, minY: measured.inkY * em,
                maxX: (measured.inkX + measured.inkWidth) * em, maxY: (measured.inkY + measured.inkHeight) * em)
        }
        box.primitives = [.glyph(face, measured.glyph, em, 0, 0, node.id)]; box.isSymbol = true
        return box
    }

    private func textFace(_ style: TextStyleIntent?, node: NotationNode) throws -> KaTeXFace {
        guard let style, style.inheritedMathFont == nil else { throw unsupported(node, "Missing selected text style") }
        let bold = style.weight == .bold, italic = style.shape == .italic
        switch style.family {
        case nil, .roman:
            return bold ? (italic ? .mainBoldItalic : .mainBold) : (italic ? .mainItalic : .main)
        case .sans:
            if bold && italic { throw unsupported(node, "Pinned sans bold-italic text face is unavailable") }
            return bold ? .sansSerifBold : italic ? .sansSerifItalic : .sansSerif
        case .monospace:
            guard !bold && !italic else { throw unsupported(node, "Pinned styled typewriter face is unavailable") }
            return .typewriter
        }
    }

    private func glyph(_ scalar: UInt32, face requested: KaTeXFace, em: Double, atom: AtomClass, node: NotationNode) throws -> Box {
        let face = KaTeXFallback.face(for: scalar, requested: requested)
        guard let m = KaTeXMetrics.character(scalar, face: face), let prepared = metrics.glyph(scalar, face: face) else {
            throw unsupported(node, "No character metrics for \(KaTeXFace.quoted(scalar)) in style '\(face.rawValue)'")
        }
        var box = Box()
        // The browser sets a glyph by its own advance. KaTeX's metric table
        // disagrees with the font only for the degree sign and the \@not slash.
        let advance = Self.browserAdvanced.contains(scalar) ? KaTeXMetrics.physicalAdvance(scalar, face: face) ?? m.advance : m.advance
        box.width = (advance + m.italic) * em; box.height = m.height * em; box.depth = m.depth * em
        box.italic = m.italic * em; box.atom = atom; box.featureSkew = m.skew * em
        if prepared.inkWidth > 0 && prepared.inkHeight > 0 {
            box.ink = .init(minX: prepared.inkX * em, minY: prepared.inkY * em,
                maxX: (prepared.inkX + prepared.inkWidth) * em, maxY: (prepared.inkY + prepared.inkHeight) * em)
        }
        box.primitives = [.glyph(face, prepared.glyph, em, 0, 0, node.id)]
        box.isSymbol = true
        // An AMS symbol carries the class amsrm, so it combines with its like.
        if face == .ams { box.combineFace = .ams }
        return box
    }
    static let browserAdvanced: Set<UInt32> = [0x00b0, 0xE020]

    private func scripts(base: Box, lower: Box?, upper: Box?, style: Style, character: Bool) -> Box {
        let em = nominal * style.multiplier, p = style.parameters
        var attachment = base
        if let anchor = base.featureScriptAnchor {
            attachment.width = anchor.width; attachment.height = anchor.height
            attachment.depth = anchor.depth; attachment.italic = anchor.italic
        }
        var up = character ? 0 : base.height - style.sup.parameters.supDrop * nominal * style.sup.multiplier
        var down = character ? 0 : base.depth + style.sub.parameters.subDrop * nominal * style.sub.multiplier
        let minUp = (style.level == 0 && !style.cramped ? p.sup1 : (style.cramped ? p.sup3 : p.sup2)) * em
        if let upper { up = max(up, minUp, upper.depth + 0.25 * p.xHeight * em) }
        if let lower {
            down = upper == nil ? max(down, p.sub1 * em, lower.height - 0.8 * p.xHeight * em) : max(down, p.sub2 * em)
        }
        if let lower, let upper, up - upper.depth - lower.height + down < 4 * p.rule * em {
            down = 4 * p.rule * em - up + upper.depth + lower.height
            let psi = 0.8 * p.xHeight * em - up + upper.depth
            if psi > 0 { up += psi; down -= psi }
        }
        var box = Box(); box.atom = base.atom; box.add(base, x: 0, y: 0)
        var extra = 0.0
        if let lower {
            box.add(lower, x: attachment.width - attachment.italic, y: -down)
            extra = max(extra, lower.width - attachment.italic)
        }
        if let upper { box.add(upper, x: attachment.width, y: up); extra = max(extra, upper.width) }
        box.width = attachment.width + extra + 0.05 * nominal
        box.followingFamily = base.followingFamily
        return box
    }


    private func operatorPolicy(_ node: NotationNode, nodes: [NodeID: NotationNode]) -> LimitsPolicy? {
        var current = node
        for _ in 0..<128 {
            switch current.kind {
            case .largeOperator(_, _, let policy): return policy
            case .row(let ids) where current.atomClassOverride == nil:
                guard ids.count == 1, let id = ids.first, let next = nodes[id] else { return nil }
                current = next
            default: return nil
            }
        }
        return nil
    }
    /// TeX collapses a single-character group, while an empty/multiple-node
    /// group remains a boundary. Only the measured finite mathit alias family
    /// participates. A following scripted character still has that family;
    /// a currently scripted character cannot enter make_ord's suppression path.
    private func textItalicCapital(_ id: NodeID, nodes: [NodeID: NotationNode], allowScripts: Bool) -> UInt32? {
        var current = id, unwrappedScript = false
        for _ in 0..<128 {
            guard let node = nodes[current] else { return nil }
            switch node.kind {
            case .group(let child): current = child
            case .row(let children):
                guard children.count == 1, let child = children.first else { return nil }
                current = child
            case .scripts(let base, _, _, _):
                guard allowScripts, !unwrappedScript else { return nil }
                unwrappedScript = true; current = base
            case .atom(let text, .identifier, .ordinary, .italic):
                guard node.compatibilityFace == .mainItalic, node.coreText == nil,
                      text.unicodeScalars.count == 1,
                      node.origin.expansions.contains(where: { expansion in
                          guard let definition = expansion.pinnedDefinition else { return false }
                          return definition.recipe == .mathItalicCapital && definition.compatibilityFace == .mainItalic
                              && definition.variant == .italic && definition.text.utf8.elementsEqual(text.utf8)
                      }) else { return nil }
                return text.unicodeScalars.first?.value
            default: return nil
            }
        }
        return nil
    }
    func unsupported(_ node: NotationNode, _ message: String) -> Unsupported {
        .init(message: message, spans: node.origin.spans)
    }
}

private func point(_ x: Double, _ y: Double) throws -> MathPoint {
    try .init(x: DrawingPoints(x), y: DrawingPoints(y))
}
private func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) throws -> MathRect {
    try .init(origin: point(x, y), width: DrawingPoints(width), height: DrawingPoints(height))
}

// Pinned spacingData.ts, with mu converted at the current mathematical style.
private func spacing(_ left: AtomClass, _ right: AtomClass, tight: Bool) -> Double {
    if tight {
        return ((left == .ordinary || left == .close || left == .inner) && right == .operator) ||
            (left == .operator && (right == .ordinary || right == .operator)) ? 3.0 / 18 : 0
    }
    switch left {
    case .ordinary, .close:
        switch right { case .operator, .inner: return 3.0 / 18; case .binary: return 4.0 / 18; case .relation: return 5.0 / 18; default: return 0 }
    case .operator:
        switch right { case .ordinary, .operator, .inner: return 3.0 / 18; case .relation: return 5.0 / 18; default: return 0 }
    case .binary: return [.ordinary, .operator, .open, .inner].contains(right) ? 4.0 / 18 : 0
    case .relation: return [.ordinary, .operator, .open, .inner].contains(right) ? 5.0 / 18 : 0
    case .open: return 0
    case .punctuation:
        if right == .relation { return 5.0 / 18 }
        return right == .binary ? 0 : 3.0 / 18
    case .inner:
        switch right { case .binary: return 4.0 / 18; case .relation: return 5.0 / 18; case .close: return 0; default: return 3.0 / 18 }
    }
}
