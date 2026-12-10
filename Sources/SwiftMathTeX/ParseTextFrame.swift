import SwiftMathModel


/// A bounded text-construction slice in the existing flat parse machine.
/// It retains actual owners and embedded math children; it does not choose
/// fonts or claim the full pinned text grammar.
final class TeXTextFrame: TeXParseFrame {
    private enum Pending {
        case nested
        case math(open: Range<Int>, close: Range<Int>, outerLimit: Int, after: Int, delimiter: TextNodeIntent.Delimiter)
    }
    let command: TextStyleCommand
    let outerStyle: TextStyleIntent
    let depth: Int
    private var window: TeXArgumentWindow?
    private var commandRange: Range<Int>?
    private var pending: Pending?
    private var children: [NodeID] = []

    init(command: TextStyleCommand, outerStyle: TextStyleIntent, depth: Int) {
        self.command = command; self.outerStyle = outerStyle; self.depth = depth
    }

    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        let source = p.request.sources.primary
        let style = outerStyle.applying(command)
        if window == nil {
            try p.checkDepth(depth)
            guard p.cursor < p.limit else { throw p.failure(.invalidSyntax, "Missing text command") }
            commandRange = p.tokens[p.cursor].spellingRange
            p.cursor += 1
            window = try p.prepareArgumentWindow(optional: false, depth: depth + 1)
        }
        if let pending {
            let child = try m.takeNode()
            switch pending {
            case .nested:
                try add(child, parser: p)
            case .math(let open, let close, let outerLimit, let after, let delimiter):
                p.limit = outerLimit; p.cursor = after
                let origin = try NotationOrigin(spans: [source.span(open.lowerBound..<close.upperBound)], recipeID: "text-math-transition")
                let transition = try p.builder.append(.row([child]), origin: origin, mathStyle: .text,
                    textIntent: .mathTransition(delimiter: delimiter, opening: source.span(open), closing: source.span(close)))
                try add(transition, parser: p)
            }
            self.pending = nil
        }
        while p.cursor < p.limit {
            let index = p.cursor, token = p.tokens[index], spelling = p.text(at: index)
            if let accent = TextAccentCommand(rawValue: spelling) {
                let commandRange = token.spellingRange
                p.cursor += 1
                let argument = try p.prepareArgumentWindow(optional: false, depth: depth + 1)
                guard p.cursor + 1 == p.limit else {
                    throw p.failure(.unsupportedFeature, "Text accent candidate requires one literal ASCII letter")
                }
                let baseToken = p.tokens[p.cursor], baseText = p.text(at: p.cursor)
                guard baseText.unicodeScalars.count == 1, baseText.unicodeScalars.allSatisfy({
                    (65...90).contains($0.value) || (97...122).contains($0.value)
                }) else { throw p.failure(.unsupportedFeature, "Text accent candidate requires one literal ASCII letter") }
                let baseSpan = try source.span(baseToken.spellingRange)
                let leaf = try p.builder.append(.atom(text: baseText, role: .text, atomClass: .ordinary, variant: .normal),
                    origin: .init(spans: [baseSpan], recipeID: "text-accent-base"),
                    textIntent: .leaf(kind: .ordinary, authoredSpan: baseSpan, logicalText: baseText))
                p.limit = argument.outerLimit; p.cursor = argument.after
                let commandSpan = try source.span(commandRange), argumentSpan = try source.span(argument.range)
                let origin = try NotationOrigin(spans: [source.span(commandRange.lowerBound..<argument.range.upperBound)], recipeID: "text-accent-owner")
                let owner = try p.builder.append(.group(leaf), origin: origin,
                    textIntent: .accent(command: accent, commandSpan: commandSpan, argumentSpan: argumentSpan))
                try add(owner, parser: p)
                continue
            }
            if let nested = TextStyleCommand(rawValue: spelling) {
                pending = .nested
                try m.descend(self, TeXTextFrame(command: nested, outerStyle: style, depth: depth + 1))
                return
            }
            if spelling == "$" || spelling == "\\(" {
                let endSpelling = spelling == "$" ? "$" : "\\)"
                var end = index + 1, nesting = 0
                while end < p.limit {
                    let next = p.text(at: end)
                    if nesting == 0 && next == endSpelling { break }
                    if next == "{" { nesting += 1; try p.checkDepth(depth + nesting) }
                    if next == "}" { nesting -= 1; guard nesting >= 0 else { throw p.failure(.invalidSyntax, "Unexpected closing brace in text math") } }
                    end += 1
                }
                guard end < p.limit else { throw p.failure(.invalidSyntax, "Missing closing text math delimiter") }
                let close = p.tokens[end].spellingRange, outerLimit = p.limit
                pending = .math(open: token.spellingRange, close: close, outerLimit: outerLimit,
                                after: end + 1, delimiter: spelling == "$" ? .dollar : .parentheses)
                p.cursor = index + 1; p.limit = end
                try m.descend(self, TeXSequenceFrame(depth: depth + 1))
                return
            }
            let logical: String, kind: TextNodeIntent.LeafKind
            if token.isSpace || spelling == "\\ " || spelling == "\\space" || spelling == "\\nobreakspace" {
                logical = "\u{00a0}"; kind = .space
            } else if ["\\%", "\\$", "\\{", "\\}", "\\_", "\\#", "\\&"].contains(spelling) {
                logical = String(spelling.dropFirst()); kind = .ordinary
            } else {
                let safeASCII = spelling.unicodeScalars.count == 1 && spelling.unicodeScalars.allSatisfy {
                    (48...57).contains($0.value) || (65...90).contains($0.value) || (97...122).contains($0.value)
                        || [33,40,41,43,44,45,46,47,58,59,61,63,91,93].contains($0.value)
                }
                let selectedUnicode = spelling.unicodeScalars.count == 1 && spelling.unicodeScalars.allSatisfy {
                    [0x00a3, 0x00e9, 0x00fc, 0x03b1].contains($0.value) || SharedTextUnicodeV12.scalars.contains($0.value)
                }
                guard safeASCII || selectedUnicode else {
                    throw p.failure(.unsupportedFeature, "Text token is outside the bounded text selection")
                }
                logical = spelling; kind = .ordinary
            }
            let span = try source.span(token.spellingRange)
            p.cursor += 1
            let leaf = try p.builder.append(.atom(text: logical, role: .text, atomClass: .ordinary, variant: .normal),
                origin: .init(spans: [span], recipeID: "text-leaf"),
                textIntent: .leaf(kind: kind, authoredSpan: span, logicalText: logical))
            try add(leaf, parser: p)
        }
        guard let window, let commandRange else { throw ContractError.invalid("Missing text owner window") }
        p.limit = window.outerLimit; p.cursor = window.after
        let commandSpan = try source.span(commandRange), argumentSpan = try source.span(window.range)
        let origin = try NotationOrigin(spans: [source.span(commandRange.lowerBound..<window.range.upperBound)], recipeID: "text-owner")
        let owner = try p.builder.append(.row(children), origin: origin,
            textIntent: .scope(command: command, commandSpan: commandSpan, argumentSpan: argumentSpan, effectiveStyle: style))
        m.finishNode(owner)
    }

    private func add(_ child: NodeID, parser: CompatibilityParser) throws {
        guard children.count < parser.request.budgets.nodes else { throw ContractError.limitExceeded("nodes") }
        children.append(child)
    }

    func unwind(_ m: TeXParseMachine, error: inout any Error) {
        if let window { m.parser.limit = window.outerLimit }
    }
}
