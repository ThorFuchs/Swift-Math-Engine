import Foundation
import SwiftMathModel

extension TypstExporter {
    // MARK: Atoms

    static let typstOperatorNames: Set<String> = Set(("arccos arcsin arctan arg cos cosh cot coth csc csch ctg deg det dim exp "
        + "gcd lcm hom id im inf ker lg lim liminf limsup ln log max min mod Pr sec sech sin sinc sinh sup tan tanh tg tr")
        .split(separator: " ").map(String.init))

    func emitAtom(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> TypstPiece {
        guard case .atom(_, let role, let atomClass, let variant) = node.kind else { return .empty }
        let text = atomText(node)
        if let delimiter = node.delimiterIntent {
            switch delimiter.side {
            case .fixed:
                let glyph = delimiterGlyph(node)
                guard !glyph.isEmpty else { return TypstPiece("#h(0.12em)") }
                let size: String
                // KaTeX's \\big to \\Bigg are 1.2, 1.8, 2.4 and 3 em tall. Typst takes the
                // first size variant at least as tall as asked, so it is asked for a little less.
                if case .fixed(_, let level) = delimiter.size { size = ["1.1em", "1.7em", "2.3em", "2.9em"][min(max(level, 1), 4) - 1] } else { size = "1.1em" }
                let cls = delimiter.atomClass.typst
                return TypstPiece("class(\"" + cls.name + "\", stretch(" + glyph + ", size: #" + size + "))", cls)
            case .middle:
                let glyph = delimiterGlyph(node)
                return TypstPiece("class(\"normal\", mid(" + Self.nonEmpty(glyph) + "))")
            case .left, .right: break
            }
        }
        if let first = text.unicodeScalars.first, (0xE000...0xF8FF).contains(first.value) {
            approximate(id, "glyph.private", "A KaTeX-only glyph has no Unicode equivalent and is approximated.")
        }
        let scalars = Array(text.unicodeScalars)
        if role == .identifier, scalars.count == 1, let scalar = scalars.first {
            if scalar.isASCII, scalar.properties.isAlphabetic {
                switch variant {
                case .normal: return TypstPiece("upright(" + text + ")")
                case .bold: return TypstPiece("upright(bold(" + text + "))")
                case .boldItalic: return TypstPiece("bold(" + text + ")")
                case .italic: return TypstPiece(text)
                }
            }
            if let name = scalar.properties.name, name.contains("GREEK") {
                let capital = name.contains("CAPITAL")
                let escaped = TypstSyntax.escape(scalar)
                switch variant {
                case .normal: return TypstPiece(capital ? escaped : "upright(" + escaped + ")")
                case .italic: return TypstPiece(capital ? "italic(" + escaped + ")" : escaped)
                case .bold: return TypstPiece("upright(bold(" + escaped + "))")
                case .boldItalic: return TypstPiece("bold(" + escaped + ")")
                }
            }
        }
        if role == .number { return TypstPiece(TypstSyntax.escape(text)) }
        if role == .text { return TypstPiece(TypstSyntax.string(text)) }
        var out = TypstSyntax.escape(text)
        if scalars.count == 1 {
            let have = TypstClass.of(text)
            let want = atomClass.typst
            let compatible = have == want || (have.spacesAsNormal && want == .normal) || (have == .vary && (want == .binary || want == .normal))
            if !compatible {
                return TypstPiece("class(\"" + want.name + "\", " + out + ")", want)
            }
            if variant == .bold && role == .symbol { out = "bold(" + out + ")" }
            return TypstPiece(out, have == .unary ? .normal : have)
        }
        if variant == .bold && role == .symbol { out = "bold(" + out + ")" }
        return TypstPiece(out)
    }

    /// The glyph of a delimiter atom, normalized for Typst: KaTeX's \vert is
    /// the relation ∣, which Typst would space like a relation.
    func delimiterGlyph(_ node: NotationNode) -> String {
        let text = node.delimiterIntent?.definition?.logicalText ?? atomText(node)
        if text == "." || text.isEmpty { return "" }
        let normalized = text == "\u{2223}" ? "|" : text == "\u{2225}" ? "\u{2016}" : text
        return TypstSyntax.escape(normalized)
    }

    // MARK: Rows

    /// One entry of a row before spacing: an item with its classes, or explicit space.
    private struct Entry {
        var text: String
        var id: NodeID?
        var texClass: AtomClass?          // nil: explicit space
        var typstClass: TypstClass
        var spaceNode: NodeID?
        var wasBinary: Bool { texClass == .binary }
    }

    /// A row of items, with KaTeX's spacing reconciled against Typst's.
    func emitRow(_ items: [NodeID], _ style: MathStyle) -> String {
        var entries: [Entry] = []
        var index = 0
        while index < items.count {
            let id = items[index]
            guard let node = nodes[id] else { index += 1; continue }
            if isNegationPrefix(id), index + 1 < items.count, let next = nodes[items[index + 1]] {
                entries.append(negated(items[index + 1], next, style))
                index += 2
                continue
            }
            if case .atom(_, .number, _, _) = node.kind, isPlain(node), node.fontScope == nil {
                var digits = ""
                while index < items.count, let digit = nodes[items[index]], case .atom(_, .number, _, _) = digit.kind,
                      isPlain(digit), digit.fontScope == nil {
                    digits += emitAtom(items[index], digit, style).text
                    index += 1
                }
                entries.append(Entry(text: digits, id: id, texClass: .ordinary, typstClass: .normal))
                continue
            }
            if let space = spaceNode(id, style) {
                entries.append(Entry(text: emit(id, style).text, id: id, texClass: nil, typstClass: .normal, spaceNode: space))
                index += 1
                continue
            }
            var piece = emit(id, style)
            var cls = texClass(id)
            if node.mathChoice == true {
                let options = children(id)
                if style.mathChoiceIndex < options.count { cls = texClass(options[style.mathChoiceIndex]) }
            }
            if case .group(let body) = node.kind, isPlain(node), node.fontScope == nil, items.count > 1, !piece.text.isEmpty,
               ![.ordinary, .inner].contains(texClass(body)), !piece.text.hasPrefix("class(") || piece.typstClass != .normal {
                // A group is an ordinary atom in TeX: {,} is no punctuation.
                piece = TypstPiece("class(\"normal\", " + piece.text + ")")
            }
            if piece.text.isEmpty, node.kind.children.isEmpty || isEmptyContent(id) {
                index += 1
                continue
            }
            entries.append(Entry(text: piece.text, id: id, texClass: cls, typstClass: piece.typstClass))
            index += 1
        }
        return reconcileSpacing(entries, style)
    }

    private func isEmptyContent(_ id: NodeID) -> Bool {
        guard let node = nodes[id] else { return true }
        switch node.kind {
        case .row(let items): return items.allSatisfy(isEmptyContent)
        case .group(let body): return isEmptyContent(body)
        default: return false
        }
    }

    /// The node emitted as explicit horizontal space for `id`, if it is one:
    /// a kern, a named space, glue, or a \mathchoice whose current branch is one.
    func spaceNode(_ id: NodeID, _ style: MathStyle) -> NodeID? {
        guard let node = nodes[id], node.color == nil, node.link == nil else { return nil }
        if node.rule == nil, node.kern != nil || node.spaceIntent != nil || node.glueIntent != nil { return id }
        if node.mathChoice == true {
            let options = children(id)
            guard style.mathChoiceIndex < options.count else { return nil }
            return spaceNode(options[style.mathChoiceIndex], style)
        }
        if isPlain(node), node.fontScope == nil {
            switch node.kind {
            case .row(let items) where items.count == 1: return spaceNode(items[0], style)
            case .group(let body): return spaceNode(body, style)
            default: return nil
            }
        }
        return nil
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

    /// The negated relation as one character when Unicode has one, or the
    /// relation with a stroke through it.
    private func negated(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> Entry {
        if case .atom = node.kind {
            let base = atomText(node)
            let composed = (base + "\u{0338}").precomposedStringWithCanonicalMapping
            if composed.unicodeScalars.count == 1 {
                return Entry(text: TypstSyntax.escape(composed), id: id, texClass: .relation, typstClass: TypstClass.of(composed) == .relation ? .relation : .normal)
            }
            approximate(id, "not.overlay", "\\not over this relation has no Unicode character; it is drawn with a stroke.")
            return Entry(text: "class(\"relation\", cancel(" + TypstSyntax.escape(base) + ", angle: #20deg, length: #80%))",
                         id: id, texClass: .relation, typstClass: .relation)
        }
        approximate(id, "not.overlay", "\\not over this relation has no Unicode character; it is drawn with a stroke.")
        return Entry(text: "class(\"relation\", cancel(" + Self.nonEmpty(emit(id, style).text) + ", angle: #20deg))",
                     id: id, texClass: .relation, typstClass: .relation)
    }

    // MARK: Spacing

    /// TeX's space between two atom classes in mu, from the TeXbook's table.
    /// Entries KaTeX drops in script styles are negative here.
    private static func texSpace(_ left: AtomClass, _ right: AtomClass) -> Int {
        switch (left, right) {
        case (.ordinary, .operator): 3
        case (.ordinary, .binary): -4
        case (.ordinary, .relation): -5
        case (.ordinary, .inner): -3
        case (.operator, .ordinary), (.operator, .operator): 3
        case (.operator, .relation): -5
        case (.operator, .inner): -3
        case (.binary, .ordinary), (.binary, .operator), (.binary, .open), (.binary, .inner): -4
        case (.relation, .ordinary), (.relation, .operator), (.relation, .open), (.relation, .inner): -5
        case (.close, .operator): 3
        case (.close, .binary): -4
        case (.close, .relation): -5
        case (.close, .inner): -3
        case (.punctuation, .ordinary), (.punctuation, .operator), (.punctuation, .relation), (.punctuation, .open),
             (.punctuation, .close), (.punctuation, .punctuation), (.punctuation, .inner): -3
        case (.inner, .ordinary): -3
        case (.inner, .operator): 3
        case (.inner, .binary): -4
        case (.inner, .relation): -5
        case (.inner, .open), (.inner, .punctuation), (.inner, .inner): -3
        default: 0
        }
    }

    static func texSpace(_ left: AtomClass, _ right: AtomClass, _ style: MathStyle) -> Int {
        let space = texSpace(left, right)
        if space >= 0 { return space }
        return style == .script || style == .scriptScript ? 0 : -space
    }

    /// Typst's space between two adjacent items in mu (typst-library math/ir/process.rs).
    static func typstSpace(_ left: TypstClass, _ right: TypstClass, _ style: MathStyle) -> Int {
        let script = style == .script || style == .scriptScript
        switch (left, right) {
        case (_, .punctuation): return 0
        case (.punctuation, _) where !script: return 3
        case (.opening, _), (_, .closing): return 0
        case (.relation, .relation): return 0
        case (.relation, _) where !script: return 5
        case (_, .relation) where !script: return 5
        case (.binary, _) where !script: return 4
        case (_, .binary) where !script: return 4
        case (.large, .opening), (.large, .fence): return 0
        case (.large, _), (_, .large): return 3
        default: return 0
        }
    }

    /// Joins a row's entries so that Typst spaces them as KaTeX does:
    /// TeX's binary-to-ordinary demotion, the spaces of the inner class that
    /// Typst lacks, and class spaces next to explicit spaces, which Typst drops.
    private func reconcileSpacing(_ input: [Entry], _ style: MathStyle) -> String {
        var entries = input
        let items = entries.indices.filter { entries[$0].texClass != nil }
        guard !items.isEmpty else { return TypstSyntax.join(entries.map(\.text)) }

        // TeX's classes after demotion (TeXbook rules 5 and 6).
        var final: [Int: AtomClass] = [:]
        var previous: Int?
        for item in items {
            var cls = entries[item].texClass ?? .ordinary
            if cls == .binary {
                let before = previous.flatMap { final[$0] }
                if before.map({ [.binary, .operator, .relation, .open, .punctuation].contains($0) }) ?? true { cls = .ordinary }
            }
            if [.relation, .close, .punctuation].contains(cls), let previous, final[previous] == .binary { final[previous] = .ordinary }
            final[item] = cls
            previous = item
        }
        if let last = items.last, final[last] == .binary { final[last] = .ordinary }

        // Typst's classes, with its own rule for variable operators (+, −).
        var typst: [Int: TypstClass] = [:]
        var lastTypst: TypstClass?
        for index in entries.indices {
            guard entries[index].texClass != nil else { lastTypst = nil; continue }
            var cls = entries[index].typstClass
            if cls == .vary {
                if let lastTypst, [.normal, .closing, .fence].contains(lastTypst) { cls = .binary } else { cls = .normal }
            }
            typst[index] = cls
            lastTypst = cls
        }

        // Make each item's class agree where the two disagree on binary operators.
        for item in items {
            let tex = final[item] ?? .ordinary
            let have = typst[item] ?? .normal
            if entries[item].wasBinary, tex == .ordinary, have == .binary {
                entries[item].text = "class(\"normal\", " + entries[item].text + ")"
                typst[item] = .normal
            } else if tex == .binary, have != .binary, entries[item].typstClass == .vary || entries[item].typstClass.spacesAsNormal {
                entries[item].text = "class(\"binary\", " + entries[item].text + ")"
                typst[item] = .binary
            }
        }

        // Space between neighbours.
        var extraBefore: [Int: String] = [:]
        var addToSpace: [Int: Double] = [:]
        for (a, b) in zip(items, items.dropFirst()) {
            let left = final[a] ?? .ordinary, right = final[b] ?? .ordinary
            let tex = Self.texSpace(left, right, style)
            if b - a > 1 {
                // Typst drops its class space next to explicit space; TeX adds both.
                if tex > 0, let space = (a + 1..<b).last(where: { entries[$0].spaceNode != nil }) {
                    addToSpace[space, default: 0] += Double(tex) / 18
                }
                continue
            }
            let have = Self.typstSpace(typst[a] ?? .normal, typst[b] ?? .normal, style)
            if tex == have { continue }
            if have == 0, tex > 0 {
                extraBefore[b] = Self.namedSpace(mu: tex)
            } else if tex == 0, have == 3, typst[a] == .large || typst[b] == .large {
                // An operator next to a relation or comma in script style: TeX adds nothing.
                let op = typst[a] == .large ? a : b
                if !entries[op].text.hasPrefix("class(") {
                    entries[op].text = "class(\"normal\", " + entries[op].text + ")"
                    typst[op] = .normal
                }
            }
        }
        // An operator turned normal keeps TeX's unconditional thin space to ordinary neighbours.
        for (a, b) in zip(items, items.dropFirst()) where b - a == 1 && extraBefore[b] == nil {
            let tex = Self.texSpace(final[a] ?? .ordinary, final[b] ?? .ordinary, style)
            let have = Self.typstSpace(typst[a] ?? .normal, typst[b] ?? .normal, style)
            if tex > 0, have == 0 { extraBefore[b] = Self.namedSpace(mu: tex) }
        }

        var parts: [String] = []
        for index in entries.indices {
            if let extra = extraBefore[index] { parts.append(extra) }
            if let add = addToSpace[index], let space = entries[index].spaceNode, let node = nodes[space] {
                parts.append(emitSpace(space, node, addingEm: add))
            } else {
                parts.append(entries[index].text)
            }
        }
        return TypstSyntax.join(parts)
    }

    static func namedSpace(mu: Int) -> String {
        switch mu {
        case 3: "thin"
        case 4: "med"
        case 5: "thick"
        default: "#h(" + TypstSyntax.number(Double(mu) / 18) + "em)"
        }
    }

    // MARK: Explicit space

    /// A kern, named space, glue or rule. `addingEm` is the class space TeX
    /// adds next to it, which Typst would drop.
    func emitSpace(_ id: NodeID, _ node: NotationNode, addingEm add: Double) -> String {
        if let rule = node.rule {
            var baseline = "0pt"
            if let shift = rule.shift {
                let (value, unit) = TypstSyntax.length(shift)
                baseline = TypstSyntax.number(-value) + unit
            }
            return "#context box(width: " + TypstSyntax.lengthLiteral(rule.width) + ", height: " + TypstSyntax.lengthLiteral(rule.height)
                + ", baseline: " + baseline + ", fill: text.fill)"
        }
        var em = add
        var fixed: String?
        if let space = node.spaceIntent {
            switch space.unit {
            case .mu: em += space.value / 18
            case .em: em += space.value
            }
        } else if let glue = node.glueIntent {
            em += glue.mu / 18
        } else if let kern = node.kern {
            switch kern {
            case .spacingGlyph(let value): em += value
            case .length(let length):
                let (value, unit) = TypstSyntax.length(length)
                if unit == "em" { em += value } else { fixed = TypstSyntax.number(value) + unit }
            }
        }
        if let fixed {
            if em == 0 { return "#h(" + fixed + ")" }
            return "#h(" + fixed + (em < 0 ? " - " : " + ") + TypstSyntax.number(abs(em)) + "em)"
        }
        switch TypstSyntax.number(em) {
        case "0": return "#h(0em)"
        case TypstSyntax.number(3.0 / 18): return "thin"
        case TypstSyntax.number(4.0 / 18): return "med"
        case TypstSyntax.number(5.0 / 18): return "thick"
        case "1": return "quad"
        case "2": return "wide"
        case let value: return "#h(" + value + "em)"
        }
    }
}
