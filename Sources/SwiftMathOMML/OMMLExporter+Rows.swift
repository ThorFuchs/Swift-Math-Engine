import Foundation
import SwiftMathModel

extension OMMLExporter {
    // MARK: Atoms

    func emitAtom(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, _ p: OMMLRunProperties) -> [OMMLItem] {
        guard case .atom(_, let role, _, let variant) = node.kind else { return [] }
        let text = atomText(node)
        if let delimiter = node.delimiterIntent {
            switch delimiter.side {
            case .fixed:
                let glyph = delimiterGlyph(node)
                if case .fixed = delimiter.size {
                    approximate(id, "delimiter.size", "Office math has no fixed delimiter sizes; the delimiter has its normal size.")
                }
                return glyph.isEmpty ? [] : [.run(glyph, upright(p))]
            case .middle:
                let glyph = delimiterGlyph(node)
                approximate(id, "delimiter.middle", "\\middle outside a uniform fence is not stretched.")
                return glyph.isEmpty ? [] : [.run(glyph, upright(p))]
            case .left, .right: break
            }
        }
        if text.unicodeScalars.contains(where: { (0xE000...0xF8FF).contains($0.value) }) {
            approximate(id, "glyph.private", "A KaTeX-only glyph has no Unicode equivalent and is approximated.")
        }
        var properties = p
        if role == .text {
            properties.normalText = true
            return [.run(text, properties)]
        }
        properties.style = Self.mathStyle(text, role: role, variant: variant, node: node)
        return [.run(text, properties)]
    }

    /// `m:sty` for an atom: Word sets single Latin letters italic and
    /// everything else upright, so the style is written only where KaTeX differs.
    static func mathStyle(_ text: String, role: AtomRole, variant: MathVariant, node: NotationNode) -> String? {
        let scalars = Array(text.unicodeScalars)
        let letters = !scalars.isEmpty && scalars.allSatisfy { $0.properties.isAlphabetic && $0.value < 0x1D400 }
        // Mathematical alphanumerics carry their style in the character.
        if scalars.contains(where: { (0x1D400...0x1D7FF).contains($0.value) || "ℂℊℋℌℍℎℐℑℒℓℕℙℚℛℜℝℤℨℬℭℯℰℱℳℴ".unicodeScalars.contains($0) }) {
            return "p"
        }
        if node.fontRecipe?.coreLetterStyle == .normal, letters { return variant == .bold ? "b" : "p" }
        switch variant {
        case .normal: return letters ? "p" : nil
        case .italic: return letters ? "i" : nil
        case .bold: return "b"
        case .boldItalic: return "bi"
        }
    }

    /// The properties of an explicit space: the surrounding ones without a math style.
    func spacing(_ p: OMMLRunProperties) -> OMMLRunProperties {
        var q = p
        q.style = nil
        return q
    }

    func upright(_ p: OMMLRunProperties) -> OMMLRunProperties {
        var q = p
        q.style = nil
        q.normalText = false
        return q
    }

    /// The glyph of a delimiter atom; empty for `.`.
    func delimiterGlyph(_ node: NotationNode) -> String {
        let text = node.delimiterIntent?.definition?.logicalText ?? atomText(node)
        if text == "." || text.isEmpty { return "" }
        return text == "\u{2223}" ? "|" : text == "\u{2225}" ? "\u{2016}" : text
    }

    // MARK: Rows

    /// A row of items. N-ary operators and functions take the items after
    /// them as their operand, up to the next relation, binary operator,
    /// punctuation or closing delimiter, as Word's own build-up does.
    func emitRow(_ items: [NodeID], _ style: MathStyle, _ p: OMMLRunProperties) -> [OMMLItem] {
        var out: [OMMLItem] = []
        var index = 0
        while index < items.count {
            let id = items[index]
            guard let node = nodes[id] else { index += 1; continue }
            if isNegationPrefix(id), index + 1 < items.count, let next = nodes[items[index + 1]] {
                out += negated(items[index + 1], next, style, p)
                index += 2
                continue
            }
            if index + 1 < items.count, let prescript = preScript(id, node, before: items[index + 1], style, p) {
                out += prescript
                index += 2
                continue
            }
            if let kind = operandTaker(id, style) {
                let end = operandEnd(items, after: index)
                let operand = emitRow(Array(items[(index + 1)..<end]), style, p)
                switch kind {
                case .nary: out += emitScriptsOrOperator(id, node, style, p, operand: operand)
                case .function: out += emitFunction(id, node, style, p, operand: operand)
                }
                index = end
                continue
            }
            out += emit(id, style, p)
            index += 1
        }
        return out
    }

    /// Scripts on an empty base before an item, as `{}_a^b X`, are that item's
    /// pre-scripts: an `m:sPre`, since Word shows an empty base as a placeholder box.
    func preScript(_ id: NodeID, _ node: NotationNode, before next: NodeID, _ style: MathStyle,
                   _ p: OMMLRunProperties) -> [OMMLItem]? {
        guard case .scripts(let base, let lower, let upper, _) = node.kind, node.arrow == nil, node.stacked == nil,
              node.color == nil, node.link == nil, node.atomClassOverride == nil,
              let baseNode = nodes[base], isEmptyGroup(baseNode),
              // Written as `{}` in the source, not the result of a macro such as \rq.
              sourceText(id)?.trimmingCharacters(in: .whitespaces).hasPrefix("{}") == true,
              let nextNode = nodes[next], !spaceNodeOnly(next), texClass(next) == .ordinary,
              case .atom = nextNode.kind else { return nil }
        let scriptStyle = Self.scriptStyle(style)
        let sub = lower.map { emit($0, scriptStyle, p) } ?? []
        let sup = upper.map { emit($0, scriptStyle, p) } ?? []
        let control = OMMLXML.controlProperties(p)
        return [.object("<m:sPre>" + (control.isEmpty ? "" : "<m:sPrePr>" + control + "</m:sPrePr>")
                        + Self.argument("sub", sub, p) + Self.argument("sup", sup, p)
                        + Self.argument("e", emit(next, style, p), p) + "</m:sPre>")]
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
    func operandTaker(_ id: NodeID, _ style: MathStyle) -> OperandTaker? {
        guard let node = nodes[id], node.color == nil, node.link == nil, node.atomClassOverride == nil else { return nil }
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
                // A closing bracket ends the operand only when it closes
                // something outside it, as in `(\sum_i a_i)`.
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
    private func spaceNodeOnly(_ id: NodeID) -> Bool {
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

    /// The negated relation as one character when Unicode has one, or with a
    /// combining long solidus overlay, which Office math draws as \not.
    private func negated(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, _ p: OMMLRunProperties) -> [OMMLItem] {
        if case .atom = node.kind {
            let composed = (atomText(node) + "\u{0338}").precomposedStringWithCanonicalMapping
            return [.run(composed, upright(p))]
        }
        approximate(id, "not.overlay", "\\not over this item is drawn as a slash before it.")
        return [.run("\u{0338}", upright(p))] + emit(id, style, p)
    }

    // MARK: Explicit space

    /// Unicode spaces for TeX's named spaces, in em.
    static let spaces: [(em: Double, character: String)] = [
        (1.0 / 6, "\u{2009}"), (2.0 / 9, "\u{205F}"), (5.0 / 18, "\u{2004}"), (1, "\u{2003}"), (2, "\u{2003}\u{2003}"),
        (0.5, "\u{2002}"), (1.0 / 3, "\u{2004}"), (0.25, "\u{2005}"),
    ]

    /// A kern, named space, glue or rule as Unicode space characters.
    func emitSpace(_ id: NodeID, _ node: NotationNode, _ p: OMMLRunProperties) -> [OMMLItem] {
        if node.rule != nil {
            approximate(id, "rule", "Office math has no rules; the rule is left out.")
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
            approximate(id, "space", "A space in absolute units is drawn as the nearest Unicode space.")
            return [.run("\u{2005}", spacing(p))]
        }
        if abs(em) < 0.0001 { return [] }
        if em < 0 {
            approximate(id, "space.negative", "Office math has no negative space; it is left out.")
            return []
        }
        if let exact = Self.spaces.first(where: { abs($0.em - em) < 0.0001 }) { return [.run(exact.character, spacing(p))] }
        approximate(id, "space", "This space has no Unicode space of its width; the nearest is used.")
        var remaining = em
        var text = ""
        while remaining >= 1 - 0.0001 { text += "\u{2003}"; remaining -= 1 }
        if remaining > 1.0 / 12, let nearest = Self.spaces.filter({ $0.em < 1 }).min(by: { abs($0.em - remaining) < abs($1.em - remaining) }) {
            text += nearest.character
        }
        return text.isEmpty ? [] : [.run(text, spacing(p))]
    }
}
