import Foundation
import SwiftMathModel

extension TypstExporter {
    // MARK: Idioms

    /// KaTeX's \\dddot and \\ddddot are macros over \\overset with raised dots;
    /// Typst has them as accents. The stacked node's source starts with the macro.
    static let dotAccents = [("\\ddddot", "dot.quad"), ("\\dddot", "dot.triple")]

    // MARK: Text

    /// \text and its relatives: adjacent letters merged into one string,
    /// math inside text as inline math, the style as Typst functions.
    func emitText(_ id: NodeID, _ style: MathStyle) -> String {
        guard let node = nodes[id] else { return "" }
        enum Piece { case text(String), math(String) }
        var pieces: [Piece] = []
        func walk(_ current: NodeID) {
            guard let child = nodes[current] else { return }
            let intent = child.textIntent
            if let leaf = intent?.leafContent { pieces.append(.text(leaf.logicalText)); return }
            if case .mathTransition = intent {
                let inner = Self.nonEmpty(emitRow(children(current), .text))
                pieces.append(.math(style == .display ? "inline(" + inner + ")" : inner))
                return
            }
            if case .accent(let command, _, _) = intent {
                let start = pieces.count
                for item in children(current) { walk(item) }
                if command == .circled, pieces.count == start + 1, case .text(let letter) = pieces[start],
                   let circled = Self.circled(letter) {
                    pieces[start] = .text(circled)
                } else if let combining = command.combiningScalar.flatMap(Unicode.Scalar.init), pieces.count > start,
                   case .text(let last) = pieces[pieces.count - 1] {
                    var composed = last
                    composed.unicodeScalars.append(combining)
                    pieces[pieces.count - 1] = .text(composed.precomposedStringWithCanonicalMapping)
                } else {
                    approximate(current, "text.accent", "This text accent has no combining character; the letter is exported without it.")
                }
                return
            }
            if case .atom = child.kind {
                if child.kern == nil { pieces.append(.text(atomText(child))) }
                return
            }
            if child.kern != nil || child.spaceIntent != nil || child.rule != nil || child.glueIntent != nil {
                pieces.append(.math(emitSpace(current, child, addingEm: 0)))
                return
            }
            if intent?.scopeContent != nil { pieces.append(.math(emitText(current, style))); return }
            if child.boxIntent != nil || child.color != nil || child.mathSize != nil || child.link != nil {
                pieces.append(.math(emit(current, style).text))
                return
            }
            for item in children(current) { walk(item) }
        }
        for item in children(id) { walk(item) }
        var out = ""
        var buffer: String?
        func flush() { if let text = buffer { out += TypstSyntax.string(text); buffer = nil } }
        for piece in pieces {
            switch piece {
            case .text(let text): buffer = (buffer ?? "") + text
            case .math(let math): flush(); out += math
            }
        }
        flush()
        if out.isEmpty { out = "\"\"" }
        if let style = node.textIntent?.scopeContent?.effectiveStyle {
            if style.family == .sans { out = "sans(" + out + ")" }
            if style.family == .monospace { out = "mono(" + out + ")" }
            if style.weight == .bold { out = "bold(" + out + ")" }
            if style.shape == .italic { out = "italic(" + out + ")" }
        }
        return out
    }

    /// \\textcircled over one letter or digit: Unicode's circled characters.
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

    // MARK: Fences and matrices

    static let matrixDelimiters: [TableEnvironment: String] = [
        .pmatrix: "\"(\"", .bmatrix: "\"[\"", .Bmatrix: "\"{\"", .vmatrix: "\"|\"", .Vmatrix: "bar.double",
        .pmatrixStar: "\"(\"", .bmatrixStar: "\"[\"", .BmatrixStar: "\"{\"", .vmatrixStar: "\"|\"", .VmatrixStar: "bar.double",
    ]

    func emitFence(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> TypstPiece {
        guard let fence = node.fenceIntent else { return .empty }
        if let body = nodes[fence.body], case .table(_, let intent) = body.kind {
            if let delimiter = Self.matrixDelimiters[intent.environment] {
                return TypstPiece(emitTable(fence.body, body, style, delimiter: delimiter))
            }
            switch intent.environment {
            case .cases, .dcases: return TypstPiece(emitTable(fence.body, body, style, cases: true))
            case .rcases, .drcases: return TypstPiece(emitTable(fence.body, body, style, cases: true, reverse: true))
            default: break
            }
        }
        let left = nodes[fence.left].map(delimiterGlyph) ?? ""
        let right = nodes[fence.right].map(delimiterGlyph) ?? ""
        let body = emit(fence.body, style).text
        if left.isEmpty && right.isEmpty {
            return TypstPiece("lr(" + Self.nonEmpty(body) + ")")
        }
        return TypstPiece("lr(" + TypstSyntax.join([left.isEmpty ? "zws" : left, body, right.isEmpty ? "zws" : right]) + ")")
    }

    // MARK: Operators

    func emitLargeOperator(_ node: NotationNode) -> TypstPiece {
        guard case .largeOperator(_, let text, let limits) = node.kind else { return .empty }
        if text.unicodeScalars.count == 1 {
            let escaped = TypstSyntax.escape(text)
            return TypstPiece(TypstClass.of(text) == .large ? escaped : "class(\"large\", " + escaped + ")", .large)
        }
        if Self.typstOperatorNames.contains(text) && !Self.typstLimitNames.contains(text) || Self.typstLimitNames.contains(text) && limits != .never {
            return TypstPiece(text, .large)
        }
        return TypstPiece("op(" + TypstSyntax.string(text) + ")", .large)
    }

    /// \operatorname and the named operators KaTeX builds from letters.
    func emitOperatorName(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> TypstPiece {
        let definition = node.operatorIntent?.definition
        if definition?.kind == .mathopBody {
            // \\mathop keeps its content as math: italic letters stay italic.
            return TypstPiece("class(\"large\", " + Self.nonEmpty(emitRow(children(id), style)) + ")", .large)
        }
        var texts: [String] = []
        var plain = true
        func walk(_ current: NodeID) {
            guard let child = nodes[current] else { return }
            switch child.kind {
            case .atom(_, let role, let atomClass, _):
                if let name = child.operatorNameAtom { texts.append(name.normalizedText) }
                else if role == .identifier || role == .number || atomClass == .ordinary { texts.append(atomText(child)) }
                else { plain = false }
            case .row, .group:
                if child.kern != nil || child.spaceIntent != nil || child.glueIntent != nil {
                    texts.append(child.glueIntent == .thin || child.spaceIntent == .thinMu ? "\u{2009}" : " ")
                } else {
                    for item in children(current) { walk(item) }
                }
            default: plain = false
            }
        }
        for item in children(id) { walk(item) }
        // Typst's op takes limits in display style only; other placements are written at the scripts.
        let limits = node.operatorIntent?.usesLimits(in: .display) ?? false
        let argument = limits ? ", limits: #true" : ""
        if plain {
            let name = texts.joined()
            if Self.typstOperatorNames.contains(name) && Self.typstLimitNames.contains(name) == limits { return TypstPiece(name, .large) }
            return TypstPiece("op(" + TypstSyntax.string(name) + argument + ")", .large)
        }
        return TypstPiece("op(upright(" + Self.nonEmpty(emitRow(children(id), style)) + ")" + argument + ")", .large)
    }

    /// Typst's named operators that take limits in display style.
    static let typstLimitNames: Set<String> = ["det", "gcd", "lcm", "inf", "lim", "liminf", "limsup", "max", "min", "Pr", "sup"]

    // MARK: Fonts

    func emitFont(_ id: NodeID, _ node: NotationNode, _ scope: MathAlphabet, _ style: MathStyle) -> TypstPiece {
        let alphabets: [MathAlphabet: (function: String, face: String)] = [
            .calligraphic: ("cal", "Caligraphic"), .script: ("scr", "Script"), .doubleStruck: ("bb", "AMS"), .fraktur: ("frak", "Fraktur"),
        ]
        if let alphabet = alphabets[scope] {
            // KaTeX draws only the letters its font has in the alphabet's face;
            // \mathcal{Ab1} keeps b italic and 1 upright. Split into runs.
            var atoms: [NodeID] = []
            func flatten(_ current: NodeID) -> Bool {
                guard let child = nodes[current] else { return false }
                switch child.kind {
                case .atom where child.delimiterIntent == nil: atoms.append(current); return true
                case .row, .group:
                    guard current == id || (isPlain(child) && child.fontScope == nil) else { return false }
                    return children(current).allSatisfy(flatten)
                default: return false
                }
            }
            if flatten(id) {
                var runs: [(inside: Bool, ids: [NodeID])] = []
                for atom in atoms {
                    let face = nodes[atom]?.fontRecipe?.physicalFace.rawValue
                    let inside = face.map { $0.contains(alphabet.face) } ?? true
                    if let last = runs.last, last.inside == inside { runs[runs.count - 1].ids.append(atom) } else { runs.append((inside, [atom])) }
                }
                let parts = runs.map { run -> String in
                    let body = emitRow(run.ids, style)
                    return run.inside ? alphabet.function + "(" + Self.nonEmpty(body) + ")" : body
                }
                return TypstPiece(TypstSyntax.join(parts))
            }
        }
        let body: TypstPiece
        if case .row(let items) = node.kind { body = TypstPiece(emitRow(items, style)) } else { body = emit(children(id).first ?? id, style) }
        let text = Self.nonEmpty(body.text)
        switch scope {
        case .roman: return TypstPiece("upright(" + text + ")", body.typstClass)
        case .textItalic: return TypstPiece("italic(" + text + ")", body.typstClass)
        case .bold: return TypstPiece("upright(bold(" + text + "))", body.typstClass)
        case .normal: return body
        case .sansItalic: return TypstPiece("italic(sans(" + text + "))", body.typstClass)
        case .doubleStruck: return TypstPiece("bb(" + text + ")", body.typstClass)
        case .calligraphic: return TypstPiece("cal(" + text + ")", body.typstClass)
        case .fraktur: return TypstPiece("frak(" + text + ")", body.typstClass)
        case .script: return TypstPiece("scr(" + text + ")", body.typstClass)
        case .sans: return TypstPiece("upright(sans(" + text + "))", body.typstClass)
        case .typewriter: return TypstPiece("mono(" + text + ")", body.typstClass)
        case .boldSymbol: return TypstPiece("bold(" + text + ")", body.typstClass)
        }
    }

    // MARK: Boxes

    func emitBox(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> TypstPiece {
        guard let box = node.boxIntent else { return .empty }
        let piece = emitBody(id, node, style)
        let body = Self.nonEmpty(piece.text)
        let equation = Self.nestedEquation(body, style)
        switch box {
        case .phantom: return TypstPiece("#hide(" + equation + ")")
        case .horizontalPhantom:
            return TypstPiece("#box(height: 0pt, hide(" + equation + "))")
        case .verticalPhantom:
            approximate(id, "box.vphantom", "\\vphantom is drawn as a zero-width box.")
            return TypstPiece("#box(width: 0pt, hide(" + equation + "))")
        case .smash:
            approximate(id, "box.smash", "Typst cannot hide a box's height; \\smash is dropped.")
            return piece
        case .lap(let alignment):
            let before: String, after: String
            switch alignment {
            case .left: before = "h(-w) + "; after = ""
            case .right: before = ""; after = " + h(-w)"
            case .center: before = "h(-w / 2) + "; after = " + h(-w / 2)"
            }
            return TypstPiece("#context { let b = " + equation + "; let w = measure(b).width; " + before + "b" + after + " }")
        case .framed(let background, let ruled, let border):
            // KaTeX's \\fboxsep is 0.3em and \\fboxrule 0.04em; the text edges make the box hug the ink as KaTeX's does.
            var arguments: [String] = []
            if ruled {
                if let paint = border?.paint { arguments.append("stroke: 0.04em + " + TypstSyntax.color(paint)) }
                else { arguments.append("stroke: 0.04em") }
            }
            if let paint = background?.paint { arguments.append("fill: " + TypstSyntax.color(paint)) }
            arguments.append("inset: 0.3em")
            arguments.append("text(top-edge: \"bounds\", bottom-edge: \"bounds\", " + equation + ")")
            return TypstPiece("#box(" + arguments.joined(separator: ", ") + ")")
        case .enclosed(let notation, _):
            switch notation {
            case .upDiagonalStrike: return TypstPiece("cancel(" + body + ")")
            case .downDiagonalStrike: return TypstPiece("cancel(" + body + ", inverted: #true)")
            case .crossStrike: return TypstPiece("cancel(" + body + ", cross: #true)")
            case .horizontalStrike:
                approximate(id, "box.sout", "\\sout is drawn with Typst's strike.")
                return TypstPiece("#strike(" + equation + ")")
            case .actuarial:
                approximate(id, "box.angl", "\\angl is drawn as a box with two rules.")
                return TypstPiece("#box(stroke: (top: 0.04em, right: 0.04em), inset: (top: 0.1em, right: 0.1em), " + equation + ")")
            case .phasorAngle:
                approximate(id, "box.phase", "\\phase is drawn as an angle sign and an underline.")
                return TypstPiece("\\u{2220}" + "underline(" + body + ")")
            }
        case .raised(let length):
            let (value, unit) = TypstSyntax.length(length)
            return TypstPiece("#box(baseline: " + TypstSyntax.number(-value) + unit + ", " + equation + ")")
        case .verticallyCentered:
            approximate(id, "box.vcenter", "\\vcenter is drawn as a shifted box.")
            return TypstPiece("#box(baseline: 50% - 0.25em, " + equation + ")")
        case .shadowed:
            approximate(id, "box.pmb", "\\pmb is drawn in bold.")
            return TypstPiece("bold(" + body + ")")
        case .reflected:
            return TypstPiece("#scale(x: -100%, reflow: true, " + equation + ")")
        }
    }

    // MARK: Decorations

    func emitDecoration(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> TypstPiece {
        guard let decoration = node.decorationIntent else { return .empty }
        let body = Self.nonEmpty(emit(children(id).first ?? id, style).text)
        switch decoration.kind {
        case .overline, .underline, .overbrace, .underbrace, .overbracket, .underbracket:
            return TypstPiece(decoration.kind.rawValue + "(" + body + ")")
        case .overgroup:
            approximate(id, "decoration.group", "\\overgroup is drawn with Typst's overshell.")
            return TypstPiece("overshell(" + body + ")")
        case .undergroup:
            approximate(id, "decoration.group", "\\undergroup is drawn with Typst's undershell.")
            return TypstPiece("undershell(" + body + ")")
        case .overlinesegment:
            approximate(id, "decoration.segment", "\\overlinesegment is drawn as a double arrow.")
            return TypstPiece("accent(" + body + ", arrow.l.r)")
        case .underlinesegment:
            approximate(id, "decoration.segment", "\\underlinesegment is drawn as a combining double arrow.")
            return TypstPiece("accent(" + body + ", \\u{034D})")
        case .underleftarrow, .underrightarrow, .underleftrightarrow, .utilde:
            let marks: [DecorationKind: String] = [.underleftarrow: "\\u{20EE}", .underrightarrow: "\\u{20EF}",
                                                   .underleftrightarrow: "\\u{034D}", .utilde: "\\u{0330}"]
            approximate(id, "decoration.under", "Typst stretches accents below less than KaTeX.")
            return TypstPiece("accent(" + body + ", " + (marks[decoration.kind] ?? "") + ")")
        case .widehat: return TypstPiece("hat(" + body + ")")
        case .widetilde: return TypstPiece("tilde(" + body + ")")
        case .widecheck: return TypstPiece("caron(" + body + ")")
        case .overrightarrow: return TypstPiece("arrow(" + body + ")")
        case .overleftarrow: return TypstPiece("accent(" + body + ", arrow.l)")
        case .overleftrightarrow: return TypstPiece("accent(" + body + ", arrow.l.r)")
        case .overrightharpoon: return TypstPiece("accent(" + body + ", harpoon)")
        case .overleftharpoon: return TypstPiece("accent(" + body + ", harpoon.lt)")
        case .Overrightarrow: return TypstPiece("accent(" + body + ", \\u{21D2})")
        case .acute, .grave, .ddot, .tilde, .bar, .breve, .check, .hat, .vec, .dot, .mathring, .doubleAcute:
            // KaTeX takes the fixed accent glyph; Typst would stretch it over the base.
            let accent: [DecorationKind: String] = [.acute: "acute", .grave: "grave", .ddot: "dot.double", .tilde: "tilde",
                .bar: "macron", .breve: "breve", .check: "caron", .hat: "hat", .vec: "arrow", .dot: "dot", .mathring: "circle",
                .doubleAcute: "acute.double"]
            let name = accent[decoration.kind] ?? "hat"
            if name.contains(".") { return TypstPiece("accent(" + body + ", " + name + ", size: #0%)") }
            return TypstPiece(name + "(" + body + ", size: #0%)")
        }
    }

    // MARK: Fractions

    func emitFraction(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> String {
        guard case .fraction(let numerator, let denominator, let legacy, let bar) = node.kind else { return "" }
        let intent = node.generalizedFractionIntent
        var explicit: MathStyle?
        switch intent?.style {
        case .display?: explicit = .display
        case .text?: explicit = .text
        case .script?: explicit = .script
        case .scriptScript?: explicit = .scriptScript
        case .inherited?: explicit = nil
        case nil: explicit = legacy == .display ? .display : legacy == .text ? .text : nil
        }
        let effective = explicit ?? style
        let top = Self.nonEmpty(emit(numerator, Self.fractionStyle(effective)).text)
        let bottom = Self.nonEmpty(emit(denominator, Self.fractionStyle(effective)).text)
        var left = intent?.leftDelimiterID.flatMap { OperatorDelimiterContract.delimiterDefinition(id: $0)?.logicalText }
        var right = intent?.rightDelimiterID.flatMap { OperatorDelimiterContract.delimiterDefinition(id: $0)?.logicalText }
        if left == "." { left = nil }
        if right == "." { right = nil }
        var out: String
        if intent?.command == .cfrac {
            approximate(id, "fraction.continued", "\\cfrac is drawn as a fraction of display-style parts.")
            out = "frac(display(" + top + "), display(" + bottom + "))"
        } else if bar {
            if case .explicit? = intent?.thickness {
                approximate(id, "fraction.thickness", "Typst draws every fraction bar in the font's thickness.")
            }
            out = "frac(" + top + ", " + bottom + ")"
        } else if left == "(" && right == ")" {
            out = "binom(" + top + ", " + bottom + ")"
            left = nil; right = nil
        } else {
            approximate(id, "fraction.atop", "A fraction without a bar is drawn as a two-row matrix.")
            out = "mat(delim: #none, row-gap: #0.3em, " + top + "; " + bottom + ")"
        }
        if left != nil || right != nil {
            approximate(id, "fraction.delimiters", "The fraction's delimiters are drawn as stretched fences.")
            out = "lr(" + TypstSyntax.join([left.map(TypstSyntax.escape) ?? "zws", out, right.map(TypstSyntax.escape) ?? "zws"]) + ")"
        }
        if let explicit, explicit != style { out = Self.styled(out, explicit) }
        return out
    }
}
