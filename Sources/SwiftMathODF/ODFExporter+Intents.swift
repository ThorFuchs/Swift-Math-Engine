import Foundation
import SwiftMathModel

extension ODFExporter {
    /// KaTeX's \dddot and \ddddot are macros over \overset with raised dots.
    static let dotAccents: [(String, ODFAccent?)] = [("\\ddddot", nil), ("\\dddot", .dddot)]

    // MARK: Text

    /// \text and its relatives: text in the text font, with math inside the
    /// text continuing in the formula.
    func emitText(_ id: NodeID, _ style: MathStyle) -> [ODFNode] {
        guard let node = nodes[id] else { return [] }
        var textStyle = ODFTextStyle()
        if let effective = node.textIntent?.scopeContent?.effectiveStyle {
            textStyle.bold = effective.weight == .bold
            textStyle.italic = effective.shape == .italic
            switch effective.family {
            case .sans?: textStyle.family = .sans
            case .monospace?: textStyle.family = .monospace
            case .roman?, nil: textStyle.family = .serif
            }
        }
        var out: [ODFNode] = []
        var pending = ""
        func flush() {
            if !pending.isEmpty { out.append(.text(pending, textStyle)); pending = "" }
        }
        func walk(_ current: NodeID) {
            guard let child = nodes[current] else { return }
            if let paint = child.color?.paint, child.mathSize == nil, child.boxIntent == nil, child.link == nil {
                flush()
                let start = out.count
                walkContent(current, child)
                flush()
                let inner = Array(out[start...])
                out.removeSubrange(start...)
                if !inner.isEmpty { out.append(.color(.items(inner), Self.color(paint))) }
                return
            }
            walkContent(current, child)
        }
        func walkContent(_ current: NodeID, _ child: NotationNode) {
            if child.mathSize != nil || child.link != nil || child.boxIntent != nil {
                flush()
                out += emit(current, style)
                return
            }
            let intent = child.textIntent
            if let leaf = intent?.leafContent { pending += leaf.logicalText; return }
            if case .mathTransition = intent {
                flush()
                out += emitRow(children(current), .text)
                return
            }
            if case .accent(let command, _, _) = intent {
                let start = pending
                pending = ""
                for item in children(current) { walk(item) }
                let letters = pending
                pending = start
                if command == .circled, let circled = Self.circled(letters) {
                    pending += circled
                } else if let combining = command.combiningScalar.flatMap(Unicode.Scalar.init), !letters.isEmpty {
                    var composed = letters
                    composed.unicodeScalars.append(combining)
                    pending += composed.precomposedStringWithCanonicalMapping
                } else {
                    pending += letters
                    approximate(current, "text.accent", "This text accent has no combining character; the letter is exported without it.")
                }
                return
            }
            if case .atom = child.kind {
                if child.kern == nil { pending += atomText(child) }
                return
            }
            if child.kern != nil || child.spaceIntent != nil || child.rule != nil || child.glueIntent != nil {
                flush()
                out += emitSpace(current, child)
                return
            }
            if intent?.scopeContent != nil {
                flush()
                out += emitText(current, style)
                return
            }
            for item in children(current) { walk(item) }
        }
        for item in children(id) { walk(item) }
        flush()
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

    /// A fence; a delimiter LibreOffice cannot grow is written beside the content.
    func fence(_ id: NodeID, _ left: String, _ right: String, _ segments: [ODFNode], separator: String? = nil) -> ODFNode {
        if ODFStarMath.fenceKeyword(left, left: true) == nil || ODFStarMath.fenceKeyword(right, left: false) == nil {
            approximate(id, "delimiter", "LibreOffice cannot grow this delimiter; it keeps its normal size.")
        }
        return .fence(open: ODFDelimiter(character: left), close: ODFDelimiter(character: right), segments,
                      separator: separator.map { ODFDelimiter(character: $0) })
    }

    func emitFence(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> [ODFNode] {
        guard let fenceIntent = node.fenceIntent else { return [] }
        var left = nodes[fenceIntent.left].map(delimiterGlyph) ?? ""
        var right = nodes[fenceIntent.right].map(delimiterGlyph) ?? ""
        if let body = nodes[fenceIntent.body], case .table(_, let intent) = body.kind {
            if let delimiters = Self.matrixDelimiters[intent.environment] { (left, right) = delimiters }
            switch intent.environment {
            case .cases, .dcases: (left, right) = ("{", "")
            case .rcases, .drcases: (left, right) = ("", "}")
            default: break
            }
            return [fence(id, left, right, [.items(emitTable(fenceIntent.body, body, style))])]
        }
        let items = fenceIntent.body == fenceIntent.left ? [] : flattenedRow(fenceIntent.body)
        let middles = items.indices.filter { nodes[items[$0]]?.delimiterIntent?.side == .middle }
        if !middles.isEmpty {
            let glyphs = Set(middles.compactMap { nodes[items[$0]].map(delimiterGlyph) })
            if glyphs.count == 1, let separator = glyphs.first, !separator.isEmpty {
                if separator != "|" {
                    approximate(id, "delimiter.middle", "LibreOffice grows only | between fences; this separator keeps its size.")
                }
                var segments: [ODFNode] = []
                var start = 0
                for index in middles + [items.count] {
                    segments.append(.items(emitRow(Array(items[start..<index]), style)))
                    start = index + 1
                }
                return [fence(id, left, right, segments, separator: separator)]
            }
        }
        return [fence(id, left, right, [.items(emit(fenceIntent.body, style))])]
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
    /// holds the mathematical alphanumeric characters of the alphabet.
    func emitFont(_ id: NodeID, _ node: NotationNode, _ scope: MathAlphabet, _ style: MathStyle) -> [ODFNode] {
        let body = emitBody(id, node, style)
        if scope == .boldSymbol || scope == .bold {
            return body.map { Self.embolden($0, italic: scope == .boldSymbol) }
        }
        if scope == .typewriter || scope == .sans || scope == .sansItalic {
            let mapped = body.contains { item in
                if case .identifier(let text, _) = item { return ODFMathML.isMathAlphanumeric(text) }
                return false
            }
            if !mapped { approximate(id, "font", "This alphabet has no mathematical characters here; the letters keep their font.") }
        }
        return body
    }

    /// An identifier made bold, as \boldsymbol and \mathbf do for letters
    /// without a bold mathematical character.
    static func embolden(_ node: ODFNode, italic: Bool) -> ODFNode {
        switch node {
        case .identifier(let text, let variant):
            if ODFMathML.isMathAlphanumeric(text) { return node }
            let upright = variant == .upright || variant == .bold
            return .identifier(text, italic && !upright ? .boldItalic : .bold)
        case .row(let items): return .row(items.map { embolden($0, italic: italic) })
        default: return node
        }
    }

    // MARK: Boxes

    func emitBox(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> [ODFNode] {
        guard let box = node.boxIntent else { return [] }
        let body = ODFNode.items(emitBody(id, node, style))
        switch box {
        case .phantom: return [.phantom(body)]
        case .horizontalPhantom:
            approximate(id, "box.hphantom", "LibreOffice's phantom keeps the content's height and depth.")
            return [.phantom(body)]
        case .verticalPhantom:
            approximate(id, "box.vphantom", "LibreOffice has no zero-width phantom; it is left out.")
            return []
        case .smash:
            approximate(id, "box.smash", "LibreOffice cannot remove a box's height or depth; the content keeps them.")
            return [body]
        case .lap:
            approximate(id, "box.lap", "LibreOffice has no zero-width boxes; the content takes its own width.")
            return [body]
        case .framed(let background, let ruled, _):
            var result = body
            if let paint = background?.paint {
                approximate(id, "box.background", "LibreOffice has no background colors; MathML keeps it.")
                result = .background(result, Self.color(paint))
            }
            if ruled {
                approximate(id, "box.frame", "LibreOffice has no frames; MathML keeps it.")
                result = .enclose(result, ["box"])
            }
            return [result]
        case .enclosed(let notation, _):
            switch notation {
            case .horizontalStrike: return [.accent(body, .strike)]
            case .upDiagonalStrike:
                approximate(id, "box.strike", "LibreOffice strikes horizontally only; MathML keeps the diagonal.")
                return [.enclose(body, ["updiagonalstrike"])]
            case .downDiagonalStrike:
                approximate(id, "box.strike", "LibreOffice strikes horizontally only; MathML keeps the diagonal.")
                return [.enclose(body, ["downdiagonalstrike"])]
            case .crossStrike:
                approximate(id, "box.strike", "LibreOffice strikes horizontally only; MathML keeps the cross.")
                return [.enclose(body, ["updiagonalstrike", "downdiagonalstrike"])]
            case .actuarial:
                approximate(id, "box.angl", "LibreOffice has no \\angl; MathML keeps it.")
                return [.enclose(body, ["actuarial"])]
            case .phasorAngle:
                approximate(id, "box.phase", "\\phase is written as an angle sign before the underlined content.")
                return [.symbol("\u{2220}", .ordinary), .accent(body, .underline)]
            }
        case .raised:
            approximate(id, "box.raise", "\\raisebox is not exported; the content stays on the baseline.")
            return [body]
        case .verticallyCentered:
            approximate(id, "box.vcenter", "\\vcenter is not exported; the content stays on the baseline.")
            return [body]
        case .shadowed:
            approximate(id, "box.pmb", "\\pmb is written in bold.")
            return [Self.embolden(body, italic: true)]
        case .reflected:
            approximate(id, "box.reflect", "\\reflectbox is not exported; the content is not mirrored.")
            return [body]
        }
    }

    // MARK: Decorations

    func emitDecoration(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> [ODFNode] {
        guard let decoration = node.decorationIntent else { return [] }
        let body = ODFNode.items(emit(children(id).first ?? id, style))
        let accents: [DecorationKind: ODFAccent] = [
            .acute: .acute, .grave: .grave, .ddot: .ddot, .tilde: .tilde, .bar: .bar, .breve: .breve, .check: .check,
            .hat: .hat, .vec: .vec, .dot: .dot, .mathring: .ring, .widehat: .widehat, .widetilde: .widetilde,
            .overline: .overline, .underline: .underline, .overrightarrow: .widevec, .overrightharpoon: .wideharpoon,
        ]
        if let accent = accents[decoration.kind] { return [.accent(body, accent)] }
        switch decoration.kind {
        case .overbrace: return [.brace(body, above: true, label: nil)]
        case .underbrace: return [.brace(body, above: false, label: nil)]
        case .widecheck:
            approximate(id, "decoration.widecheck", "LibreOffice has no wide check; the check does not stretch.")
            return [.accent(body, .check)]
        case .doubleAcute:
            approximate(id, "decoration.doubleAcute", "LibreOffice has no double acute; the mark is set above.")
            return [.stacked(body, mark: "\u{02DD}", above: true)]
        case .overbracket, .underbracket, .overgroup, .undergroup:
            approximate(id, "decoration.bracket", "LibreOffice draws this bracket as a brace.")
            return [.brace(body, above: decoration.kind.placement == .above, label: nil)]
        default:
            let marks: [DecorationKind: String] = [
                .overleftarrow: "\u{2190}", .overleftrightarrow: "\u{2194}", .Overrightarrow: "\u{21D2}",
                .overleftharpoon: "\u{21BC}", .underrightarrow: "\u{2192}", .underleftarrow: "\u{2190}",
                .underleftrightarrow: "\u{2194}", .overlinesegment: "\u{2194}", .underlinesegment: "\u{2194}", .utilde: "~",
            ]
            approximate(id, "decoration.arrow", "LibreOffice cannot stretch this mark; it is set above or below the content.")
            return [.stacked(body, mark: marks[decoration.kind] ?? "^", above: decoration.kind.placement == .above)]
        }
    }
}
