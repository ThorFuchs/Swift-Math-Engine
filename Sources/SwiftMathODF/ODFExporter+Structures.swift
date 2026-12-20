import Foundation
import SwiftMathModel

extension ODFExporter {
    // MARK: Fractions

    func emitFraction(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> [ODFNode] {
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
            approximate(id, "style", "LibreOffice sizes fractions by their place; \\dfrac and \\tfrac keep the surrounding size.")
        }
        let inner = Self.fractionStyle(effective)
        let top = ODFNode.items(emit(numerator, intent?.command == .cfrac ? .display : inner))
        let bottom = ODFNode.items(emit(denominator, intent?.command == .cfrac ? .display : inner))
        var left = intent?.leftDelimiterID.flatMap { OperatorDelimiterContract.delimiterDefinition(id: $0)?.logicalText }
        var right = intent?.rightDelimiterID.flatMap { OperatorDelimiterContract.delimiterDefinition(id: $0)?.logicalText }
        if left == "." { left = nil }
        if right == "." { right = nil }
        if bar, case .explicit? = intent?.thickness {
            approximate(id, "fraction.thickness", "LibreOffice draws every fraction bar in the font's thickness.")
        }
        let fraction = ODFNode.fraction(top, bottom, bar: bar)
        if left == nil && right == nil { return [fraction] }
        return [fence(id, left ?? "", right ?? "", [fraction])]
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

    func emitScripts(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, operand: ODFNode?) -> [ODFNode] {
        guard case .scripts(let base, let lower, let upper, _) = node.kind else { return [] }
        let scriptStyle = Self.scriptStyle(style)
        func script(_ id: NodeID?) -> ODFNode? { id.map { ODFNode.items(emit($0, scriptStyle)) } }

        if let arrow = node.arrow { return emitArrow(id, arrow, lower: script(lower), upper: script(upper)) }
        if node.stacked != nil, let text = sourceText(id)?.trimmingCharacters(in: .whitespaces),
           let dots = Self.dotAccents.first(where: { text.hasPrefix($0.0) }) {
            let body = ODFNode.items(emit(base, style))
            guard let accent = dots.1 else {
                approximate(id, "decoration.dots", "LibreOffice has no four-dot accent; three dots are set.")
                return [.accent(body, .dddot)]
            }
            return [.accent(body, accent)]
        }
        guard let baseNode = nodes[base] else { return [] }
        if let decoration = baseNode.decorationIntent, [.overbrace, .underbrace, .overbracket, .underbracket].contains(decoration.kind) {
            // A brace's label is its script on the brace's side.
            let over = decoration.kind.placement == .above
            var out = ODFNode.items(emitDecoration(base, baseNode, style))
            if case .brace(let body, let above, nil) = out, let label = over ? script(upper) : script(lower) {
                out = .brace(body, above: above, label: label)
            }
            if let other = over ? script(lower) : script(upper) {
                out = .scripts(out, sub: over ? other : nil, sup: over ? nil : other, limits: true)
            }
            return [out]
        }
        if case .largeOperator(_, let text, _) = baseNode.kind, text.unicodeScalars.count == 1, node.stacked == nil {
            return [.largeOperator(text, sub: script(lower), sup: script(upper), limits: usesLimits(node, style), operand: operand)]
        }
        let baseItems = ODFNode.items(emit(base, style))
        let sub = script(lower)
        let sup = script(upper)
        if sub == nil && sup == nil { return [baseItems] }
        return [.scripts(baseItems, sub: sub, sup: sup, limits: usesLimits(node, style))]
    }

    /// A large operator or a named operator with its operand, from a row.
    func emitScriptsOrOperator(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, operand: ODFNode) -> [ODFNode] {
        if case .scripts = node.kind { return emitScripts(id, node, style, operand: operand) }
        if case .largeOperator = node.kind { return emitLargeOperator(id, node, style, operand: operand) }
        return emit(id, style) + [operand]
    }

    /// \xrightarrow and its relatives: the arrow with its labels above and below. LibreOffice does not stretch it.
    private func emitArrow(_ id: NodeID, _ arrow: ExtensibleArrow, lower: ODFNode?, upper: ODFNode?) -> [ODFNode] {
        let glyph = arrow.mathMLOperator
        if arrow.isDiagram { approximate(id, "cd.arrow", "Commutative-diagram arrows are drawn in a matrix.") }
        if arrow.isVertical {
            var out = ODFNode.symbol(glyph, .ordinary)
            if let lower { out = .prescripts(out, sub: nil, sup: lower) }
            if let upper { out = .scripts(out, sub: nil, sup: upper, limits: false) }
            return [out]
        }
        approximate(id, "arrow", "LibreOffice cannot stretch an arrow over its labels.")
        return [.scripts(.symbol(glyph, .ordinary), sub: lower, sup: upper, limits: true)]
    }

    // MARK: Large operators and functions

    func emitLargeOperator(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, operand: ODFNode?) -> [ODFNode] {
        guard case .largeOperator(_, let text, let limits) = node.kind else { return [] }
        if text.unicodeScalars.count > 1 {
            let name = ODFNode.function(text, sub: nil, sup: nil, limits: false, operand: operand)
            return [name]
        }
        let lim = limits == .always || limits == .display && style == .display
        return [.largeOperator(text, sub: nil, sup: nil, limits: lim, operand: operand)]
    }

    /// The name of a named operator (\sin, \lim, \operatorname{…}), when it is plain letters and spaces.
    func operatorName(_ id: NodeID) -> String? {
        guard let node = nodes[id] else { return nil }
        if case .largeOperator(_, let text, _) = node.kind { return text }
        if node.operatorIntent?.definition?.kind == .mathopBody { return nil }
        var name = ""
        var plain = true
        func walk(_ current: NodeID) {
            guard let child = nodes[current] else { return }
            switch child.kind {
            case .atom(_, let role, let atomClass, _):
                if let operatorName = child.operatorNameAtom { name += operatorName.normalizedText }
                else if role == .identifier || role == .number || atomClass == .ordinary { name += atomText(child) }
                else { plain = false }
            case .row, .group:
                if child.kern != nil || child.spaceIntent != nil || child.glueIntent != nil {
                    name += child.glueIntent == .thin || child.spaceIntent == .thinMu ? "\u{2009}" : " "
                } else if child.color != nil || child.fontScope != nil || child.boxIntent != nil {
                    plain = false
                } else {
                    for item in children(current) { walk(item) }
                }
            default: plain = false
            }
        }
        for item in children(id) { walk(item) }
        return plain && !name.isEmpty ? name : nil
    }

    /// \operatorname and other named operators that are rows, without an operand.
    func emitOperatorName(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> [ODFNode] {
        if let name = operatorName(id) { return [.function(name, sub: nil, sup: nil, limits: false, operand: nil)] }
        return emitRow(children(id), style).map { item in
            if case .identifier(let text, .automatic) = item { return .identifier(text, .upright) }
            return item
        }
    }

    /// A named operator with its operand, with the limits of \lim and \max above and below.
    func emitFunction(_ id: NodeID, _ node: NotationNode, _ style: MathStyle, operand: ODFNode) -> [ODFNode] {
        let scriptStyle = Self.scriptStyle(style)
        var base = id
        var sub: ODFNode?
        var sup: ODFNode?
        var limits = false
        if case .scripts(let b, let lower, let upper, _) = node.kind {
            base = b
            sub = lower.map { ODFNode.items(emit($0, scriptStyle)) }
            sup = upper.map { ODFNode.items(emit($0, scriptStyle)) }
            limits = usesLimits(node, style)
        }
        if let name = operatorName(base) {
            return [.function(name, sub: sub, sup: sup, limits: limits, operand: operand.isEmpty ? nil : operand)]
        }
        let name = ODFNode.items(nodes[base].map { emitOperatorName(base, $0, style) } ?? [])
        let named: ODFNode = sub == nil && sup == nil ? name : .scripts(name, sub: sub, sup: sup, limits: limits)
        return [named, operand]
    }

    // MARK: Tables

    func emitTable(_ id: NodeID, _ node: NotationNode, _ style: MathStyle) -> [ODFNode] {
        guard case .table(let allRows, let intent) = node.kind else { return [] }
        let environment = intent.environment
        let rows = intent.body(allRows)
        if let labels = intent.labels(allRows) { recordLabels(id, labels) }
        let cellStyle = intent.cellStyle
        func cell(_ id: NodeID) -> ODFNode { .items(emit(id, cellStyle)) }
        if let distances = intent.authoring?.rowDistances, !distances.isEmpty {
            approximate(id, "table.rowDistance", "Extra space after a row (\\\\[…]) is not exported.")
        }
        if let stretch = intent.arrayStretch, stretch != 1 {
            approximate(id, "table.stretch", "\\arraystretch is not exported; rows keep the reader's spacing.")
        }
        if let authoring = intent.authoring, !authoring.horizontalRules.isEmpty || !authoring.verticalRules.isEmpty {
            approximate(id, "table.rules", "ODF formula matrices have no rules.")
        }
        if intent.isSmall { approximate(id, "table.small", "Small matrices have the normal size.") }

        switch environment {
        case .equation, .equationStar, .tagged:
            return rows.first?.first.map { emit($0, cellStyle) } ?? []
        case .cd:
            approximate(id, "cd", "Commutative diagrams are drawn as a matrix.")
            return [.table(rows.map { $0.map(cell) }, alignments: [], spacing: .matrix)]
        default: break
        }

        let isAlign = [.aligned, .alignedat, .alignStar, .alignatStar, .split, .align, .alignat].contains(environment)
        let body = rows.map { $0.map(cell) }
        let columns = max(1, rows.map(\.count).max() ?? 1)
        var alignments = intent.columnAlignments.map { alignment -> ODFAlignment in
            switch alignment {
            case .left: .left
            case .right: .right
            default: .center
            }
        }
        switch environment {
        case .cases, .dcases, .rcases, .drcases: alignments = Array(repeating: .left, count: columns)
        default: break
        }
        if isAlign {
            alignments = (0..<columns).map { $0 % 2 == 0 ? .right : .left }
        }
        while alignments.count < columns { alignments.append(.center) }
        if alignments.count > columns { alignments = Array(alignments.prefix(columns)) }
        return [.table(body, alignments: alignments, spacing: isAlign ? .alignment : .matrix)]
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
