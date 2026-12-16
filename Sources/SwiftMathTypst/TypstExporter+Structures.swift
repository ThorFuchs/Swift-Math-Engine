import Foundation
import SwiftMathModel

extension TypstExporter {
    // MARK: Scripts

    func emitScripts(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> TypstPiece {
        guard case .scripts(let base, let lower, let upper, let placement) = node.kind else { return .empty }
        let scriptStyle = Self.scriptStyle(style)
        func script(_ id: NodeID?) -> String? { id.map { Self.nonEmpty(emit($0, scriptStyle).text) } }

        if let arrow = node.arrow { return emitArrow(id, arrow, lower: script(lower), upper: script(upper)) }
        if node.stacked != nil, let text = sourceText(id)?.trimmingCharacters(in: .whitespaces),
           let accent = Self.dotAccents.first(where: { text.hasPrefix($0.0) })?.1 {
            return TypstPiece("accent(" + Self.nonEmpty(emit(base, style).text) + ", " + accent + ")")
        }
        guard let baseNode = nodes[base] else { return .empty }
        if let decoration = baseNode.decorationIntent, [.overbrace, .underbrace, .overbracket, .underbracket].contains(decoration.kind) {
            // A brace's label is its script on the brace's side.
            let over = decoration.kind.placement == .above
            let body = Self.nonEmpty(emit(children(base).first ?? base, style).text)
            let label = over ? upper : lower
            let other = over ? lower : upper
            var out = decoration.kind.rawValue + "(" + body + (label.map { ", " + Self.nonEmpty(emit($0, scriptStyle).text) } ?? "") + ")"
            if let other { out += (over ? "_(" : "^(") + Self.nonEmpty(emit(other, scriptStyle).text) + ")" }
            return TypstPiece(out)
        }

        let basePiece = emit(base, style)
        var b = Self.nonEmpty(basePiece.text)
        var cls = basePiece.typstClass

        // Primes are written as ' so that Typst places them like f'.
        var primes: String?
        if let upper, let marks = flatText(upper), !marks.isEmpty,
           marks.unicodeScalars.allSatisfy({ ["\u{2032}", "\u{2033}", "\u{2034}", "\u{2057}"].contains($0) }) {
            primes = String(repeating: "'", count: marks.unicodeScalars.reduce(0) { total, scalar in
                total + (scalar == "\u{2032}" ? 1 : scalar == "\u{2033}" ? 2 : scalar == "\u{2034}" ? 3 : 4)
            })
        }

        // Where KaTeX puts the scripts, and where Typst would.
        let wanted: LimitsPolicy
        switch placement {
        case .limits: wanted = .always
        case .side: wanted = .never
        case .operatorDefault:
            if let intent = baseNode.operatorIntent, intent.definition != nil {
                wanted = intent.usesLimits(in: .text) ? .always : intent.usesLimits(in: .display) ? .display : .never
            } else if case .largeOperator(_, _, let limits) = baseNode.kind { wanted = limits }
            else { wanted = .never }
        }
        var typstDefault = LimitsPolicy.never
        if case .largeOperator(_, let text, _) = baseNode.kind {
            if text.unicodeScalars.count == 1, let scalar = text.unicodeScalars.first {
                let integral = (0x222B...0x2233).contains(scalar.value) || (0x2A0B...0x2A1C).contains(scalar.value)
                typstDefault = integral ? .never : TypstClass.of(scalar) == .large ? .display : .never
            } else if Self.typstLimitNames.contains(text) {
                typstDefault = .display
            }
        } else if let intent = baseNode.operatorIntent, intent.usesLimits(in: .display) || intent.definition?.kind == .mathopBody {
            typstDefault = .display
        } else if case .atom = baseNode.kind, baseNode.atomClassOverride == nil, TypstClass.of(atomText(baseNode)) == .relation {
            typstDefault = .always
        }
        func placed(_ text: String) -> String {
            guard wanted != typstDefault else { return text }
            switch wanted {
            case .always: return "limits(" + text + ")"
            case .never: return "scripts(" + text + ")"
            case .display: return "limits(" + text + ", inline: #false)"
            }
        }
        let stackedClass = node.stacked != nil ? (node.atomClassOverride ?? .relation).typst : nil
        if !TypstSyntax.isSingleItem(b) {
            var arguments: [String] = []
            if let lower = script(lower) { arguments.append("b: " + lower) }
            if let primes { arguments.append("t: " + primes) } else if let upper = script(upper) { arguments.append("t: " + upper) }
            b = placed("attach(" + b + (arguments.isEmpty ? "" : ", " + arguments.joined(separator: ", ")) + ")")
            if let stackedClass { return TypstPiece("class(\"" + stackedClass.name + "\", " + b + ")", stackedClass) }
            return TypstPiece(b, cls)
        }
        b = placed(b)
        if let lower = script(lower) { b += "_(" + lower + ")" }
        if let primes { b += primes } else if let upper = script(upper) { b += "^(" + upper + ")" }
        if let stackedClass {
            b = "class(\"" + stackedClass.name + "\", " + b + ")"
            cls = stackedClass
        }
        return TypstPiece(b, cls)
    }

    /// The characters of a node made only of atoms, rows and groups.
    func flatText(_ id: NodeID) -> String? {
        guard let node = nodes[id] else { return nil }
        switch node.kind {
        case .atom: return atomText(node)
        case .row, .group:
            guard isPlain(node) || node.textIntent != nil else { return nil }
            var out = ""
            for child in children(id) {
                guard let text = flatText(child) else { return nil }
                out += text
            }
            return out
        default: return nil
        }
    }

    /// \xrightarrow and its relatives: a stretched arrow with its labels.
    private func emitArrow(_ id: NodeID, _ arrow: ExtensibleArrow, lower: String?, upper: String?) -> TypstPiece {
        let glyph = TypstSyntax.escape(arrow.mathMLOperator)
        if arrow.isDiagram {
            approximate(id, "cd.arrow", "Commutative-diagram arrows are drawn in a matrix.")
        }
        if arrow.isVertical {
            var parts: [String] = []
            if let lower { parts.append("script(" + lower + ", cramped: #false)") }
            parts.append("stretch(" + glyph + ", size: #1.8em)")
            if let upper { parts.append("script(" + upper + ", cramped: #false)") }
            return TypstPiece(parts.joined(separator: " "))
        }
        var out = "stretch(" + glyph + ", size: #(100% + 0.8em))"
        if let upper { out += "^(" + upper + ")" }
        if let lower { out += "_(" + lower + ")" }
        return TypstPiece("class(\"relation\", " + out + ")", .relation)
    }

    // MARK: Tables

    func emitTable(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, delimiter: String? = nil,
                   cases: Bool = false, reverse: Bool = false) -> String {
        guard case .table(let allRows, let intent) = node.kind else { return "" }
        let environment = intent.environment
        let rows = intent.body(allRows)
        // One column of script-size rows stacks with Typst line breaks, unless
        // it sits in a matrix cell, which ignores them; every other table is a
        // matrix whose cells are matrix cells.
        let small = environment == .subarray || (environment == .smallmatrix && (style == .script || style == .scriptScript))
        let breaks = !cases && small && intent.columnAlignments.count <= 1 && (rows.count <= 1 || matrixCellDepth == 0)
        if !breaks { matrixCellDepth += 1 }
        defer { if !breaks { matrixCellDepth -= 1 } }
        if let labels = intent.labels(allRows) { recordLabels(id, labels) }
        let cellStyle = intent.cellStyle
        func cell(_ id: NodeID) -> String { emit(id, cellStyle).text }
        // Typst sets matrix and cases cells in the denominator style of the
        // surrounding math: smaller in inline math, and cramped. KaTeX's cells
        // have their own uncramped style.
        func boxed(_ id: NodeID) -> String {
            let text = Self.nonEmpty(cell(id))
            switch cellStyle {
            case .display: return "display(" + text + ")"
            case .script, .scriptScript: return Self.styled(text, cellStyle)
            case .text:
                let needs = style != .display || text.contains("^") || text.contains("'") || text.contains("attach(")
                return needs ? "inline(" + text + ")" : text
            }
        }
        if let distances = intent.authoring?.rowDistances, !distances.isEmpty {
            approximate(id, "table.rowDistance", "Extra space after a row (\\\\[…]) is not exported.")
        }

        switch environment {
        case .equation, .equationStar, .tagged:
            return rows.first?.first.map(cell) ?? ""
        case .cd:
            approximate(id, "cd", "Commutative diagrams are drawn as a matrix.")
            return "mat(delim: #none, column-gap: #0.5em, "
                + rows.map { $0.map { Self.nonEmpty(cell($0)) }.joined(separator: ", ") }.joined(separator: "; ") + ")"
        default: break
        }

        let isAlign = [.aligned, .alignedat, .alignStar, .alignatStar, .split, .align, .alignat].contains(environment)
        let isGather = [.gathered, .gatherStar, .gather].contains(environment)
        if (isAlign || isGather) && isTopLevel(id) {
            // Typst's own multiline equation: & alignment points, \ line breaks.
            let pairs = ![.alignedat, .alignatStar, .alignat].contains(environment)
            let lines = rows.map { row -> String in
                let cells = row.enumerated().map { index, item -> String in
                    let text = cell(item)
                    return isAlign && pairs && index > 0 && index % 2 == 0 ? TypstSyntax.join(["quad", text]) : text
                }
                return cells.joined(separator: isAlign ? " & " : " ")
            }
            return lines.joined(separator: " \\ ")
        }

        if cases {
            // KaTeX's cases: two left-aligned columns a quad apart.
            let lines = rows.map { row -> String in
                let cells = row.map(boxed)
                guard cells.count > 1 else { return cells.first ?? "\"\"" }
                return "& " + cells.enumerated().map { index, text in index == 0 ? text : "& quad " + text }.joined(separator: " &")
            }
            return "cases(" + (reverse ? "reverse: #true, " : "") + "gap: #0.44em, " + lines.joined(separator: ", ") + ")"
        }

        let alignments = intent.columnAlignments
        if breaks {
            let left = alignments.first == .left
            return rows.map { row in (left ? "& " : "") + Self.nonEmpty(row.first.map(cell) ?? "") }.joined(separator: " \\ ")
        }
        if [.aligned, .alignedat, .split, .alignStar, .alignatStar, .align, .alignat, .gathered, .gatherStar, .gather].contains(environment) {
            approximate(id, "table.nestedAlignment", "An alignment inside other math is drawn as a matrix in text style.")
            let joined = rows.map { row in row.map(cell).joined(separator: isAlign ? " & " : " ") }
            return "display(mat(delim: #none, column-gap: #0em, " + joined.map(Self.nonEmpty).joined(separator: "; ") + (rows.count == 1 ? ";" : "") + "))"
        }

        var arguments = ["delim: " + (delimiter ?? "#none")]
        let uniform = Set(alignments).count <= 1
        if uniform, let alignment = alignments.first, alignment != .center { arguments.append("align: #" + alignment.rawValue) }
        if !intent.isSmall { arguments.append("column-gap: #1em") }
        if let stretch = intent.arrayStretch, stretch != 1 {
            arguments.append("row-gap: #" + TypstSyntax.number(max(0, 1.2 * stretch - 1)) + "em")
        }
        if let rules = tableRules(id, intent, rowCount: rows.count) { arguments.append(rules) }
        if intent.isSmall { approximate(id, "table.small", "Small matrices use Typst's script style.") }
        let body = rows.map { row in
            row.enumerated().map { index, item -> String in
                var text = boxed(item)
                if !uniform {
                    switch index < alignments.count ? alignments[index] : .center {
                    case .right: text += " &"
                    case .left: text = "& " + text
                    case .center: break
                    }
                }
                return text
            }.joined(separator: ", ")
        }
        var joined = body.isEmpty ? "\"\"" : body.joined(separator: "; ")
        if rows.count == 1 && (rows.first?.count ?? 0) == 1 { joined += ";" }
        let out = "mat(" + arguments.joined(separator: ", ") + ", " + joined + ")"
        // An array has KaTeX's column padding outside its first and last column.
        if intent.isArray {
            if !(intent.authoring?.horizontalRules.isEmpty ?? true) {
                approximate(id, "table.rulePadding", "Horizontal rules end at the array's cells, not at its outer padding.")
            }
            return "#h(0.5em)" + out + "#h(0.5em)"
        }
        return out
    }

    /// Array rules as `augment`. Typst draws one style for all of them and no rules on the outside.
    private func tableRules(_ id: NodeID, _ intent: TableIntent, rowCount: Int) -> String? {
        guard let authoring = intent.authoring, !authoring.horizontalRules.isEmpty || !authoring.verticalRules.isEmpty else { return nil }
        let columns = intent.columnAlignments.count
        let horizontal = Array(Set(authoring.horizontalRules.map(\.boundary))).sorted()
        let vertical = Array(Set(authoring.verticalRules.map(\.boundary))).sorted()
        if horizontal.count != authoring.horizontalRules.count || vertical.count != authoring.verticalRules.count {
            approximate(id, "table.doubleRule", "Double rules are drawn as single rules.")
        }
        let innerH = horizontal.filter { $0 > 0 && $0 < rowCount }
        let innerV = vertical.filter { $0 > 0 && $0 < columns }
        if innerH.count != horizontal.count || innerV.count != vertical.count {
            approximate(id, "table.outerRule", "Rules on the outside of an array are not exported.")
        }
        var parts: [String] = []
        if !innerH.isEmpty { parts.append("hline: (" + innerH.map(String.init).joined(separator: ", ") + ",)") }
        if !innerV.isEmpty { parts.append("vline: (" + innerV.map(String.init).joined(separator: ", ") + ",)") }
        let styles = Set((authoring.horizontalRules + authoring.verticalRules).map(\.style))
        if styles.contains(.dashed) {
            if styles.count > 1 { approximate(id, "table.mixedRules", "Typst draws all rules of an array in one style.") }
            parts.append("stroke: (dash: \"dashed\")")
        }
        return parts.isEmpty ? nil : "augment: #(" + parts.joined(separator: ", ") + ")"
    }

    /// Whether a table is the whole display formula, so it can use Typst's own lines.
    private func isTopLevel(_ id: NodeID) -> Bool {
        guard mode == .display else { return false }
        var current = root
        while true {
            if current == id { return true }
            guard let node = nodes[current], isPlain(node), node.fontScope == nil else { return false }
            switch node.kind {
            case .row(let items) where items.count == 1: current = items[0]
            case .group(let body): current = body
            case .table(let rows, let intent) where [.tagged, .equation, .equationStar].contains(intent.environment):
                guard let first = rows.first?.first else { return false }
                current = first
            default: return false
            }
        }
    }

    /// Equation numbers: one label goes to the document's tag, more are dropped.
    private func recordLabels(_ id: NodeID, _ labels: [NodeID]) {
        let texts = labels.compactMap(flatText).filter { !$0.isEmpty }
        if texts.count == 1, tag == nil {
            tag = texts[0]
            note(id, "tag", "The equation number is returned as the document's tag; Typst numbers whole equations.")
        } else if texts.count > 1 {
            approximate(id, "tag.lines", "Typst numbers whole equations; the numbers of single lines are dropped.")
        }
    }
}
