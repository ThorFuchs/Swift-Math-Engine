import Foundation
import SwiftMathModel

/// How closely an export follows the formula.
enum ODFFidelityLevel: Int, Comparable, Sendable {
    case exact, approximate, impossible
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// The result of exporting one formula.
struct ODFExport {
    let formula: ODFNode
    let tag: String?
    let linkTarget: String?
    let level: ODFFidelityLevel
    let diagnostics: [Diagnostic]
}

/// Builds the presentation tree of an ODF formula from a validated notation
/// tree. It is a fourth reader of the tree, beside the MathML, Typst and OMML
/// exporters, and reads the same intents.
///
/// The tree keeps what MathML 3 can say. Where LibreOffice's StarMath has no
/// form for it (frames, backgrounds, negative space, raised boxes), the
/// approximation is recorded here, so that one fidelity covers both outputs.
final class ODFExporter {
    let nodes: [NodeID: NotationNode]
    let root: NodeID
    let mode: MathMode
    let source: SourceDocument
    let links: Bool
    private(set) var level = ODFFidelityLevel.exact
    private(set) var diagnostics: [Diagnostic] = []
    private var noted = Set<String>()
    var tag: String?
    var linkTarget: String?
    /// The font size of the content being exported, relative to \normalsize.
    private var currentSize = 1.0

    init(_ document: ValidatedNotationDocument, links: Bool = false) {
        var nodes: [NodeID: NotationNode] = [:]
        for node in document.draft.nodes { nodes[node.id] = node }
        self.nodes = nodes
        self.root = document.draft.root
        self.mode = document.draft.mode
        self.source = document.draft.sources.primary
        self.links = links
    }

    func export() -> ODFExport {
        let style: MathStyle = mode == .display ? .display : .text
        if links { linkTarget = wholeFormulaLink() }
        let formula = ODFNode.items(emit(root, style))
        return ODFExport(formula: formula, tag: tag, linkTarget: linkTarget, level: level, diagnostics: diagnostics)
    }

    /// The link of a node that is the whole formula, through single-item rows and groups.
    private func wholeFormulaLink() -> String? {
        var current = root
        while let node = nodes[current] {
            if let link = node.link { return link }
            switch node.kind {
            case .row(let items) where items.count == 1: current = items[0]
            case .group(let body): current = body
            default: return nil
            }
        }
        return nil
    }

    // MARK: Diagnostics

    /// Records that `node` could only be approximated, or not shown at all.
    func approximate(_ id: NodeID, _ feature: String, _ message: String, level: ODFFidelityLevel = .approximate) {
        self.level = max(self.level, level)
        guard noted.insert(feature + "#" + String(id.rawValue)).inserted, let node = nodes[id] else { return }
        diagnostics.append(.init(code: .fidelityLoss, severity: level == .impossible ? .error : .warning, component: .notation,
                                 sourceProfile: source.profile, featureID: "odf." + feature,
                                 spans: node.origin.spans.filter { $0.source == source.key }, message: message))
    }

    func note(_ id: NodeID, _ feature: String, _ message: String) {
        guard noted.insert(feature + "#" + String(id.rawValue)).inserted, let node = nodes[id] else { return }
        diagnostics.append(.init(code: .fidelityLoss, severity: .note, component: .notation, sourceProfile: source.profile,
                                 featureID: "odf." + feature, spans: node.origin.spans.filter { $0.source == source.key },
                                 message: message))
    }

    // MARK: Tree access

    func node(_ id: NodeID) -> NotationNode? { nodes[id] }

    func children(_ id: NodeID) -> [NodeID] {
        switch nodes[id]?.kind {
        case .row(let children): children
        case .group(let body): [body]
        default: []
        }
    }

    /// The source text a node came from, when it has one span range in the formula.
    func sourceText(_ id: NodeID) -> String? {
        guard let node = nodes[id] else { return nil }
        let spans = node.origin.spans.filter { $0.source == source.key }
        guard let low = spans.map(\.start).min(), let high = spans.map(\.end).max() else { return nil }
        let utf8 = source.text.utf8
        guard low >= 0, high <= utf8.count, low <= high else { return nil }
        return String(decoding: utf8.dropFirst(low).prefix(high - low), as: UTF8.self)
    }

    /// The text an atom shows: for an atom of an alphabet such as \mathbb,
    /// its mathematical alphanumeric character, as in MathML.
    func atomText(_ node: NotationNode) -> String {
        if let recipe = node.fontRecipe, !recipe.logicalText.isEmpty,
           !recipe.logicalText.unicodeScalars.contains(where: { (0xE000...0xF8FF).contains($0.value) || $0.value >= 0xF0000 }) {
            return recipe.logicalText
        }
        if let core = node.coreText { return core }
        if case .atom(let text, _, _, _) = node.kind { return text }
        return ""
    }

    /// Whether a node only carries its kind: no intent that changes how it is drawn.
    func isPlain(_ node: NotationNode) -> Bool {
        node.boxIntent == nil && node.arrow == nil && node.stacked == nil && node.kern == nil && node.rule == nil
            && node.mathChoice == nil && node.color == nil && node.link == nil && node.atomClassOverride == nil
            && node.operatorIntent == nil && node.delimiterIntent == nil && node.fenceIntent == nil
            && node.glueIntent == nil && node.spaceIntent == nil && node.decorationIntent == nil
            && node.generalizedFractionIntent == nil && node.textIntent == nil && node.mathSize == nil
            && node.mathStyle == nil
    }

    /// The TeX class of a node from the outside, as the MathML exporter decides it.
    func texClass(_ id: NodeID) -> AtomClass {
        guard let node = nodes[id] else { return .ordinary }
        if let override = node.atomClassOverride { return override }
        if let text = node.textIntent, text.scopeContent != nil { return .ordinary }
        if node.operatorIntent != nil { return .operator }
        if node.fenceIntent != nil { return .inner }
        if node.decorationIntent != nil { return .ordinary }
        switch node.kind {
        case .atom(_, _, let atomClass, _):
            if let delimiter = node.delimiterIntent, delimiter.side == .fixed { return delimiter.atomClass }
            return atomClass
        case .largeOperator: return .operator
        case .scripts(let base, _, _, _): return node.arrow != nil ? .relation : texClass(base)
        case .group(let body) where node.fontScope != nil || node.mathStyle != nil: return texClass(body)
        case .row(let children) where children.count == 1 && node.color == nil && node.mathSize == nil
            && node.boxIntent == nil:
            return texClass(children[0])
        default: return .ordinary
        }
    }

    // MARK: Styles

    static func scriptStyle(_ style: MathStyle) -> MathStyle {
        switch style { case .display, .text: .script; case .script, .scriptScript: .scriptScript }
    }

    static func fractionStyle(_ style: MathStyle) -> MathStyle {
        switch style { case .display: .text; case .text: .script; case .script, .scriptScript: .scriptScript }
    }

    static func color(_ paint: DisplayColor) -> ODFColor { ODFColor(red: paint.red, green: paint.green, blue: paint.blue) }

    // MARK: Main walk

    func emit(_ id: NodeID, _ style: MathStyle) -> [ODFNode] {
        guard let node = nodes[id] else { return [] }
        if let link = node.link, linkTarget != link {
            note(id, "link", "The link target is dropped; only the content is exported.")
        }
        var body: [ODFNode]
        if let size = node.mathSize {
            // KaTeX's sizes are absolute; LibreOffice's are relative to the enclosing size.
            let enclosing = currentSize
            currentSize = size.multiplier
            body = emitUncolored(id, node, style)
            currentSize = enclosing
            if abs(size.multiplier - enclosing) > 0.0001 { body = [.size(.items(body), size.multiplier / enclosing)] }
        } else {
            body = emitUncolored(id, node, style)
        }
        if let color = node.color {
            if let paint = color.paint {
                if paint.alpha != 255 { approximate(id, "color.alpha", "ODF formulas have no transparent colors; the color is opaque.") }
                body = [.color(.items(body), Self.color(paint))]
            } else {
                approximate(id, "color", "The color \(color.spelling) has no RGB value; the content keeps the surrounding color.")
            }
        }
        return body
    }

    private func emitUncolored(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> [ODFNode] {
        if node.mathChoice == true {
            let options = children(id)
            guard style.mathChoiceIndex < options.count else { return [] }
            return emit(options[style.mathChoiceIndex], style)
        }
        if node.kern != nil || node.spaceIntent != nil || node.glueIntent != nil || node.rule != nil {
            return emitSpace(id, node)
        }
        if let text = node.textIntent {
            switch text {
            case .scope, .macroScope, .accent: return emitText(id, style)
            case .mathTransition: return emitRow(children(id), style)
            case .leaf, .generatedLeaf: break
            }
        }
        if let override = node.atomClassOverride, node.stacked == nil, node.fontScope != .boldSymbol {
            return emitClassOverride(id, node, override, style)
        }
        if node.fenceIntent != nil { return emitFence(id, node, style) }
        if node.operatorIntent != nil, case .row = node.kind { return emitOperatorName(id, node, style) }
        if let scope = node.fontScope {
            switch node.kind {
            case .row, .group: return emitFont(id, node, scope, style)
            default: break
            }
        }
        if let explicit = node.mathStyle {
            switch node.kind {
            case .row, .group:
                if explicit != style && !(explicit == .display && style == .display) {
                    approximate(id, "style", "LibreOffice has no TeX styles; the content keeps the surrounding style.")
                }
                return emitRow(children(id), explicit)
            default: break
            }
        }
        if node.boxIntent != nil { return emitBox(id, node, style) }
        if node.decorationIntent != nil, case .group = node.kind { return emitDecoration(id, node, style) }
        switch node.kind {
        case .atom: return emitAtom(id, node, style)
        case .row(let items): return emitRow(items, style)
        case .group(let body): return emit(body, style)
        case .fraction: return emitFraction(id, node, style)
        case .radical(let radicand, let index):
            let degree = index.map { ODFNode.items(emit($0, .scriptScript)) }
            return [.root(.items(emit(radicand, style)), index: degree)]
        case .largeOperator: return emitLargeOperator(id, node, style, operand: nil)
        case .scripts: return emitScripts(id, node, style, operand: nil)
        case .table: return emitTable(id, node, style)
        }
    }

    /// The body of a node that wraps its content: a row's items or a group's body.
    func emitBody(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> [ODFNode] {
        switch node.kind {
        case .row(let items): return emitRow(items, style)
        case .group(let body): return emit(body, style)
        default: return emitRow(children(id), style)
        }
    }

    /// \mathrel, \mathbin and the other class commands. A single character of
    /// that class anyway is exact; a character of another class takes the
    /// requested role; anything larger keeps its content and loses the class's spacing.
    private func emitClassOverride(_ id: NodeID, _ node: NotationNode, _ override: AtomClass, _ style: MathStyle) -> [ODFNode] {
        let body: [ODFNode]
        if case .row(let items) = node.kind { body = emitRow(items, style) } else { body = emitBody(id, node, style) }
        var inner = id
        while let current = nodes[inner], children(inner).count == 1, current.kind.children.count == 1 { inner = children(inner)[0] }
        if let atom = nodes[inner], case .atom(_, _, let natural, _) = atom.kind, natural == override { return body }
        if override == .ordinary || override == .inner {
            // An ordinary group: a binary or relation sign inside loses its operator role.
            if body.count == 1, case .symbol(let character, .binary) = body[0] { return [.symbol(character, .ordinary)] }
            if body.count == 1, case .symbol(let character, .relation) = body[0] { return [.symbol(character, .ordinary)] }
            return [.row(body)]
        }
        if body.count == 1, case .symbol(let character, _) = body[0] {
            switch override {
            case .relation: return [.symbol(character, .relation)]
            case .binary: return [.symbol(character, .binary)]
            case .open: return [.symbol(character, .open)]
            case .close: return [.symbol(character, .close)]
            case .punctuation: return [.symbol(character, .punctuation)]
            default: break
            }
        }
        approximate(id, "class", "ODF formulas have no atom classes; the content keeps its own spacing.")
        return body
    }
}
