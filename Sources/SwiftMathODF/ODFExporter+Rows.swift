import Foundation
import SwiftMathModel

extension ODFExporter {
    // MARK: Atoms

    func emitAtom(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> [ODFNode] {
        guard case .atom(_, let role, let atomClass, let variant) = node.kind else { return [] }
        let text = atomText(node)
        if let delimiter = node.delimiterIntent {
            switch delimiter.side {
            case .fixed:
                let glyph = delimiterGlyph(node)
                if case .fixed = delimiter.size {
                    approximate(id, "delimiter.size", "LibreOffice has no fixed delimiter sizes; the delimiter has its normal size.")
                }
                return glyph.isEmpty ? [] : [.symbol(glyph, delimiter.atomClass == .close ? .close : delimiter.atomClass == .open ? .open : .ordinary)]
            case .middle:
                let glyph = delimiterGlyph(node)
                approximate(id, "delimiter.middle", "\\middle outside a uniform fence is not stretched.")
                return glyph.isEmpty ? [] : [.symbol(glyph, .ordinary)]
            case .left, .right: break
            }
        }
        if text.unicodeScalars.contains(where: { (0xE000...0xF8FF).contains($0.value) }) {
            approximate(id, "glyph.private", "A KaTeX-only glyph has no Unicode equivalent and is approximated.")
        }
        if text.isEmpty { return [] }
        switch role {
        case .text:
            return [.text(text, ODFTextStyle())]
        case .number:
            return [.number(text)]
        case .identifier:
            return [.identifier(text, Self.identifierVariant(text, variant: variant, node: node))]
        case .symbol:
            switch atomClass {
            case .binary: return [.symbol(text, .binary)]
            case .relation: return [.symbol(text, .relation)]
            case .open: return [.symbol(text, .open)]
            case .close: return [.symbol(text, .close)]
            case .punctuation: return [.symbol(text, .punctuation)]
            case .ordinary, .inner, .operator:
                if text.unicodeScalars.allSatisfy(\.properties.isAlphabetic) {
                    return [.identifier(text, Self.identifierVariant(text, variant: variant, node: node))]
                }
                return [.symbol(text, .ordinary)]
            }
        }
    }

    /// The variant of an identifier: single Latin and lowercase Greek letters
    /// are italic by default, as in both readers.
    static func identifierVariant(_ text: String, variant: MathVariant, node: NotationNode) -> ODFVariant {
        if ODFMathML.isMathAlphanumeric(text) { return .upright }
        let scalars = Array(text.unicodeScalars)
        let letters = !scalars.isEmpty && scalars.allSatisfy(\.properties.isAlphabetic)
        if node.fontRecipe?.coreLetterStyle == .normal, letters { return variant == .bold ? .bold : .upright }
        switch variant {
        case .normal: return letters ? .upright : .automatic
        case .italic:
            // A reader sets a single Latin or lowercase Greek letter italic on its own.
            if scalars.count == 1, let scalar = scalars.first,
               scalar.isASCII || (0x03B1...0x03C9).contains(scalar.value) || [0x03D1, 0x03D5, 0x03D6, 0x03F0, 0x03F1, 0x03F5].contains(scalar.value) {
                return .automatic
            }
            return .italic
        case .bold: return .bold
        case .boldItalic: return .boldItalic
        }
    }

    /// The glyph of a delimiter atom; empty for `.`.
    func delimiterGlyph(_ node: NotationNode) -> String {
        let text = node.delimiterIntent?.definition?.logicalText ?? atomText(node)
        if text == "." || text.isEmpty { return "" }
        return text == "\u{2223}" ? "|" : text == "\u{2225}" ? "\u{2016}" : text
    }

    // MARK: Rows

    /// A row of items. Large operators and named operators take the items
    /// after them as their operand, up to the next relation, binary operator,
    /// punctuation or closing delimiter, as the OMML export does.
    func emitRow(_ items: [NodeID], _ style: MathStyle) -> [ODFNode] {
        var out: [ODFNode] = []
        var index = 0
        while index < items.count {
            let id = items[index]
            guard let node = nodes[id] else { index += 1; continue }
            if isNegationPrefix(id), index + 1 < items.count, let next = nodes[items[index + 1]] {
                out += negated(items[index + 1], next, style)
                index += 2
                continue
            }
            if index + 1 < items.count, let prescript = preScript(id, node, before: items[index + 1], style) {
                out += prescript
                index += 2
                continue
            }
            if let kind = operandTaker(id) {
                let end = operandEnd(items, after: index)
                let operand = ODFNode.items(emitRow(Array(items[(index + 1)..<end]), style))
                switch kind {
                case .nary: out += emitScriptsOrOperator(id, node, style, operand: operand)
                case .function: out += emitFunction(id, node, style, operand: operand)
                }
                index = end
                continue
            }
            out += emit(id, style)
            index += 1
        }
        return Self.mergeNumbers(out)
    }

    /// Adjacent digits are one number, as a reader expects.
    static func mergeNumbers(_ items: [ODFNode]) -> [ODFNode] {
        var out: [ODFNode] = []
        for item in items {
            if case .number(let digits) = item, case .number(let previous)? = out.last {
                out[out.count - 1] = .number(previous + digits)
            } else {
                out.append(item)
            }
        }
        return out
    }

    /// Scripts on an empty base before an item, as `{}_a^b X`, are that item's pre-scripts.
    func preScript(_ id: NodeID, _ node: NotationNode, before next: NodeID, _ style: MathStyle) -> [ODFNode]? {
        guard case .scripts(let base, let lower, let upper, _) = node.kind, node.arrow == nil, node.stacked == nil,
              node.color == nil, node.link == nil, node.atomClassOverride == nil,
              let baseNode = nodes[base], isEmptyGroup(baseNode),
              sourceText(id)?.trimmingCharacters(in: .whitespaces).hasPrefix("{}") == true,
              let nextNode = nodes[next], !spaceNodeOnly(next), texClass(next) == .ordinary,
              case .atom = nextNode.kind else { return nil }
        let scriptStyle = Self.scriptStyle(style)
        let sub = lower.map { ODFNode.items(emit($0, scriptStyle)) }
        let sup = upper.map { ODFNode.items(emit($0, scriptStyle)) }
        return [.prescripts(.items(emit(next, style)), sub: sub, sup: sup)]
    }

    /// A group or row without content, such as the `{}` of `{}_a X`.
    func isEmptyGroup(_ node: NotationNode) -> Bool {
        switch node.kind {
        case .row(let children): return children.isEmpty
        case .group(let child): return nodes[child].map(isEmptyGroup) ?? true
        default: return false
        }
    }

    enum OperandTaker { case nary, function }

    /// Whether an item takes the following items as its operand.
    func operandTaker(_ id: NodeID) -> OperandTaker? {
        guard let node = nodes[id], node.color == nil, node.link == nil, node.atomClassOverride == nil, node.mathSize == nil else { return nil }
        var base = node
        if case .scripts(let b, _, _, _) = node.kind, node.arrow == nil, node.stacked == nil, let inner = nodes[b] { base = inner }
        if case .largeOperator(_, let text, _) = base.kind {
            return text.unicodeScalars.count == 1 ? .nary : .function
        }
        if base.operatorIntent != nil, case .row = base.kind, base.operatorIntent?.definition?.kind != .mathopBody { return .function }
        return nil
    }

    /// The index after an operand that starts after `index`.
    func operandEnd(_ items: [NodeID], after index: Int) -> Int {
        var end = index + 1
        var depth = 0
        while end < items.count {
            let id = items[end]
            let cls = texClass(id)
            let first = end == index + 1
            if spaceNodeOnly(id), first { break }
            if cls == .open {
                depth += 1
            } else if cls == .close {
                if depth == 0 { break }
                depth -= 1
            } else if depth == 0 {
                if [.relation, .punctuation].contains(cls) { break }
                if cls == .binary && !first { break }
                if let node = nodes[id], node.delimiterIntent?.side == .middle { break }
                if case .table = nodes[id]?.kind { break }
            }
            end += 1
        }
        return end
    }

    /// Whether a node is only explicit space.
    func spaceNodeOnly(_ id: NodeID) -> Bool {
        guard let node = nodes[id] else { return false }
        if node.rule == nil, node.kern != nil || node.spaceIntent != nil || node.glueIntent != nil { return true }
        if isPlain(node), case .row(let items) = node.kind, items.count == 1 { return spaceNodeOnly(items[0]) }
        if isPlain(node), case .group(let body) = node.kind { return spaceNodeOnly(body) }
        return false
    }

    // MARK: \not

    /// KaTeX's \not: a relation row holding the zero-width slash, before the negated relation.
    private func isNegationPrefix(_ id: NodeID) -> Bool {
        guard let node = nodes[id], node.atomClassOverride == .relation, case .row(let items) = node.kind, items.count == 1 else { return false }
        var current = items[0]
        while let inner = nodes[current] {
            switch inner.kind {
            case .group(let body): current = body
            case .row(let items) where items.count == 1: current = items[0]
            case .atom(let text, _, _, _): return atomText(inner) == "\u{29F8}" || text == "\u{E020}"
            default: return false
            }
        }
        return false
    }

    /// The negated relation as one character when Unicode has one; otherwise
    /// the relation with a combining long solidus, which LibreOffice draws apart.
    private func negated(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> [ODFNode] {
        if case .atom = node.kind {
            let composed = (atomText(node) + "\u{0338}").precomposedStringWithCanonicalMapping
            if composed.unicodeScalars.count == 1 { return [.symbol(composed, .relation)] }
            approximate(id, "not.overlay", "\\not over this relation is drawn as a combining slash.")
            return [.symbol(composed, .relation)]
        }
        approximate(id, "not.overlay", "\\not over this item is drawn as a slash before it.")
        return [.symbol("\u{29F8}", .ordinary)] + emit(id, style)
    }

    // MARK: Explicit space

    /// A kern, named space, glue or rule as space of its width.
    func emitSpace(_ id: NodeID, _ node: NotationNode) -> [ODFNode] {
        if node.rule != nil {
            approximate(id, "rule", "ODF formulas have no rules; the rule is left out.")
            return []
        }
        var em: Double?
        if let space = node.spaceIntent {
            switch space.unit {
            case .mu: em = space.value / 18
            case .em: em = space.value
            }
        } else if let glue = node.glueIntent {
            em = glue.mu / 18
        } else if let kern = node.kern {
            switch kern {
            case .spacingGlyph(let value): em = value
            case .length(let length):
                switch length.unit {
                case .mu: em = length.value / 18
                case .em: em = length.value
                case .ex: em = length.value * 0.431
                default: em = nil
                }
            }
        }
        guard let em else {
            approximate(id, "space", "A space in absolute units is written as a quarter em.")
            return [.space(0.25)]
        }
        if abs(em) < 0.0001 { return [] }
        if em < 0 {
            approximate(id, "space.negative", "LibreOffice has no negative space; it is left out.")
            return []
        }
        if !ODFStarMath.isExactSpace(em) {
            approximate(id, "space", "LibreOffice writes this space with the nearest Unicode spaces.")
        }
        return [.space(em)]
    }
}
