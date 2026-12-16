import Foundation
import SwiftMathModel

/// How closely an export follows the formula.
enum TypstFidelityLevel: Int, Comparable, Sendable {
    case exact, approximate, impossible
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// One emitted item: its Typst source and the class Typst will give it.
struct TypstPiece {
    var text: String
    var typstClass: TypstClass = .normal
    init(_ text: String, _ typstClass: TypstClass = .normal) { self.text = text; self.typstClass = typstClass }
    static let empty = TypstPiece("")
}

/// The result of exporting one formula.
struct TypstExport {
    let body: String
    let tag: String?
    let level: TypstFidelityLevel
    let diagnostics: [Diagnostic]
}

/// Writes Typst 0.15.1 math for a validated notation tree, in KaTeX's
/// spacing. The exporter is a second reader of the same tree as the MathML
/// exporter; it reads the same intents and keeps the math style as it goes,
/// because Typst decides \mathchoice, nested equations and script styles from
/// it.
///
/// Every `#` in the output comes from a template in this file. Text from the
/// source only reaches the output as escaped characters, as escaped strings,
/// or as numbers and colors the exporter formats itself.
final class TypstExporter {
    let nodes: [NodeID: NotationNode]
    let root: NodeID
    let mode: MathMode
    let source: SourceDocument
    let links: Bool
    private(set) var level = TypstFidelityLevel.exact
    private(set) var diagnostics: [Diagnostic] = []
    private var noted = Set<String>()
    /// Matrix cells being exported: Typst ignores line breaks inside them.
    var matrixCellDepth = 0
    var tag: String?

    init(_ document: ValidatedNotationDocument, links: Bool = false) {
        var nodes: [NodeID: NotationNode] = [:]
        for node in document.draft.nodes { nodes[node.id] = node }
        self.nodes = nodes
        self.root = document.draft.root
        self.mode = document.draft.mode
        self.source = document.draft.sources.primary
        self.links = links
    }

    func export() -> TypstExport {
        let style: MathStyle = mode == .display ? .display : .text
        let body = emit(root, style).text
        return TypstExport(body: body, tag: tag, level: level, diagnostics: diagnostics)
    }

    // MARK: Diagnostics

    /// Records that `node` could only be approximated, or not shown at all.
    func approximate(_ id: NodeID, _ feature: String, _ message: String, level: TypstFidelityLevel = .approximate) {
        self.level = max(self.level, level)
        guard noted.insert(feature + "#" + String(id.rawValue)).inserted, let node = nodes[id] else { return }
        diagnostics.append(.init(code: .fidelityLoss, severity: level == .impossible ? .error : .warning, component: .typst,
                                 sourceProfile: source.profile, featureID: "typst." + feature,
                                 spans: node.origin.spans.filter { $0.source == source.key }, message: message))
    }

    func note(_ id: NodeID, _ feature: String, _ message: String) {
        guard noted.insert(feature + "#" + String(id.rawValue)).inserted, let node = nodes[id] else { return }
        diagnostics.append(.init(code: .fidelityLoss, severity: .note, component: .typst, sourceProfile: source.profile,
                                 featureID: "typst." + feature, spans: node.origin.spans.filter { $0.source == source.key },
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

    /// The text an atom shows.
    func atomText(_ node: NotationNode) -> String {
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

    static func styleFunction(_ style: MathStyle) -> String {
        switch style { case .display: "display"; case .text: "inline"; case .script: "script"; case .scriptScript: "sscript" }
    }

    /// `display(x)`, `inline(x)` or an uncramped `script(x)` / `sscript(x)`:
    /// Typst's script functions are cramped by default, KaTeX's style commands are not.
    static func styled(_ body: String, _ style: MathStyle) -> String {
        let function = styleFunction(style)
        let extra = style == .script || style == .scriptScript ? ", cramped: #false" : ""
        return function + "(" + nonEmpty(body) + extra + ")"
    }

    /// A nested equation for `#box`, `#hide` and the like. Each `$…$` starts
    /// in text style again, so the current style is written into it.
    static func nestedEquation(_ body: String, _ style: MathStyle) -> String {
        style == .text ? "$" + body + "$" : "$" + styled(body, style) + "$"
    }

    /// An argument may not be empty: `""` is an empty item.
    static func nonEmpty(_ text: String) -> String { text.isEmpty ? "\"\"" : text }

    // MARK: Main walk

    func emit(_ id: NodeID, _ style: MathStyle) -> TypstPiece {
        guard let node = nodes[id] else { return .empty }
        if let target = node.link {
            let body = emitUnlinked(id, node, style)
            guard links else {
                note(id, "link", "The link target is dropped; only the content is exported.")
                return body
            }
            return TypstPiece("#link(" + TypstSyntax.string(target) + ", " + Self.nestedEquation(body.text, style) + ")",
                              body.typstClass)
        }
        return emitUnlinked(id, node, style)
    }

    private func emitUnlinked(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> TypstPiece {
        if let color = node.color {
            let body = emitBody(id, node, style)
            guard let paint = color.paint else {
                approximate(id, "color", "The color \(color.spelling) has no RGB value; the content keeps the surrounding color.")
                return body
            }
            return TypstPiece("text(fill: #" + TypstSyntax.color(paint) + ", " + Self.nonEmpty(body.text) + ")", body.typstClass)
        }
        if let size = node.mathSize {
            let body = emitBody(id, node, style)
            return TypstPiece("text(size: #" + TypstSyntax.number(size.multiplier) + "em, " + Self.nonEmpty(body.text) + ")",
                              body.typstClass)
        }
        if node.mathChoice == true {
            let options = children(id)
            guard style.mathChoiceIndex < options.count else { return .empty }
            return emit(options[style.mathChoiceIndex], style)
        }
        if node.kern != nil || node.spaceIntent != nil || node.glueIntent != nil || node.rule != nil {
            return TypstPiece(emitSpace(id, node, addingEm: 0))
        }
        if let text = node.textIntent {
            switch text {
            case .scope, .macroScope, .accent: return TypstPiece(emitText(id, style))
            case .mathTransition: return TypstPiece(emitRow(children(id), style))
            case .leaf, .generatedLeaf: break
            }
        }
        if let override = node.atomClassOverride, node.stacked == nil, node.fontScope != .boldSymbol {
            let body: String
            if case .row(let items) = node.kind { body = emitRow(items, style) } else { body = emitBody(id, node, style).text }
            // Typst has no inner class: the row's spacing pass adds TeX's inner spaces.
            return TypstPiece("class(\"" + override.typst.name + "\", " + Self.nonEmpty(body) + ")", override.typst)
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
                return TypstPiece(Self.styled(emitRow(children(id), explicit), explicit))
            default: break
            }
        }
        if node.boxIntent != nil { return emitBox(id, node, style) }
        if node.decorationIntent != nil, case .group = node.kind { return emitDecoration(id, node, style) }
        switch node.kind {
        case .atom: return emitAtom(id, node, style)
        case .row(let items):
            let text = emitRow(items, style)
            if items.count == 1, let only = nodes[items[0]] { return TypstPiece(text, predictedClass(only, items[0], text)) }
            return TypstPiece(text)
        case .group(let body): return emit(body, style)
        case .fraction: return TypstPiece(emitFraction(id, node, style))
        case .radical(let radicand, let index):
            if let index {
                return TypstPiece("root(" + Self.nonEmpty(emit(index, .scriptScript).text) + ", "
                                  + Self.nonEmpty(emit(radicand, style).text) + ")")
            }
            return TypstPiece("sqrt(" + Self.nonEmpty(emit(radicand, style).text) + ")")
        case .largeOperator: return emitLargeOperator(node)
        case .scripts: return emitScripts(id, node, style)
        case .table: return TypstPiece(emitTable(id, node, style))
        }
    }

    /// The body of a node that wraps its content: a row's items or a group's body.
    func emitBody(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> TypstPiece {
        switch node.kind {
        case .row(let items):
            let text = emitRow(items, style)
            if items.count == 1, let only = nodes[items[0]] { return TypstPiece(text, predictedClass(only, items[0], text)) }
            return TypstPiece(text)
        case .group(let body): return emit(body, style)
        default: return TypstPiece(emitRow(children(id), style))
        }
    }

    /// The class Typst gives an emitted single item, for the spacing pass.
    private func predictedClass(_ node: NotationNode, _ id: NodeID, _ text: String) -> TypstClass {
        if text.hasPrefix("class(\"") {
            let name = text.dropFirst(7).prefix { $0 != "\"" }
            return TypstClass(rawValue: String(name)) ?? .normal
        }
        if text.hasPrefix("\\"), text.unicodeScalars.count == 2 { return TypstClass.of(String(text.dropFirst())) }
        if text.unicodeScalars.count == 1 { return TypstClass.of(text) }
        return .normal
    }
}
