import SwiftMathModel
import SwiftMathCatalog


/// A bounded text-construction slice in the existing flat parse machine.
/// It retains actual owners and embedded math children; it does not choose
/// fonts or claim the full pinned text grammar.
final class TeXTextFrame: TeXParseFrame {
    private enum Pending {
        case nested
        case math(open: Range<Int>, close: Range<Int>, outerLimit: Int, after: Int, delimiter: TextNodeIntent.Delimiter)
        case command(open: Range<Int>)
        case switched(open: Range<Int>, size: MathSize?, style: MathStyle?, recipe: String)
    }
    /// Commands KaTeX reads alike in text and math: each is parsed as math
    /// and kept in the text as an implicit math transition.
    static let embeddedCommands: Set<String> = ["\\underline", "\\kern", "\\hskip", "\\raisebox", "\\rule", "\\hbox", "\\reflectbox",
        "\\,", "\\:", "\\;", "\\!", "\\>", "\\quad", "\\qquad", "\\enspace", "\\thinspace", "\\medspace",
        "\\thickspace", "\\negthinspace", "\\negmedspace", "\\negthickspace", "\\enskip"]
    /// KaTeX's enclosures and laps that text allows: their argument stays text.
    static let textBoxes: Set<String> = ["\\sout", "\\cancel", "\\bcancel", "\\xcancel", "\\llap", "\\rlap", "\\clap",
        "\\phantom", "\\hphantom", "\\vphantom", "\\smash"]
    let command: TextStyleCommand
    let outerStyle: TextStyleIntent
    let depth: Int
    private var window: TeXArgumentWindow?
    private var commandRange: Range<Int>?
    private var pending: Pending?
    private var children: [NodeID] = []
    /// The math font around the text: text inside \mathbf{…} is plain text,
    /// as in KaTeX, and the font returns after it.
    private var outerAlphabet: MathAlphabet?

    /// An old font switch's style, which replaces the outer one; nil applies `command`.
    let replacement: TextStyleIntent?
    /// The scope is the rest of the enclosing text group, not a braced argument.
    let remainder: Bool
    /// A bare brace group in text: no command, the outer style, its own scope.
    let group: Bool
    /// One Unicode character in math that no math symbol table knows. KaTeX
    /// reads it as text (Parser.ts, parseSymbol), so it is a text scope of its own.
    let character: Bool

    init(command: TextStyleCommand, outerStyle: TextStyleIntent, depth: Int,
         replacement: TextStyleIntent? = nil, remainder: Bool = false, group: Bool = false, character: Bool = false) {
        self.command = command; self.outerStyle = outerStyle; self.depth = depth
        self.replacement = replacement; self.remainder = remainder; self.group = group; self.character = character
    }

    /// KaTeX's old font switches in text (src/functions/font.ts): each selects
    /// its whole font for the rest of the group, so \it\bf is bold, not bold italic.
    static let oldTextSwitches: [String: TextStyleIntent] = [
        "\\rm": .init(family: .roman), "\\bf": .init(family: .roman, weight: .bold),
        "\\it": .init(family: .roman, shape: .italic), "\\sf": .init(family: .sans), "\\tt": .init(family: .monospace)
    ]

    static let doubleStruckLetters: [String: String] = [
        "ℂ": "C", "ℍ": "H", "ℕ": "N", "ℙ": "P", "ℚ": "Q", "ℝ": "R", "ℤ": "Z"
    ]

    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        let source = p.request.sources.primary
        let style = replacement ?? outerStyle.applying(command)
        if window == nil {
            outerAlphabet = p.alphabet; p.alphabet = nil
            try p.checkDepth(depth)
            guard p.cursor < p.limit else { throw p.failure(.invalidSyntax, "Missing text command") }
            let commandToken = p.tokens[p.cursor].spellingRange
            if character {
                commandRange = commandToken.lowerBound..<commandToken.lowerBound
                window = TeXArgumentWindow(outerLimit: p.limit, after: p.cursor + 1, range: p.tokens[p.cursor].range)
                p.limit = p.cursor + 1
            } else if group {
                commandRange = commandToken.lowerBound..<commandToken.lowerBound
                window = try p.prepareArgumentWindow(optional: false, depth: depth + 1)
            } else if remainder {
                commandRange = commandToken
                p.cursor += 1
                let start = p.cursor < p.limit ? p.tokens[p.cursor].range.lowerBound : commandToken.upperBound
                let end = p.cursor < p.limit ? p.tokens[p.limit - 1].range.upperBound : start
                window = TeXArgumentWindow(outerLimit: p.limit, after: p.limit, range: start..<end)
            } else {
                commandRange = commandToken
                p.cursor += 1
                window = try p.prepareArgumentWindow(optional: false, depth: depth + 1)
            }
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
            case .switched(let open, let size, let style, let recipe):
                // A size or style switch holds for the rest of the text group:
                // the sized row embeds that rest, kept as one text scope.
                let end = max(open.upperBound, p.span(of: child).end)
                let switchedRow = try p.builder.append(.row([child]), origin: .init(spans: [source.span(open.lowerBound..<end)],
                    recipeID: recipe), mathStyle: style, mathSize: size)
                let transition = try p.builder.append(.row([switchedRow]),
                    origin: .init(spans: [source.span(open.lowerBound..<end)], recipeID: "text-math-transition"),
                    mathStyle: .text,
                    textIntent: .mathTransition(delimiter: .implicit, opening: source.span(open), closing: source.span(end..<end)))
                try add(transition, parser: p)
            case .command(let open):
                let end = max(open.upperBound, p.span(of: child).end)
                let origin = try NotationOrigin(spans: [source.span(open.lowerBound..<end)], recipeID: "text-math-transition")
                let transition = try p.builder.append(.row([child]), origin: origin, mathStyle: .text,
                    textIntent: .mathTransition(delimiter: .implicit, opening: source.span(open), closing: source.span(end..<end)))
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
                // A letter, or the dotless \i and \j (symbols.ts), which keep
                // their own letters under the accent, as in KaTeX.
                let baseToken = p.tokens[p.cursor], baseSpelling = p.text(at: p.cursor)
                let baseText = ["\\i": "\u{0131}", "\\j": "\u{0237}"][baseSpelling] ?? baseSpelling
                guard baseText.unicodeScalars.count == 1, baseText.unicodeScalars.allSatisfy({
                    (65...90).contains($0.value) || (97...122).contains($0.value) || [0x0131, 0x0237].contains($0.value)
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
            if spelling == "{" {
                pending = .nested
                try m.descend(self, TeXTextFrame(command: .text, outerStyle: style, depth: depth + 1, group: true))
                return
            }
            if let replacement = Self.oldTextSwitches[spelling] {
                pending = .nested
                try m.descend(self, TeXTextFrame(command: .text, outerStyle: style, depth: depth + 1,
                                                 replacement: replacement, remainder: true))
                return
            }
            if let nested = TextStyleCommand(rawValue: spelling) {
                pending = .nested
                try m.descend(self, TeXTextFrame(command: nested, outerStyle: style, depth: depth + 1))
                return
            }
            let size = MathSize(command: spelling), mathStyle = p.registry.styleCommand(for: spelling)
            if size != nil || mathStyle != nil {
                pending = .switched(open: token.spellingRange, size: size, style: mathStyle?.style,
                                    recipe: size.map { "size:" + $0.command } ?? "style:" + spelling)
                try m.descend(self, TeXTextFrame(command: .text, outerStyle: style, depth: depth + 1,
                                                 replacement: style, remainder: true))
                return
            }
            if Self.textBoxes.contains(spelling), let box = TeXBoxFrame.commands[spelling] {
                pending = .command(open: token.spellingRange)
                try m.descend(self, TeXBoxFrame(spelling: spelling, intent: box.intent, text: true, token: token,
                                                depth: depth + 1, primitive: false, textStyle: style))
                return
            }
            if Self.embeddedCommands.contains(spelling) {
                pending = .command(open: token.spellingRange)
                try m.descend(self, TeXGroupFrame(depth: depth + 1))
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
            var wide: FontAtomRecipe? = nil, mathSymbol: SymbolDeclaration? = nil
            var consumed = 1
            if token.isSpace || spelling == "\\ " || spelling == "\\space" || spelling == "\\nobreakspace" {
                logical = "\u{00a0}"; kind = .space
            } else if ["\\%", "\\$", "\\{", "\\}", "\\_", "\\#", "\\&"].contains(spelling) {
                logical = String(spelling.dropFirst()); kind = .ordinary
            } else if let text = KaTeXTextSymbols.commands[spelling]
                        ?? (KaTeXTextSymbols.characters.contains(spelling) ? spelling : nil) {
                logical = text; kind = .ordinary
            } else if let replacement = ((style.family == .monospace ? [] : KaTeXTextSymbols.dashLigatures)
                        + KaTeXTextSymbols.replacements).first(where: { candidate in
                p.cursor + candidate.spelling.count <= p.limit
                    && candidate.spelling.indices.allSatisfy { p.text(at: p.cursor + $0) == candidate.spelling[$0] }
            }) {
                // KaTeX's text ligatures and replacements: '' is a closing double quote.
                logical = replacement.text; kind = .ordinary; consumed = replacement.spelling.count
            } else if let text = KaTeXTextSymbols.mathSymbols[spelling], let symbol = p.symbols[Array(spelling.utf8)],
                      symbol.compatibilityFace != nil, symbol.builtinAlias == nil {
                // An AMS text symbol is the same atom as in math, in text.
                mathSymbol = symbol; logical = text; kind = .ordinary
            } else if let symbol = p.symbols[Array(spelling.utf8)], let id = symbol.fontRecipeID,
                      let recipe = p.registry.fontRecipe(id: id), recipe.sourceKind == .wideLiteral {
                // KaTeX's wide-character.ts: a styled Unicode letter or digit
                // keeps its own font in text, drawn as its math recipe.
                wide = recipe; logical = spelling; kind = .ordinary
            } else if let letter = Self.doubleStruckLetters[spelling], let symbol = p.symbols[Array(letter.utf8)],
                      let recipe = try p.fontRecipes[FontRecipeKey(source: FontSourceAtom(text: symbol.text, role: symbol.role,
                          atomClass: symbol.atomClass, variant: symbol.variant, compatibilityFace: symbol.compatibilityFace,
                          coreText: symbol.coreText), alphabet: .doubleStruck)] {
                // KaTeX's symbols.ts: the BMP double-struck letters are AMS
                // capitals in text, so their MathML text is the plain letter.
                wide = recipe; logical = letter; kind = .ordinary
            } else {
                let safeASCII = spelling.unicodeScalars.count == 1 && spelling.unicodeScalars.allSatisfy {
                    (48...57).contains($0.value) || (65...90).contains($0.value) || (97...122).contains($0.value)
                        || [33,40,41,43,44,45,46,47,58,59,61,63,91,93].contains($0.value)
                }
                let selectedUnicode = spelling.unicodeScalars.count == 1 && spelling.unicodeScalars.allSatisfy {
                    [0x00a3, 0x00e9, 0x00fc, 0x03b1].contains($0.value) || SharedTextUnicodeV12.scalars.contains($0.value)
                }
                // KaTeX takes every character beyond ASCII in text; one
                // that its fonts lack is drawn from the system's fonts.
                let unicode = spelling.unicodeScalars.first.map { $0.value >= 0x80 } ?? false
                guard safeASCII || selectedUnicode || unicode else { throw p.unknownInput(spelling, mode: "text") }
                logical = spelling; kind = .ordinary
            }
            let span = try source.span(token.spellingRange.lowerBound..<p.tokens[p.cursor + consumed - 1].spellingRange.upperBound)
            p.cursor += consumed
            let atom: NotationKind = wide.map { .atom(text: $0.physicalText, role: $0.source.role,
                atomClass: $0.source.atomClass, variant: $0.source.variant) }
                ?? mathSymbol.map { .atom(text: $0.text, role: $0.role, atomClass: $0.atomClass, variant: $0.variant) }
                ?? .atom(text: logical, role: .text, atomClass: .ordinary, variant: .normal)
            let leaf = try p.builder.append(atom,
                origin: .init(spans: [span], recipeID: "text-leaf"),
                compatibilityFace: mathSymbol?.compatibilityFace, coreText: mathSymbol?.coreText, fontRecipe: wide,
                textIntent: .leaf(kind: kind, authoredSpan: span, logicalText: logical))
            try add(leaf, parser: p)
        }
        guard let window, let commandRange else { throw ContractError.invalid("Missing text owner window") }
        p.limit = window.outerLimit; p.cursor = window.after; p.alphabet = outerAlphabet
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
        m.parser.alphabet = outerAlphabet
    }
}
