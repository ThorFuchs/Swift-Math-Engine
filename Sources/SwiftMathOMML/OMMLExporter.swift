import Foundation
import SwiftMathModel

/// How closely an export follows the formula.
enum OMMLFidelityLevel: Int, Comparable, Sendable {
    case exact, approximate, impossible
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// One math object of an argument: a run of text, or a finished element.
enum OMMLItem: Equatable {
    case run(String, OMMLRunProperties)
    case object(String)
}

/// The result of exporting one formula.
struct OMMLExport {
    let objects: String
    let tag: String?
    let linkTarget: String?
    let level: OMMLFidelityLevel
    let diagnostics: [Diagnostic]
}

/// Writes OMML for a validated notation tree. It is a third reader of the
/// tree, beside the MathML and Typst exporters, and reads the same intents.
///
/// OMML has structures for everything TeX math builds (fractions, scripts,
/// n-ary operators, fences, matrices, accents, phantoms, boxes), but no atom
/// classes, styles or kerns: the Office math engine spaces and sizes by
/// character. Explicit spaces become Unicode space characters.
final class OMMLExporter {
    let nodes: [NodeID: NotationNode]
    let root: NodeID
    let mode: MathMode
    let source: SourceDocument
    let links: Bool
    private(set) var level = OMMLFidelityLevel.exact
    private(set) var diagnostics: [Diagnostic] = []
    private var noted = Set<String>()
    var tag: String?
    var linkTarget: String?

    init(_ document: ValidatedNotationDocument, links: Bool = false) {
        var nodes: [NodeID: NotationNode] = [:]
        for node in document.draft.nodes { nodes[node.id] = node }
        self.nodes = nodes
        self.root = document.draft.root
        self.mode = document.draft.mode
        self.source = document.draft.sources.primary
        self.links = links
    }

    func export() -> OMMLExport {
        let style: MathStyle = mode == .display ? .display : .text
        // A link around the whole formula goes to the document; Office math has no links inside equations.
        if links { linkTarget = wholeFormulaLink() }
        let objects = Self.serialize(emit(root, style, OMMLRunProperties()))
        return OMMLExport(objects: objects, tag: tag, linkTarget: linkTarget, level: level, diagnostics: diagnostics)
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
    func approximate(_ id: NodeID, _ feature: String, _ message: String, level: OMMLFidelityLevel = .approximate) {
        self.level = max(self.level, level)
        guard noted.insert(feature + "#" + String(id.rawValue)).inserted, let node = nodes[id] else { return }
        diagnostics.append(.init(code: .fidelityLoss, severity: level == .impossible ? .error : .warning, component: .notation,
                                 sourceProfile: source.profile, featureID: "omml." + feature,
                                 spans: node.origin.spans.filter { $0.source == source.key }, message: message))
    }

    func note(_ id: NodeID, _ feature: String, _ message: String) {
        guard noted.insert(feature + "#" + String(id.rawValue)).inserted, let node = nodes[id] else { return }
        diagnostics.append(.init(code: .fidelityLoss, severity: .note, component: .notation, sourceProfile: source.profile,
                                 featureID: "omml." + feature, spans: node.origin.spans.filter { $0.source == source.key },
                                 message: message))
    }

    // MARK: Serialization

    /// The items of an argument as XML; adjacent runs with the same properties become one run.
    static func serialize(_ items: [OMMLItem]) -> String {
        var out = ""
        var pending: (text: String, properties: OMMLRunProperties)?
        func flush() {
            if let run = pending { out += OMMLXML.run(run.text, run.properties); pending = nil }
        }
        for item in items {
            switch item {
            case .run(let text, let properties):
                if text.isEmpty { continue }
                if let current = pending, current.properties == properties, mergeable(current.text, text) {
                    pending = (current.text + text, properties)
                } else {
                    flush()
                    pending = (text, properties)
                }
            case .object(let xml):
                flush()
                out += xml
            }
        }
        flush()
        return out
    }

    /// Runs merge unless that would join an alignment marker with its neighbours.
    private static func mergeable(_ a: String, _ b: String) -> Bool { a != "&" && b != "&" }

    static func argument(_ name: String, _ items: [OMMLItem], _ p: OMMLRunProperties) -> String {
        OMMLXML.argument(name, serialize(items) + OMMLXML.controlProperties(p))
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

    // MARK: Main walk

    func emit(_ id: NodeID, _ style: MathStyle, _ p: OMMLRunProperties) -> [OMMLItem] {
        guard let node = nodes[id] else { return [] }
        if let link = node.link, linkTarget != link {
            note(id, "link", "The link target is dropped; only the content is exported.")
        }
        var p = p
        if let color = node.color {
            if let paint = color.paint {
                p.color = OMMLXML.hex(paint)
                if paint.alpha != 255 { approximate(id, "color.alpha", "Office math has no transparent colors; the color is opaque.") }
            } else {
                approximate(id, "color", "The color \(color.spelling) has no RGB value; the content keeps the surrounding color.")
            }
        }
        if node.mathSize != nil {
            approximate(id, "size", "Office math has no relative font sizes; the content keeps the surrounding size.")
        }
        if node.mathChoice == true {
            let options = children(id)
            guard style.mathChoiceIndex < options.count else { return [] }
            return emit(options[style.mathChoiceIndex], style, p)
        }
        if node.kern != nil || node.spaceIntent != nil || node.glueIntent != nil || node.rule != nil {
            return emitSpace(id, node, p)
        }
        if let text = node.textIntent {
            switch text {
            case .scope, .macroScope, .accent: return emitText(id, style, p)
            case .mathTransition: return emitRow(children(id), style, p)
            case .leaf, .generatedLeaf: break
            }
        }
        if let override = node.atomClassOverride, node.stacked == nil, node.fontScope != .boldSymbol {
            return emitClassOverride(id, node, override, style, p)
        }
        if node.fenceIntent != nil { return emitFence(id, node, style, p) }
        if node.operatorIntent != nil, case .row = node.kind { return emitOperatorName(id, node, style, p) }
        if let scope = node.fontScope {
            switch node.kind {
            case .row, .group: return emitFont(id, node, scope, style, p)
            default: break
            }
        }
        if let explicit = node.mathStyle {
            switch node.kind {
            case .row, .group:
                if explicit != style && !(explicit == .display && style == .display) {
                    approximate(id, "style", "Office math has no TeX styles; the content keeps the surrounding style.")
                }
                return emitRow(children(id), explicit, p)
            default: break
            }
        }
        if node.boxIntent != nil { return emitBox(id, node, style, p) }
        if node.decorationIntent != nil, case .group = node.kind { return emitDecoration(id, node, style, p) }
        switch node.kind {
        case .atom: return emitAtom(id, node, style, p)
        case .row(let items): return emitRow(items, style, p)
        case .group(let body): return emit(body, style, p)
        case .fraction: return emitFraction(id, node, style, p)
        case .radical(let radicand, let index):
            var properties = ""
            if index == nil { properties += OMMLXML.on("degHide") }
            properties += OMMLXML.controlProperties(p)
            let degree = index.map { emit($0, .scriptScript, p) } ?? []
            return [.object("<m:rad>" + (properties.isEmpty ? "" : "<m:radPr>" + properties + "</m:radPr>")
                            + Self.argument("deg", degree, OMMLRunProperties()) + Self.argument("e", emit(radicand, style, p), p) + "</m:rad>")]
        case .largeOperator: return emitLargeOperator(id, node, p)
        case .scripts: return emitScripts(id, node, style, p, operand: nil)
        case .table: return emitTable(id, node, style, p)
        }
    }

    /// The body of a node that wraps its content: a row's items or a group's body.
    func emitBody(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, _ p: OMMLRunProperties) -> [OMMLItem] {
        switch node.kind {
        case .row(let items): return emitRow(items, style, p)
        case .group(let body): return emit(body, style, p)
        default: return emitRow(children(id), style, p)
        }
    }

    /// \mathrel, \mathbin and the other class commands: Office math has no
    /// classes. A single character of that class anyway is exact; anything
    /// else keeps its content and loses the class's spacing.
    private func emitClassOverride(_ id: NodeID, _ node: NotationNode, _ override: AtomClass, _ style: MathStyle,
                                   _ p: OMMLRunProperties) -> [OMMLItem] {
        let body: [OMMLItem]
        if case .row(let items) = node.kind { body = emitRow(items, style, p) } else { body = emitBody(id, node, style, p) }
        var inner = id
        while let current = nodes[inner], children(inner).count == 1, current.kind.children.count == 1 { inner = children(inner)[0] }
        if let atom = nodes[inner], case .atom(_, _, let natural, _) = atom.kind, natural == override { return body }
        if override == .ordinary || override == .inner {
            // An ordinary box: Office math spaces a box's content as one ordinary item.
            return [.object("<m:box>" + Self.argument("e", body, p) + "</m:box>")]
        }
        if override == .relation || override == .binary || override == .operator {
            approximate(id, "class", "Office math has no atom classes; the content is spaced as an operator.")
            return [.object("<m:box><m:boxPr>" + OMMLXML.on("opEmu") + "</m:boxPr>" + Self.argument("e", body, p) + "</m:box>")]
        }
        approximate(id, "class", "Office math has no atom classes; the content keeps its own spacing.")
        return body
    }
}
