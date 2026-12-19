import Foundation
import SwiftMathModel

extension OMMLExporter {
    /// KaTeX's \dddot and \ddddot are macros over \overset with raised dots;
    /// Unicode has them as combining marks.
    static let dotAccents = [("\\ddddot", "\u{20DC}"), ("\\dddot", "\u{20DB}")]

    // MARK: Text

    /// \text and its relatives: ordinary-text runs (`m:nor`), with math
    /// inside the text continuing in the same equation, since Office math
    /// does not nest equations.
    func emitText(_ id: NodeID, _ style: MathStyle, _ p: OMMLRunProperties) -> [OMMLItem] {
        guard let node = nodes[id] else { return [] }
        var q = p
        q.normalText = true
        q.style = nil
        if let textStyle = node.textIntent?.scopeContent?.effectiveStyle {
            if textStyle.weight == .bold { q.bold = true }
            if textStyle.shape == .italic { q.italic = true }
            if textStyle.family == .sans || textStyle.family == .monospace {
                approximate(id, "text.family", "Sans-serif and monospace text use the document's text font.")
            }
        }
        var out: [OMMLItem] = []
        func walk(_ current: NodeID, _ q: OMMLRunProperties) {
            guard let child = nodes[current] else { return }
            var q = q
            if let color = child.color?.paint { q.color = OMMLXML.hex(color) }
            let intent = child.textIntent
            if let leaf = intent?.leafContent { out.append(.run(leaf.logicalText, q)); return }
            if case .mathTransition = intent {
                out += emitRow(children(current), .text, p)
                return
            }
            if case .accent(let command, _, _) = intent {
                let start = out.count
                for item in children(current) { walk(item, q) }
                if command == .circled, out.count == start + 1, case .run(let letter, let properties) = out[start],
                   let circled = Self.circled(letter) {
                    out[start] = .run(circled, properties)
                } else if let combining = command.combiningScalar.flatMap(Unicode.Scalar.init), out.count > start,
                          case .run(let last, let properties) = out[out.count - 1] {
                    var composed = last
                    composed.unicodeScalars.append(combining)
                    out[out.count - 1] = .run(composed.precomposedStringWithCanonicalMapping, properties)
                } else {
                    approximate(current, "text.accent", "This text accent has no combining character; the letter is exported without it.")
                }
                return
            }
            if case .atom = child.kind {
                if child.kern == nil { out.append(.run(atomText(child), q)) }
                return
            }
            if child.kern != nil || child.spaceIntent != nil || child.rule != nil || child.glueIntent != nil {
                out += emitSpace(current, child, q)
                return
            }
            if intent?.scopeContent != nil { out += emitText(current, style, q); return }
            if child.boxIntent != nil || child.mathSize != nil || child.link != nil {
                out += emit(current, style, q)
                return
            }
            for item in children(current) { walk(item, q) }
        }
        for item in children(id) { walk(item, q) }
        return out
    }

    /// \textcircled over one letter or digit: Unicode's circled characters.
    static func circled(_ text: String) -> String? {
        guard text.unicodeScalars.count == 1, let scalar = text.unicodeScalars.first, scalar.isASCII else { return nil }
        let value = scalar.value
        let result: UInt32?
        switch scalar {
        case "A"..."Z": result = 0x24B6 + value - 0x41
        case "a"..."z": result = 0x24D0 + value - 0x61
        case "0": result = 0x24EA
        case "1"..."9": result = 0x2460 + value - 0x31
        default: result = nil
        }
        return result.flatMap(Unicode.Scalar.init).map(String.init)
    }

    // MARK: Fences

    static let matrixDelimiters: [TableEnvironment: (String, String)] = [
        .pmatrix: ("(", ")"), .bmatrix: ("[", "]"), .Bmatrix: ("{", "}"), .vmatrix: ("|", "|"), .Vmatrix: ("\u{2016}", "\u{2016}"),
        .pmatrixStar: ("(", ")"), .bmatrixStar: ("[", "]"), .BmatrixStar: ("{", "}"), .vmatrixStar: ("|", "|"),
        .VmatrixStar: ("\u{2016}", "\u{2016}"),
    ]

    func emitFence(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, _ p: OMMLRunProperties) -> [OMMLItem] {
        guard let fence = node.fenceIntent else { return [] }
        var left = nodes[fence.left].map(delimiterGlyph) ?? ""
        var right = nodes[fence.right].map(delimiterGlyph) ?? ""
        if let body = nodes[fence.body], case .table(_, let intent) = body.kind {
            if let delimiters = Self.matrixDelimiters[intent.environment] { (left, right) = delimiters }
            switch intent.environment {
            case .cases, .dcases: (left, right) = ("{", "")
            case .rcases, .drcases: (left, right) = ("", "}")
            default: break
            }
            return [.object(self.fence(left, right, [emitTable(fence.body, body, style, p)], p))]
        }
        // \middle: one argument per segment when every separator is the same character.
        let items = fence.body == fence.left ? [] : flattenedRow(fence.body)
        let middles = items.indices.filter { nodes[items[$0]]?.delimiterIntent?.side == .middle }
        if !middles.isEmpty {
            let glyphs = Set(middles.compactMap { nodes[items[$0]].map(delimiterGlyph) })
            if glyphs.count == 1, let separator = glyphs.first, !separator.isEmpty {
                var segments: [[OMMLItem]] = []
                var start = 0
                for index in middles + [items.count] {
                    segments.append(emitRow(Array(items[start..<index]), style, p))
                    start = index + 1
                }
                return [.object(self.fence(left, right, segments, p, separator: separator))]
            }
        }
        return [.object(self.fence(left, right, [emit(fence.body, style, p)], p))]
    }

    /// The items of a plain row, through single groups.
    private func flattenedRow(_ id: NodeID) -> [NodeID] {
        guard let node = nodes[id], isPlain(node), node.fontScope == nil else { return [id] }
        switch node.kind {
        case .row(let items): return items
        case .group(let body): return flattenedRow(body)
        default: return [id]
        }
    }

    // MARK: Fonts

    /// \mathbf, \mathbb and the other alphabets. The notation tree already
    /// holds the mathematical alphanumeric characters of the alphabet, so the
    /// content is exported as it is.
    func emitFont(_ id: NodeID, _ node: NotationNode, _ scope: MathAlphabet, _ style: MathStyle,
                  _ p: OMMLRunProperties) -> [OMMLItem] {
        if scope == .boldSymbol || scope == .bold {
            var q = p
            q.style = scope == .bold ? "b" : "bi"
            let body = emitBody(id, node, style, p)
            return body.map { item in
                guard case .run(let text, var properties) = item, !properties.normalText else { return item }
                if !text.unicodeScalars.contains(where: { (0x1D400...0x1D7FF).contains($0.value) }) {
                    properties.style = scope == .bold ? "b" : (properties.style == "p" ? "b" : "bi")
                }
                return .run(text, properties)
            }
        }
        if scope == .typewriter || scope == .sans || scope == .sansItalic {
            let body = emitBody(id, node, style, p)
            let mapped = body.contains { item in
                if case .run(let text, _) = item { return text.unicodeScalars.contains { (0x1D400...0x1D7FF).contains($0.value) } }
                return false
            }
            if !mapped { approximate(id, "font", "This alphabet has no mathematical characters here; the letters keep their font.") }
            return body
        }
        return emitBody(id, node, style, p)
    }

    // MARK: Boxes

    func emitBox(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, _ p: OMMLRunProperties) -> [OMMLItem] {
        guard let box = node.boxIntent else { return [] }
        let body = emitBody(id, node, style, p)
        func phantom(show: Bool, _ flags: [String]) -> [OMMLItem] {
            var properties = show ? "" : OMMLXML.property("show", "0")
            for flag in flags { properties += OMMLXML.on(flag) }
            properties += OMMLXML.controlProperties(p)
            return [.object("<m:phant>" + (properties.isEmpty ? "" : "<m:phantPr>" + properties + "</m:phantPr>")
                            + Self.argument("e", body, p) + "</m:phant>")]
        }
        func border(_ flags: [String]) -> [OMMLItem] {
            let properties = flags.map(OMMLXML.on).joined() + OMMLXML.controlProperties(p)
            return [.object("<m:borderBox>" + (properties.isEmpty ? "" : "<m:borderBoxPr>" + properties + "</m:borderBoxPr>")
                            + Self.argument("e", body, p) + "</m:borderBox>")]
        }
        let allHidden = ["hideTop", "hideBot", "hideLeft", "hideRight"]
        switch box {
        case .phantom: return phantom(show: false, [])
        case .horizontalPhantom: return phantom(show: false, ["zeroAsc", "zeroDesc"])
        case .verticalPhantom: return phantom(show: false, ["zeroWid"])
        case .smash(let height, let depth):
            return phantom(show: true, (height ? ["zeroAsc"] : []) + (depth ? ["zeroDesc"] : []))
        case .lap:
            approximate(id, "box.lap", "Office math cannot choose the side a zero-width box overlaps.")
            return phantom(show: true, ["zeroWid"])
        case .framed(let background, let ruled, let borderColor):
            if let paint = background?.paint {
                approximate(id, "box.background", "Office math shades the runs of a box, not the box.")
                var q = p
                q.shading = OMMLXML.hex(paint)
                let shaded = emitBody(id, node, style, q)
                if !ruled { return shaded }
                return [.object("<m:borderBox>" + Self.argument("e", shaded, p) + "</m:borderBox>")]
            }
            if borderColor?.paint != nil {
                approximate(id, "box.borderColor", "Office math draws a box's border in the color of its content.")
            }
            return ruled ? border([]) : body
        case .enclosed(let notation, _):
            switch notation {
            case .upDiagonalStrike: return border(allHidden + ["strikeBLTR"])
            case .downDiagonalStrike: return border(allHidden + ["strikeTLBR"])
            case .crossStrike: return border(allHidden + ["strikeBLTR", "strikeTLBR"])
            case .horizontalStrike: return border(allHidden + ["strikeH"])
            case .actuarial:
                approximate(id, "box.angl", "\\angl is drawn as a box with two rules.")
                return border(["hideBot", "hideLeft"])
            case .phasorAngle:
                approximate(id, "box.phase", "\\phase is drawn as an angle sign and an underline.")
                return [.run("\u{2220}", upright(p)), .object("<m:bar><m:barPr>" + OMMLXML.property("pos", "bot")
                    + OMMLXML.controlProperties(p) + "</m:barPr>" + Self.argument("e", body, p) + "</m:bar>")]
            }
        case .raised:
            approximate(id, "box.raise", "\\raisebox is not exported; the content stays on the baseline.")
            return body
        case .verticallyCentered:
            approximate(id, "box.vcenter", "\\vcenter is not exported; the content stays on the baseline.")
            return body
        case .shadowed:
            approximate(id, "box.pmb", "\\pmb is drawn in bold.")
            return body.map { item in
                guard case .run(let text, var properties) = item, !properties.normalText else { return item }
                properties.style = "b"
                return .run(text, properties)
            }
        case .reflected:
            approximate(id, "box.reflect", "\\reflectbox is not exported; the content is not mirrored.")
            return body
        }
    }

    // MARK: Decorations

    func accentObject(_ character: String, _ base: [OMMLItem], _ p: OMMLRunProperties) -> String {
        "<m:acc><m:accPr>" + OMMLXML.property("chr", character) + OMMLXML.controlProperties(p) + "</m:accPr>"
            + Self.argument("e", base, p) + "</m:acc>"
    }

    func groupCharacter(_ character: String, above: Bool, _ base: [OMMLItem], _ p: OMMLRunProperties) -> String {
        "<m:groupChr><m:groupChrPr>" + OMMLXML.property("chr", character) + OMMLXML.property("pos", above ? "top" : "bot")
            + OMMLXML.property("vertJc", above ? "bot" : "top") + OMMLXML.controlProperties(p) + "</m:groupChrPr>"
            + Self.argument("e", base, p) + "</m:groupChr>"
    }

    func emitDecoration(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, _ p: OMMLRunProperties) -> [OMMLItem] {
        guard let decoration = node.decorationIntent else { return [] }
        let body = emit(children(id).first ?? id, style, p)
        let accents: [DecorationKind: String] = [
            .acute: "\u{0301}", .grave: "\u{0300}", .ddot: "\u{0308}", .tilde: "\u{0303}", .bar: "\u{0304}",
            .breve: "\u{0306}", .check: "\u{030C}", .hat: "\u{0302}", .vec: "\u{20D7}", .dot: "\u{0307}",
            .mathring: "\u{030A}", .doubleAcute: "\u{030B}", .widehat: "\u{0302}", .widetilde: "\u{0303}", .widecheck: "\u{030C}",
        ]
        if let accent = accents[decoration.kind] { return [.object(accentObject(accent, body, p))] }
        switch decoration.kind {
        case .overline, .underline:
            return [.object("<m:bar><m:barPr>" + OMMLXML.property("pos", decoration.kind == .overline ? "top" : "bot")
                            + OMMLXML.controlProperties(p) + "</m:barPr>" + Self.argument("e", body, p) + "</m:bar>")]
        case .overbrace: return [.object(groupCharacter("\u{23DE}", above: true, body, p))]
        case .underbrace: return [.object(groupCharacter("\u{23DF}", above: false, body, p))]
        case .overbracket: return [.object(groupCharacter("\u{23B4}", above: true, body, p))]
        case .underbracket: return [.object(groupCharacter("\u{23B5}", above: false, body, p))]
        case .overrightarrow: return [.object(groupCharacter("\u{2192}", above: true, body, p))]
        case .overleftarrow: return [.object(groupCharacter("\u{2190}", above: true, body, p))]
        case .overleftrightarrow: return [.object(groupCharacter("\u{2194}", above: true, body, p))]
        case .Overrightarrow: return [.object(groupCharacter("\u{21D2}", above: true, body, p))]
        case .overrightharpoon: return [.object(groupCharacter("\u{21C0}", above: true, body, p))]
        case .overleftharpoon: return [.object(groupCharacter("\u{21BC}", above: true, body, p))]
        case .underrightarrow: return [.object(groupCharacter("\u{2192}", above: false, body, p))]
        case .underleftarrow: return [.object(groupCharacter("\u{2190}", above: false, body, p))]
        case .underleftrightarrow: return [.object(groupCharacter("\u{2194}", above: false, body, p))]
        case .overgroup:
            approximate(id, "decoration.group", "\\overgroup is drawn with the top tortoise shell bracket.")
            return [.object(groupCharacter("\u{23E0}", above: true, body, p))]
        case .undergroup:
            approximate(id, "decoration.group", "\\undergroup is drawn with the bottom tortoise shell bracket.")
            return [.object(groupCharacter("\u{23E1}", above: false, body, p))]
        case .overlinesegment:
            approximate(id, "decoration.segment", "\\overlinesegment is drawn as a double arrow.")
            return [.object(groupCharacter("\u{2194}", above: true, body, p))]
        case .underlinesegment:
            approximate(id, "decoration.segment", "\\underlinesegment is drawn as a double arrow.")
            return [.object(groupCharacter("\u{2194}", above: false, body, p))]
        case .utilde:
            approximate(id, "decoration.under", "\\utilde is drawn as a tilde below.")
            return [.object(groupCharacter("\u{02DC}", above: false, body, p))]
        default:
            return [.object(accentObject("\u{0302}", body, p))]
        }
    }
}
