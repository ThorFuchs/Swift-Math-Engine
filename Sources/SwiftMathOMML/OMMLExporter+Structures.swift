import Foundation
import SwiftMathModel

extension OMMLExporter {
    // MARK: Fractions

    func emitFraction(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, _ p: OMMLRunProperties) -> [OMMLItem] {
        guard case .fraction(let numerator, let denominator, let legacy, let bar) = node.kind else { return [] }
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
        if let explicit, explicit != style, intent?.command != .cfrac {
            approximate(id, "style", "Office math sizes fractions by their place; \\dfrac and \\tfrac keep the surrounding size.")
        }
        let inner = Self.fractionStyle(effective)
        let top = emit(numerator, intent?.command == .cfrac ? .display : inner, p)
        let bottom = emit(denominator, intent?.command == .cfrac ? .display : inner, p)
        var left = intent?.leftDelimiterID.flatMap { OperatorDelimiterContract.delimiterDefinition(id: $0)?.logicalText }
        var right = intent?.rightDelimiterID.flatMap { OperatorDelimiterContract.delimiterDefinition(id: $0)?.logicalText }
        if left == "." { left = nil }
        if right == "." { right = nil }
        if bar, case .explicit? = intent?.thickness {
            approximate(id, "fraction.thickness", "Office math draws every fraction bar in the font's thickness.")
        }
        var properties = bar ? "" : OMMLXML.property("type", "noBar")
        properties += OMMLXML.controlProperties(p)
        let fraction = "<m:f>" + (properties.isEmpty ? "" : "<m:fPr>" + properties + "</m:fPr>")
            + Self.argument("num", top, p) + Self.argument("den", bottom, p) + "</m:f>"
        if left == nil && right == nil { return [.object(fraction)] }
        return [.object(fence(left ?? "", right ?? "", [[.object(fraction)]], p))]
    }

    /// `m:d` with its delimiters, always growing, around one or more arguments.
    func fence(_ left: String, _ right: String, _ arguments: [[OMMLItem]], _ p: OMMLRunProperties, separator: String? = nil) -> String {
        var properties = OMMLXML.property("begChr", left)
        if let separator { properties += OMMLXML.property("sepChr", separator) }
        properties += OMMLXML.property("endChr", right) + OMMLXML.on("grow") + OMMLXML.controlProperties(p)
        return "<m:d><m:dPr>" + properties + "</m:dPr>" + arguments.map { Self.argument("e", $0, p) }.joined() + "</m:d>"
    }

    // MARK: Scripts

    /// Whether the scripts of a node go above and below in this style.
    func usesLimits(_ node: NotationNode, _ style: MathStyle) -> Bool {
        guard case .scripts(let base, _, _, let placement) = node.kind, let baseNode = nodes[base] else { return false }
        switch placement {
        case .limits: return true
        case .side: return false
        case .operatorDefault:
            if let intent = baseNode.operatorIntent, intent.definition != nil { return intent.usesLimits(in: style) }
            if case .largeOperator(_, _, let limits) = baseNode.kind {
                switch limits {
                case .always: return true
                case .display: return style == .display
                case .never: return false
                }
            }
            return false
        }
    }

    func emitScripts(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, _ p: OMMLRunProperties,
                     operand: [OMMLItem]?) -> [OMMLItem] {
        guard case .scripts(let base, let lower, let upper, _) = node.kind else { return [] }
        let scriptStyle = Self.scriptStyle(style)
        func script(_ id: NodeID?) -> [OMMLItem]? { id.map { emit($0, scriptStyle, p) } }

        if let arrow = node.arrow { return emitArrow(id, arrow, lower: script(lower), upper: script(upper), p) }
        if node.stacked != nil, let text = sourceText(id)?.trimmingCharacters(in: .whitespaces),
           let accent = Self.dotAccents.first(where: { text.hasPrefix($0.0) })?.1 {
            return [.object(accentObject(accent, emit(base, style, p), p))]
        }
        guard let baseNode = nodes[base] else { return [] }
        if let decoration = baseNode.decorationIntent, [.overbrace, .underbrace, .overbracket, .underbracket].contains(decoration.kind) {
            // A brace's label is its script on the brace's side: a limit around the group character.
            let over = decoration.kind.placement == .above
            var out = emitDecoration(base, baseNode, style, p)
            if let label = over ? script(upper) : script(lower) {
                out = [.object(limit(over ? "limUpp" : "limLow", out, label, p))]
            }
            if let other = over ? script(lower) : script(upper) {
                out = [.object(limit(over ? "limLow" : "limUpp", out, other, p))]
            }
            return out
        }
        if case .largeOperator(_, let text, _) = baseNode.kind, text.unicodeScalars.count == 1, node.stacked == nil {
            return [.object(nary(text, lower: script(lower), upper: script(upper), limits: usesLimits(node, style),
                                 operand: operand ?? [], p))]
        }
        let baseItems = emit(base, style, p)
        if usesLimits(node, style) {
            var out = baseItems
            if let upper = script(upper) { out = [.object(limit("limUpp", out, upper, p))] }
            if let lower = script(lower) { out = [.object(limit("limLow", out, lower, p))] }
            return out
        }
        let e = Self.argument("e", baseItems, p)
        let control = OMMLXML.controlProperties(p)
        switch (script(lower), script(upper)) {
        case (let sub?, let sup?):
            return [.object("<m:sSubSup>" + (control.isEmpty ? "" : "<m:sSubSupPr>" + control + "</m:sSubSupPr>") + e
                            + Self.argument("sub", sub, p) + Self.argument("sup", sup, p) + "</m:sSubSup>")]
        case (let sub?, nil):
            return [.object("<m:sSub>" + (control.isEmpty ? "" : "<m:sSubPr>" + control + "</m:sSubPr>") + e
                            + Self.argument("sub", sub, p) + "</m:sSub>")]
        case (nil, let sup?):
            return [.object("<m:sSup>" + (control.isEmpty ? "" : "<m:sSupPr>" + control + "</m:sSupPr>") + e
                            + Self.argument("sup", sup, p) + "</m:sSup>")]
        case (nil, nil):
            return baseItems
        }
    }

    /// An n-ary operator, or a named operator with an operand, from a row.
    func emitScriptsOrOperator(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, _ p: OMMLRunProperties,
                               operand: [OMMLItem]) -> [OMMLItem] {
        if case .scripts = node.kind { return emitScripts(id, node, style, p, operand: operand) }
        if case .largeOperator(_, let text, let limits) = node.kind {
            let lim = limits == .always || limits == .display && style == .display
            return [.object(nary(text, lower: nil, upper: nil, limits: lim, operand: operand, p))]
        }
        return emit(id, style, p) + operand
    }

    /// `m:limUpp` or `m:limLow`.
    func limit(_ name: String, _ base: [OMMLItem], _ limit: [OMMLItem], _ p: OMMLRunProperties) -> String {
        let control = OMMLXML.controlProperties(p)
        return "<m:" + name + ">" + (control.isEmpty ? "" : "<m:" + name + "Pr>" + control + "</m:" + name + "Pr>")
            + Self.argument("e", base, p) + Self.argument("lim", limit, p) + "</m:" + name + ">"
    }

    /// `m:nary` with its limits written explicitly, so that the document's
    /// m:intLim and m:naryLim settings do not change it.
    func nary(_ character: String, lower: [OMMLItem]?, upper: [OMMLItem]?, limits: Bool, operand: [OMMLItem],
              _ p: OMMLRunProperties) -> String {
        var properties = OMMLXML.property("chr", character) + OMMLXML.property("limLoc", limits ? "undOvr" : "subSup")
            + OMMLXML.property("grow", "0")
        if lower == nil { properties += OMMLXML.on("subHide") }
        if upper == nil { properties += OMMLXML.on("supHide") }
        properties += OMMLXML.controlProperties(p)
        return "<m:nary><m:naryPr>" + properties + "</m:naryPr>" + Self.argument("sub", lower ?? [], p)
            + Self.argument("sup", upper ?? [], p) + Self.argument("e", operand, p) + "</m:nary>"
    }

    /// The long form of the arrows that have one, for an arrow without a label above it.
    private static let longArrows = ["→": "⟶", "←": "⟵", "↔": "⟷", "⇒": "⟹", "⇐": "⟸", "⇔": "⟺", "↦": "⟼"]

    /// \xrightarrow and its relatives: a group character that stretches over its labels.
    private func emitArrow(_ id: NodeID, _ arrow: ExtensibleArrow, lower: [OMMLItem]?, upper: [OMMLItem]?,
                           _ p: OMMLRunProperties) -> [OMMLItem] {
        let glyph = arrow.mathMLOperator
        if arrow.isDiagram { approximate(id, "cd.arrow", "Commutative-diagram arrows are drawn in a matrix.") }
        if arrow.isVertical {
            var out: [OMMLItem] = [.run(glyph, upright(p))]
            if let lower { out = [.object("<m:sPre>" + Self.argument("sub", [], p) + Self.argument("sup", lower, p)
                                          + Self.argument("e", out, p) + "</m:sPre>")] }
            if let upper { out = [.object("<m:sSup>" + Self.argument("e", out, p) + Self.argument("sup", upper, p) + "</m:sSup>")] }
            return out
        }
        // An empty label is no label: Word shows it as a placeholder box.
        let lower = lower.flatMap { $0.isEmpty ? nil : $0 }
        guard let upper, !upper.isEmpty else {
            // So is the base of a group character, and the arrow above it is tiny.
            let run = OMMLItem.run(Self.longArrows[glyph] ?? glyph, upright(p))
            return lower.map { [.object(limit("limLow", [run], $0, p))] } ?? [run]
        }
        let control = OMMLXML.controlProperties(p)
        // "bot" keeps the arrow on the line and the label above it. With "top",
        // Word puts the label on the line and hangs the arrow below.
        var out = "<m:groupChr><m:groupChrPr>" + OMMLXML.property("chr", glyph) + OMMLXML.property("pos", "bot")
            + OMMLXML.property("vertJc", "bot") + control + "</m:groupChrPr>" + Self.argument("e", upper, p) + "</m:groupChr>"
        if let lower { out = limit("limLow", [.object(out)], lower, p) }
        return [.object(out)]
    }

    // MARK: Large operators and functions

    func emitLargeOperator(_ id: NodeID, _ node: NotationNode, _ p: OMMLRunProperties) -> [OMMLItem] {
        guard case .largeOperator(_, let text, _) = node.kind else { return [] }
        var q = upright(p)
        if text.unicodeScalars.count > 1 { q.style = "p" }
        return [.run(text, q)]
    }

    /// The name of a named operator (\sin, \lim, \operatorname{…}) as upright runs.
    func operatorName(_ id: NodeID, _ style: MathStyle, _ p: OMMLRunProperties) -> [OMMLItem] {
        guard let node = nodes[id] else { return [] }
        var q = upright(p)
        q.style = "p"
        if case .largeOperator(_, let text, _) = node.kind { return [.run(text, q)] }
        if node.operatorIntent?.definition?.kind == .mathopBody { return emitRow(children(id), style, p) }
        var items: [OMMLItem] = []
        var plain = true
        func walk(_ current: NodeID) {
            guard let child = nodes[current] else { return }
            switch child.kind {
            case .atom(_, let role, let atomClass, _):
                if let name = child.operatorNameAtom { items.append(.run(name.normalizedText, q)) }
                else if role == .identifier || role == .number || atomClass == .ordinary { items.append(.run(atomText(child), q)) }
                else { plain = false }
            case .row, .group:
                if child.kern != nil || child.spaceIntent != nil || child.glueIntent != nil {
                    items.append(.run(child.glueIntent == .thin || child.spaceIntent == .thinMu ? "\u{2009}" : " ", q))
                } else {
                    for item in children(current) { walk(item) }
                }
            default: plain = false
            }
        }
        for item in children(id) { walk(item) }
        return plain ? items : emitRow(children(id), style, q)
    }

    /// \operatorname and other named operators that are rows.
    func emitOperatorName(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, _ p: OMMLRunProperties) -> [OMMLItem] {
        operatorName(id, style, p)
    }

    /// A named operator with its operand: `m:func`, with the limits of
    /// \lim and \max as `m:limLow`/`m:limUpp` around the name.
    func emitFunction(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, _ p: OMMLRunProperties,
                      operand: [OMMLItem]) -> [OMMLItem] {
        var name: [OMMLItem]
        if case .scripts(let base, let lower, let upper, _) = node.kind {
            let scriptStyle = Self.scriptStyle(style)
            let baseName = operatorName(base, style, p)
            if usesLimits(node, style) {
                name = baseName
                if let upper { name = [.object(limit("limUpp", name, emit(upper, scriptStyle, p), p))] }
                if let lower { name = [.object(limit("limLow", name, emit(lower, scriptStyle, p), p))] }
            } else {
                name = emitScripts(id, node, style, p, operand: nil)
            }
        } else {
            name = operatorName(id, style, p)
        }
        guard !operand.isEmpty else { return name }
        let control = OMMLXML.controlProperties(p)
        return [.object("<m:func>" + (control.isEmpty ? "" : "<m:funcPr>" + control + "</m:funcPr>")
                        + Self.argument("fName", name, p) + Self.argument("e", operand, p) + "</m:func>")]
    }

    // MARK: Tables

    func emitTable(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, _ p: OMMLRunProperties,
                   left: String? = nil, right: String? = nil) -> [OMMLItem] {
        guard case .table(let allRows, let intent) = node.kind else { return [] }
        let environment = intent.environment
        let rows = intent.body(allRows)
        if let labels = intent.labels(allRows) { recordLabels(id, labels) }
        let cellStyle = intent.cellStyle
        func cell(_ id: NodeID) -> [OMMLItem] { emit(id, cellStyle, p) }
        if let distances = intent.authoring?.rowDistances, !distances.isEmpty {
            approximate(id, "table.rowDistance", "Extra space after a row (\\\\[…]) is not exported.")
        }
        if let stretch = intent.arrayStretch, stretch != 1 {
            approximate(id, "table.stretch", "\\arraystretch is not exported; rows keep Office math's spacing.")
        }
        if let authoring = intent.authoring, !authoring.horizontalRules.isEmpty || !authoring.verticalRules.isEmpty {
            approximate(id, "table.rules", "Office math matrices have no rules.")
        }
        if intent.isSmall { approximate(id, "table.small", "Small matrices have the normal size.") }

        switch environment {
        case .equation, .equationStar, .tagged:
            return rows.first?.first.map(cell) ?? []
        case .cd:
            approximate(id, "cd", "Commutative diagrams are drawn as a matrix.")
            return [.object(matrix(rows.map { $0.map(cell) }, alignments: [], p))]
        default: break
        }

        let isAlign = [.aligned, .alignedat, .alignStar, .alignatStar, .split, .align, .alignat].contains(environment)
        let isGather = [.gathered, .gatherStar, .gather].contains(environment)
        if (isAlign || isGather) && rows.count <= 64 {
            // An equation array: & marks alignment points and column separators in turn, as in AMS environments.
            let lines = rows.map { row -> [OMMLItem] in
                var out: [OMMLItem] = []
                for (index, item) in row.enumerated() {
                    if index > 0 && isAlign { out.append(.run("&", upright(p))) }
                    out += literalAmpersands(cell(item), id)
                }
                return out
            }
            let control = OMMLXML.controlProperties(p)
            return [.object("<m:eqArr>" + (control.isEmpty ? "" : "<m:eqArrPr>" + control + "</m:eqArrPr>")
                            + lines.map { Self.argument("e", $0, p) }.joined() + "</m:eqArr>")]
        }
        if isAlign || isGather {
            approximate(id, "table.rows", "Word allows 64 rows in an equation array; this one is a matrix.")
        }
        let body = rows.map { $0.map(cell) }
        var alignments = intent.columnAlignments
        switch environment {
        case .cases, .dcases, .rcases, .drcases: alignments = Array(repeating: .left, count: max(1, alignments.count))
        default: break
        }
        if isAlign {
            alignments = (0..<(rows.map(\.count).max() ?? 1)).map { $0 % 2 == 0 ? .right : .left }
        }
        return [.object(matrix(body, alignments: alignments, p))]
    }

    /// Word reads every `&` in an equation array as an alignment point, so an
    /// ampersand from the source becomes the full-width ＆ there.
    func literalAmpersands(_ items: [OMMLItem], _ id: NodeID) -> [OMMLItem] {
        var changed = false
        let result = items.map { item -> OMMLItem in
            switch item {
            case .run(let text, let properties) where text.contains("&"):
                changed = true
                return .run(text.replacingOccurrences(of: "&", with: "\u{FF06}"), properties)
            case .object(let xml) where xml.contains("&amp;"):
                let replaced = Self.replacingOuterAmpersands(xml)
                changed = changed || replaced != xml
                return .object(replaced)
            default:
                return item
            }
        }
        if changed { approximate(id, "ampersand", "A literal & in an equation array is the full-width ＆.") }
        return result
    }

    /// Replaces `&amp;` outside nested equation arrays, whose ampersands are
    /// their alignment points (their literal ones were replaced already).
    static func replacingOuterAmpersands(_ xml: String) -> String {
        var out = ""
        var depth = 0
        var rest = Substring(xml)
        while !rest.isEmpty {
            if rest.hasPrefix("<m:eqArr>") || rest.hasPrefix("<m:eqArr ") {
                depth += 1
            } else if rest.hasPrefix("</m:eqArr>") {
                depth -= 1
            } else if depth == 0 && rest.hasPrefix("&amp;") {
                out += "\u{FF06}"
                rest = rest.dropFirst(5)
                continue
            }
            out.append(rest.removeFirst())
        }
        return out
    }

    /// `m:m` with one column alignment per column and hidden placeholders.
    func matrix(_ rows: [[[OMMLItem]]], alignments: [TableColumnAlignment], _ p: OMMLRunProperties) -> String {
        let columns = max(1, rows.map(\.count).max() ?? 1)
        var columnProperties = ""
        for index in 0..<columns {
            let alignment = index < alignments.count ? alignments[index] : .center
            columnProperties += "<m:mc><m:mcPr>" + OMMLXML.property("count", "1") + OMMLXML.property("mcJc", alignment.rawValue)
                + "</m:mcPr></m:mc>"
        }
        let properties = OMMLXML.on("plcHide") + "<m:mcs>" + columnProperties + "</m:mcs>" + OMMLXML.controlProperties(p)
        let body = rows.map { row -> String in
            let cells = (0..<columns).map { index in Self.argument("e", index < row.count ? row[index] : [], p) }
            return "<m:mr>" + cells.joined() + "</m:mr>"
        }.joined()
        return "<m:m><m:mPr>" + properties + "</m:mPr>" + (body.isEmpty ? "<m:mr><m:e/></m:mr>" : body) + "</m:m>"
    }

    /// Equation numbers: one label goes to the document's tag, more are dropped.
    private func recordLabels(_ id: NodeID, _ labels: [NodeID]) {
        let texts = labels.compactMap(flatText).filter { !$0.isEmpty }
        if texts.count == 1, tag == nil {
            tag = texts[0]
            note(id, "tag", "The equation number is returned as the document's tag.")
        } else if texts.count > 1 {
            approximate(id, "tag.lines", "Only whole equations are numbered; the numbers of single lines are dropped.")
        }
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
}
