// Defunctionalized pinned group dispatch. MIT attribution: TeXLexer.swift.
import SwiftMathModel
import SwiftMathCatalog

/// Tail dispatch: this frame retains no suspended group call after selection.
final class TeXGroupFrame: TeXParseFrame {
    let depth: Int
    let primitive: Bool
    init(depth: Int, asPrimitiveArgument: Bool = false) { self.depth = depth; primitive = asPrimitiveArgument }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        try p.checkDepth(depth)
        guard p.cursor < p.limit else { throw p.failure(.invalidSyntax, "Expected math group") }
        let token = p.tokens[p.cursor], spelling = p.text(at: p.cursor)
        if p.textConstructionEnabled, let command = TextStyleCommand(rawValue: spelling) {
            guard p.alphabet == nil else { throw p.failure(.unsupportedFeature, "Text is not supported inside a math font command") }
            try m.push(TeXTextFrame(command: command, outerStyle: .init(), depth: depth)); return
        }
        if spelling == "{" { try m.push(TeXScannedGroupFrame(optional: false, depth: depth)); return }
        guard !["}", "^", "_"].contains(spelling) else { throw p.failure(.invalidSyntax, "Expected math group") }
        if p.authoringContext {
            if let space = try p.authoringSpace() { m.finishNode(space); return }
            if spelling == "\\substack" { try m.push(TeXEnvironmentFrame(depth: depth, primitive: primitive, substack: true)); return }
            if ["\\hline", "\\hdashline"].contains(spelling) { throw p.failure(.invalidSyntax, "Table rules require an exposed row boundary") }
            if spelling == "\\cr" {
                if p.authoringSelection?.permitsCr == true {
                    throw p.failure(.invalidSyntax, "Misplaced table row break")
                }
                throw p.failure(.unsupportedFeature, "\\cr is not supported here")
            }
        }
        if p.featureContext {
            if let kind = DecorationKind(rawValue: String(spelling.dropFirst())), kind.command == spelling {
                try m.push(TeXDecorationFrame(kind: kind, depth: depth, primitive: primitive)); return
            }
            if let command = FeatureFractionCommand(rawValue: String(spelling.dropFirst())), command.command == spelling {
                try m.push(TeXFeatureFractionFrame(command: command, depth: depth)); return
            }
        }
        if p.tableContext, spelling == EquationTagStage.tagged, p.request.mode == .display {
            try m.push(TeXEnvironmentFrame(depth: depth, primitive: primitive, tagged: true)); return
        }
        if p.tableContext, spelling == "\\begin" { try m.push(TeXEnvironmentFrame(depth: depth, primitive: primitive)); return }
        if p.featureContext, p.environmentStack.last?.unnumbered == .equationStar, p.environmentStack.last != .tagged,
           spelling == "\\\\" || spelling == "\\cr" {
            throw p.failure(.unsupportedFeature, "Line breaks are not allowed in this environment")
        }
        if p.tableContext, ["\\end", "&", "\\\\"].contains(spelling) { throw p.failure(.invalidSyntax, "Misplaced environment separator or end") }
        if p.operatorContext {
            if p.registry.fixedDelimiterCommand(for: spelling) != nil || ["\\left", "\\middle", "\\right"].contains(spelling) {
                try m.push(TeXDelimiterFrame(depth: depth, primitive: primitive)); return
            }
            if ["\\,", "\\limits", "\\nolimits"].contains(spelling) || p.registry.operatorDefinition(for: spelling) != nil {
                try m.push(TeXOperatorFrame(depth: depth, primitive: primitive)); return
            }
        }
        if let result = try p.relationAtom(spelling: spelling, token: token) { m.finishNode(result); return }
        if let result = try p.pinnedFontCompanionGroup(spelling: spelling, token: token) { m.finishNode(result); return }
        if let command = p.registry.fontCommand(for: spelling) ?? Self.oldFontSwitch(spelling, registry: p.registry) {
            try m.push(TeXFontFrame(command: command, token: token, depth: depth, primitive: primitive)); return
        }
        if let command = p.registry.styleCommand(for: spelling) {
            try m.push(TeXStyleFrame(command: command, token: token, depth: depth, primitive: primitive)); return
        }
        if let size = MathSize(command: spelling) {
            try m.push(TeXSizeFrame(size: size, token: token, depth: depth, primitive: primitive)); return
        }
        if spelling == "\\color" || spelling == "\\textcolor" {
            try m.push(TeXColorFrame(remainder: spelling == "\\color", token: token, depth: depth, primitive: primitive)); return
        }
        if spelling.hasPrefix("\\"), let stacked = StackedScript(rawValue: String(spelling.dropFirst())) {
            try m.push(TeXStackedFrame(stacked: stacked, spelling: spelling, token: token, depth: depth, primitive: primitive)); return
        }
        if spelling == "\\space" || spelling == "\\nobreakspace"
            || (spelling.count > 1 && spelling.hasPrefix("\\") && spelling.dropFirst().allSatisfy(\.isWhitespace)) {
            // KaTeX's control space and no-break space: a glyphless math space
            // as wide as Main's U+00A0, a quarter of the current style's quad.
            p.cursor += 1
            m.finishNode(try p.builder.append(.row([]), origin: .init(spans: [p.request.sources.primary.span(token.range)],
                recipeID: "space:" + spelling), kern: .spacingGlyph(em: 0.25)))
            return
        }
        if spelling == "\\mathchoice" {
            try m.push(TeXMathChoiceFrame(token: token, depth: depth)); return
        }
        if spelling == "\\rule" {
            // KaTeX's rule.ts: an optional shift, then width and height.
            p.cursor += 1
            let shift = try p.optionalSizeArgument()
            let width = try p.featureSizeArgument(depth: depth + 1)
            let height = try p.featureSizeArgument(depth: depth + 1)
            let end = max(height.origin.spans.last?.end ?? token.range.upperBound, token.range.upperBound)
            m.finishNode(try p.builder.append(.row([]), origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<end)],
                recipeID: "rule"), rule: RuleIntent(width: width.value, height: height.value, shift: shift)))
            return
        }
        if ["\\kern", "\\mkern", "\\hskip", "\\mskip"].contains(spelling) {
            // KaTeX's kern.ts: a primitive taking one size argument.
            p.cursor += 1
            let size = try p.featureSizeArgument(depth: depth + 1)
            let end = max(size.origin.spans.last?.end ?? token.range.upperBound, token.range.upperBound)
            m.finishNode(try p.builder.append(.row([]), origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<end)],
                recipeID: "kern:" + spelling), kern: .length(size.value)))
            return
        }
        if let atomClass = TeXMathClassFrame.commands[spelling] {
            try m.push(TeXMathClassFrame(atomClass: atomClass, spelling: spelling, token: token, depth: depth)); return
        }
        if let arrow = ExtensibleArrow(command: spelling) {
            try m.push(TeXArrowFrame(arrow: arrow, spelling: spelling, token: token, depth: depth, primitive: primitive)); return
        }
        if spelling == "\\@href" || spelling == "\\@enclosing" {
            try m.push(TeXLinkFrame(link: spelling == "\\@href", token: token, depth: depth, primitive: primitive)); return
        }
        if let colors = TeXFrameBoxFrame.commands[spelling] {
            try m.push(TeXFrameBoxFrame(spelling: spelling, colors: colors, token: token, depth: depth, primitive: primitive)); return
        }
        if let command = TeXBoxFrame.commands[spelling] {
            try m.push(TeXBoxFrame(spelling: spelling, intent: command.intent, text: command.text,
                                   token: token, depth: depth, primitive: primitive)); return
        }
        if let command = p.commands[spelling] {
            try m.push(TeXStandardCommandFrame(command: command, token: token, spelling: spelling, depth: depth, primitive: primitive)); return
        }
        if let result = try p.symbolAtomGroup(spelling: spelling, token: token) { m.finishNode(result); return }
        // KaTeX reads a character beyond ASCII that no math table knows as
        // text, as if it were in \text (Parser.ts, parseSymbol).
        if p.textConstructionEnabled, p.alphabet == nil, !spelling.hasPrefix("\\"),
           let first = spelling.unicodeScalars.first, first.value >= 0x80 {
            try m.push(TeXTextFrame(command: .text, outerStyle: .init(), depth: depth, character: true)); return
        }
        throw p.unknownInput(spelling, mode: "math")
    }
}

extension TeXGroupFrame {
    /// KaTeX's old font switches (src/functions/font.ts): each sets its math
    /// alphabet for the rest of the current group, as \mathrm and its kin do
    /// for one argument. They are not allowed as a bare script argument.
    static let oldFontSwitches = ["\\rm": "\\mathrm", "\\sf": "\\mathsf", "\\tt": "\\mathtt",
                                  "\\bf": "\\mathbf", "\\it": "\\mathit", "\\cal": "\\mathcal"]
    static func oldFontSwitch(_ spelling: String, registry: RegistrySnapshot) -> FontCommandDeclaration? {
        guard let target = oldFontSwitches[spelling], let base = registry.fontCommand(for: target) else { return nil }
        return FontCommandDeclaration(spelling: spelling, alphabet: base.alphabet, argumentKind: .remainder,
                                      allowedInPrimitiveArgument: false)
    }
}

final class TeXFontFrame: TeXParseFrame {
    let command: FontCommandDeclaration
    let token: TeXToken
    let depth: Int
    let primitive: Bool
    private var waiting = false
    private var outer: MathAlphabet?
    private var ownsAlphabet = false
    init(command: FontCommandDeclaration, token: TeXToken, depth: Int, primitive: Bool) {
        self.command = command; self.token = token; self.depth = depth; self.primitive = primitive
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if !waiting {
            guard !primitive || command.allowedInPrimitiveArgument else {
                throw p.failure(.invalidSyntax, "Function " + command.spelling + " requires braces as a primitive/script argument")
            }
            p.cursor += 1; outer = p.alphabet; p.alphabet = command.alphabet; ownsAlphabet = true; waiting = true
            switch command.argumentKind {
            case .scanned: try m.descend(self, TeXScannedBodyFrame(optional: false, depth: depth + 1))
            case .remainder: try m.descend(self, TeXSequenceFrame(depth: depth + 1, breakOnInfix: p.featureContext))
            }
            return
        }
        let body: NodeID, end: Int, override: AtomClass?
        switch command.argumentKind {
        case .scanned:
            let argument = try m.takeBody()
            let parsed = p.builder.nodes[Int(argument.body.rawValue)]
            let retainsGroup: Bool
            if case .row = parsed.kind { retainsGroup = true } else { retainsGroup = false }
            override = command.alphabet == .boldSymbol ? p.binrelClass(argument.body) : nil
            if command.alphabet == .boldSymbol || retainsGroup {
                body = try p.append(.group(argument.body), argument.range, recipe: "font-argument-group")
            } else { body = argument.body }
            end = argument.range.upperBound
        case .remainder:
            body = try m.takeNode(); end = p.span(of: body).end; override = nil
        }
        let result = try p.builder.append(.row([body]), origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<end)],
            recipeID: "font:" + command.spelling), fontScope: command.alphabet, atomClassOverride: override)
        restore(p); m.finishNode(result)
    }
    private func restore(_ p: CompatibilityParser) { if ownsAlphabet { p.alphabet = outer; ownsAlphabet = false } }
    func unwind(_ m: TeXParseMachine, error: inout any Error) { restore(m.parser) }
}

final class TeXStyleFrame: TeXParseFrame {
    let command: MathStyleCommandDeclaration
    let token: TeXToken
    let depth: Int
    let primitive: Bool
    private var waiting = false
    init(command: MathStyleCommandDeclaration, token: TeXToken, depth: Int, primitive: Bool) {
        self.command = command; self.token = token; self.depth = depth; self.primitive = primitive
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if !waiting {
            guard !primitive else { throw p.failure(.invalidSyntax, "Style switch requires braces as a primitive/script argument") }
            p.cursor += 1; waiting = true
            try m.descend(self, TeXSequenceFrame(depth: depth + 1, breakOnInfix: p.featureContext)); return
        }
        let body = try m.takeNode()
        m.finishNode(try p.builder.append(.row([body]), origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<max(token.range.upperBound, p.span(of: body).end))],
            recipeID: "style:" + command.spelling), mathStyle: command.style))
    }
}

/// KaTeX's sizing commands (src/functions/sizing.js): the size holds for the
/// rest of the current group and, like a style switch, is not a script argument.
final class TeXSizeFrame: TeXParseFrame {
    let size: MathSize
    let token: TeXToken
    let depth: Int
    let primitive: Bool
    private var waiting = false
    init(size: MathSize, token: TeXToken, depth: Int, primitive: Bool) {
        self.size = size; self.token = token; self.depth = depth; self.primitive = primitive
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if !waiting {
            guard !primitive else { throw p.failure(.invalidSyntax, "Function " + size.command + " requires braces as a primitive/script argument") }
            p.cursor += 1; waiting = true
            try m.descend(self, TeXSequenceFrame(depth: depth + 1, breakOnInfix: p.featureContext)); return
        }
        let body = try m.takeNode()
        m.finishNode(try p.builder.append(.row([body]), origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<max(token.range.upperBound, p.span(of: body).end))],
            recipeID: "size:" + size.command), mathSize: size))
    }
}

/// KaTeX's color.js: \color{c} holds for the rest of the group, \textcolor{c}{x}
/// for one argument. Neither is allowed as a bare script argument.
final class TeXColorFrame: TeXParseFrame {
    let remainder: Bool
    let token: TeXToken
    let depth: Int
    let primitive: Bool
    private var color: MathColor?
    init(remainder: Bool, token: TeXToken, depth: Int, primitive: Bool) {
        self.remainder = remainder; self.token = token; self.depth = depth; self.primitive = primitive
    }
    var spelling: String { remainder ? "\\color" : "\\textcolor" }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let color else {
            guard !primitive else { throw p.failure(.invalidSyntax, "Function " + spelling + " requires braces as a primitive/script argument") }
            p.cursor += 1
            self.color = try Self.colorArgument(p, depth: depth + 1)
            if remainder { try m.descend(self, TeXSequenceFrame(depth: depth + 1, breakOnInfix: p.featureContext)) }
            else { try m.descend(self, TeXScannedBodyFrame(optional: false, depth: depth + 1)) }
            return
        }
        let body: NodeID, end: Int
        if remainder { body = try m.takeNode(); end = max(p.span(of: body).end, token.range.upperBound) }
        else {
            // ordargument: the argument's atoms join the enclosing list, as with \\color.
            let argument = try m.takeBody(); body = argument.body; end = argument.range.upperBound
        }
        m.finishNode(try p.builder.append(.row([body]), origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<end)],
            recipeID: "color:" + spelling), color: color))
    }
    /// parseColorGroup: the argument's raw token text, checked against KaTeX's pattern.
    static func colorArgument(_ p: CompatibilityParser, depth: Int) throws -> MathColor {
        let window = try p.prepareArgumentWindow(optional: false, depth: depth)
        let text = (p.cursor..<p.limit).map { p.tokens[$0].isSpace ? " " : p.text(at: $0) }.joined()
        p.limit = window.outerLimit; p.cursor = window.after
        guard let color = MathColor(authored: text) else {
            throw TeXFailure(code: .invalidSyntax, message: "Invalid color: '" + text + "'", range: window.range)
        }
        return color
    }
}

/// A trusted \href, \url or \html command after the builtin macro stage:
/// \@href{url}{body} or \@enclosing{body}. The body is an ordargument, as
/// with \textcolor: its atoms join the enclosing list.
final class TeXLinkFrame: TeXParseFrame {
    let link: Bool
    let token: TeXToken
    let depth: Int
    let primitive: Bool
    private var url: String?
    private var started = false
    init(link: Bool, token: TeXToken, depth: Int, primitive: Bool) {
        self.link = link; self.token = token; self.depth = depth; self.primitive = primitive
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard started else {
            let spelling = link ? "\\href" : "\\html"
            guard !primitive else { throw p.failure(.invalidSyntax, "Function " + spelling + " requires braces as a primitive/script argument") }
            p.cursor += 1; started = true
            if link {
                let window = try p.prepareArgumentWindow(optional: false, depth: depth + 1)
                url = (p.cursor..<p.limit).map { p.text(at: $0) }.joined()
                p.limit = window.outerLimit; p.cursor = window.after
            }
            try m.descend(self, TeXScannedBodyFrame(optional: false, depth: depth + 1))
            return
        }
        let argument = try m.takeBody()
        m.finishNode(try p.builder.append(.row([argument.body]), origin: .init(spans: [p.request.sources.primary.span(
            token.range.lowerBound..<max(argument.range.upperBound, token.range.upperBound))],
            recipeID: link ? "href" : "html"), link: url))
    }
}

/// KaTeX's mclass.ts: \overset{a}{b}, \underset{a}{b}, \stackrel{a}{b}.
/// \stackrel is a relation; the others take binrelClass of the base.
final class TeXStackedFrame: TeXParseFrame {
    let stacked: StackedScript
    let spelling: String
    let token: TeXToken
    let depth: Int
    let primitive: Bool
    private var phase = 0
    private var shifted: NodeID?
    init(stacked: StackedScript, spelling: String, token: TeXToken, depth: Int, primitive: Bool) {
        self.stacked = stacked; self.spelling = spelling; self.token = token; self.depth = depth; self.primitive = primitive
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if phase == 0 {
            guard !primitive else { throw p.failure(.invalidSyntax, "Function " + spelling + " requires braces as a primitive/script argument") }
            p.cursor += 1; phase = 1
            try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return
        }
        if phase == 1 {
            shifted = try m.takeNode(); phase = 2
            try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return
        }
        let base = try m.takeNode()
        let atomClass = stacked == .stackrel ? AtomClass.relation : Self.binrelClass(base, p)
        let end = max(p.span(of: base).end, token.range.upperBound)
        m.finishNode(try p.builder.append(.scripts(base: base, lower: stacked == .underset ? shifted : nil,
            upper: stacked == .underset ? nil : shifted, placement: .limits),
            origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<end)], recipeID: "stacked:" + spelling),
            atomClassOverride: atomClass, stacked: stacked))
    }
    /// mclass.ts binrelClass: the first atom of the argument, if it is a
    /// binary operator or a relation; ordinary otherwise.
    static func binrelClass(_ id: NodeID, _ p: CompatibilityParser) -> AtomClass {
        var node = p.builder.nodes[Int(id.rawValue)]
        switch node.kind {
        case .group(let body): node = p.builder.nodes[Int(body.rawValue)]
        default: break
        }
        if case .row(let children) = node.kind, let first = children.first, node.atomClassOverride == nil {
            node = p.builder.nodes[Int(first.rawValue)]
        }
        guard case .atom(_, _, let atomClass, _) = node.kind, node.atomClassOverride == nil,
              atomClass == .binary || atomClass == .relation else { return .ordinary }
        return atomClass
    }
}

/// KaTeX's mclass.ts: \mathord and its kin set the outer class of their
/// argument, which keeps its own inner spacing; \@binrel{x}{y} gives y the
/// binrel class of x. The commands are primitive: a script may take them bare.
final class TeXMathClassFrame: TeXParseFrame {
    static let commands: [String: AtomClass?] = [
        "\\mathord": .ordinary, "\\mathbin": .binary, "\\mathrel": .relation, "\\mathopen": .open,
        "\\mathclose": .close, "\\mathpunct": .punctuation, "\\mathinner": .inner, "\\@binrel": nil]
    let atomClass: AtomClass?
    let spelling: String
    let token: TeXToken
    let depth: Int
    private var phase = 0
    private var binrel: AtomClass?
    private var discardFrom = 0
    init(atomClass: AtomClass?, spelling: String, token: TeXToken, depth: Int) {
        self.atomClass = atomClass; self.spelling = spelling; self.token = token; self.depth = depth
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if phase == 0 {
            p.cursor += 1; phase = atomClass == nil ? 1 : 2; discardFrom = p.builder.nodes.count
            try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return
        }
        if phase == 1 {
            // Only the class of the first argument survives; its tree is dropped.
            binrel = TeXStackedFrame.binrelClass(try m.takeNode(), p); phase = 2
            try p.builder.discardAppendedNodes(from: discardFrom)
            try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return
        }
        let body = try m.takeNode()
        let resolved = atomClass ?? binrel ?? .ordinary
        let end = max(p.span(of: body).end, token.range.upperBound)
        m.finishNode(try p.builder.append(.row([body]),
            origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<end)], recipeID: "mclass:" + spelling),
            atomClassOverride: resolved))
    }
}

/// KaTeX's mathchoice.ts: four arguments, for display, text, script and
/// scriptscript style. Primitive, so a script may take it bare.
final class TeXMathChoiceFrame: TeXParseFrame {
    let token: TeXToken
    let depth: Int
    private var alternatives: [NodeID] = []
    private var started = false
    init(token: TeXToken, depth: Int) { self.token = token; self.depth = depth }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if !started { p.cursor += 1; started = true }
        else { alternatives.append(try m.takeBody().body) }
        if alternatives.count < 4 {
            try m.descend(self, TeXScannedBodyFrame(optional: false, depth: depth + 1)); return
        }
        let end = max(p.span(of: alternatives[3]).end, token.range.upperBound)
        m.finishNode(try p.builder.append(.row(alternatives),
            origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<end)], recipeID: "mathchoice"),
            mathChoice: true))
    }
}

/// KaTeX's arrow.ts: \xrightarrow[below]{above} and its relatives, as a
/// limits script whose base is an empty row standing for the arrow.
final class TeXArrowFrame: TeXParseFrame {
    let arrow: ExtensibleArrow
    let spelling: String
    let token: TeXToken
    let depth: Int
    let primitive: Bool
    private var phase = 0
    private var lower: NodeID?
    init(arrow: ExtensibleArrow, spelling: String, token: TeXToken, depth: Int, primitive: Bool) {
        self.arrow = arrow; self.spelling = spelling; self.token = token; self.depth = depth; self.primitive = primitive
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        switch phase {
        case 0:
            guard !primitive else { throw p.failure(.invalidSyntax, "Function " + spelling + " requires braces as a primitive/script argument") }
            p.cursor += 1
            p.skipSpaces()
            if p.cursor < p.limit, p.text(at: p.cursor) == "[" {
                phase = 1; try m.descend(self, TeXScannedGroupFrame(optional: true, depth: depth + 1)); return
            }
            phase = 2; try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1))
        case 1:
            lower = try m.takeNode(); phase = 2
            try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1))
        default:
            let upper = try m.takeNode()
            let source = p.request.sources.primary
            let base = try p.builder.append(.row([]), origin: .init(spans: [source.span(token.range)], recipeID: "x-arrow-base"))
            let end = max(p.span(of: upper).end, token.range.upperBound)
            m.finishNode(try p.builder.append(.scripts(base: base, lower: lower, upper: upper, placement: .limits),
                origin: .init(spans: [source.span(token.range.lowerBound..<end)], recipeID: "x-arrow:" + spelling), arrow: arrow))
        }
    }
}

/// KaTeX's enclose.ts \fbox, \colorbox and \fcolorbox: color arguments,
/// then a text-mode (hbox) argument. \boxed is KaTeX's macro
/// \fbox{$\displaystyle{#1}$}: a display-style math argument in the same frame.
final class TeXFrameBoxFrame: TeXParseFrame {
    static let commands: [String: Int] = ["\\fbox": 0, "\\colorbox": 1, "\\fcolorbox": 2, "\\boxed": -1, "\\angl": -2,
                                          "\\raisebox": -3, "\\hbox": -4, "\\reflectbox": -5]
    let spelling: String
    let colors: Int
    let token: TeXToken
    let depth: Int
    let primitive: Bool
    private var intent: BoxIntent?
    private var waiting = false
    init(spelling: String, colors: Int, token: TeXToken, depth: Int, primitive: Bool) {
        self.spelling = spelling; self.colors = colors; self.token = token; self.depth = depth; self.primitive = primitive
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if colors == -4 || colors == -5 {
            // KaTeX's hbox.ts: a primitive text argument, laid out as a fragment.
            // reflectbox.ts reads the same hbox argument and mirrors it.
            if !waiting {
                guard p.textConstructionEnabled else { throw p.failure(.unsupportedFeature, spelling + " needs text construction") }
                waiting = true
                try m.descend(self, TeXTextFrame(command: .text, outerStyle: .init(), depth: depth + 1)); return
            }
            let body = try m.takeNode()
            guard colors == -5 else { m.finishNode(body); return }
            m.finishNode(try p.builder.append(.group(body), origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<max(p.span(of: body).end, token.range.upperBound))],
                recipeID: "box:" + spelling), boxIntent: .reflected)); return
        }
        guard let intent else {
            guard !primitive else { throw p.failure(.invalidSyntax, "Function " + spelling + " requires braces as a primitive/script argument") }
            guard p.textConstructionEnabled else { throw p.failure(.unsupportedFeature, spelling + " needs text construction") }
            p.cursor += 1
            if colors == -3 {
                // KaTeX's raisebox.ts: a size, then an hbox argument.
                self.intent = .raised(try p.featureSizeArgument(depth: depth + 1).value)
                p.skipSpaces()
                guard p.cursor < p.limit else { throw p.failure(.invalidSyntax, "Expected group as argument to '" + spelling + "'") }
                try m.descend(self, TeXTextFrame(command: .text, outerStyle: .init(), depth: depth + 1, group: true)); return
            }
            if colors == -2 {
                self.intent = .enclosed(.actuarial, characterBox: false)
                p.skipSpaces()
                guard p.cursor < p.limit else { throw p.failure(.invalidSyntax, "Expected group as argument to '" + spelling + "'") }
                try m.descend(self, TeXTextFrame(command: .text, outerStyle: .init(), depth: depth + 1, group: true)); return
            }
            if colors == -1 {
                self.intent = .framed(background: nil, ruled: true, border: nil)
                try m.descend(self, TeXScannedBodyFrame(optional: false, depth: depth + 1)); return
            }
            var arguments: [MathColor] = []
            for _ in 0..<colors { arguments.append(try TeXColorFrame.colorArgument(p, depth: depth + 1)) }
            switch colors {
            case 0: self.intent = .framed(background: nil, ruled: true, border: nil)
            case 1: self.intent = .framed(background: arguments[0], ruled: false, border: nil)
            default: self.intent = .framed(background: arguments[1], ruled: true, border: arguments[0])
            }
            p.skipSpaces()
            guard p.cursor < p.limit else { throw p.failure(.invalidSyntax, "Expected group as argument to '" + spelling + "'") }
            // The hbox argument: a text group of its own, as a bare brace group in text.
            try m.descend(self, TeXTextFrame(command: .text, outerStyle: .init(), depth: depth + 1, group: true)); return
        }
        let body: NodeID, end: Int
        if colors == -1 {
            let argument = try m.takeBody(); end = argument.range.upperBound
            body = try p.builder.append(.row([argument.body]), origin: .init(spans: [p.request.sources.primary.span(argument.range)],
                recipeID: "boxed-display"), mathStyle: .display)
        } else { body = try m.takeNode(); end = max(p.span(of: body).end, token.range.upperBound) }
        m.finishNode(try p.builder.append(.group(body), origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<end)],
            recipeID: "box:" + spelling), boxIntent: intent))
    }
}

/// KaTeX's box commands: phantom.js, smash.js and lap.js. \llap, \rlap and
/// \clap are KaTeX macros for the math laps of a \textrm argument.
final class TeXBoxFrame: TeXParseFrame {
    static let commands: [String: (intent: BoxIntent, text: Bool)] = [
        "\\phantom": (.phantom, false), "\\hphantom": (.horizontalPhantom, false),
        "\\vphantom": (.verticalPhantom, false), "\\smash": (.smash(height: true, depth: true), false),
        "\\mathllap": (.lap(.left), false), "\\mathrlap": (.lap(.right), false), "\\mathclap": (.lap(.center), false),
        "\\llap": (.lap(.left), true), "\\rlap": (.lap(.right), true), "\\clap": (.lap(.center), true),
        "\\cancel": (.enclosed(.upDiagonalStrike, characterBox: false), false),
        "\\bcancel": (.enclosed(.downDiagonalStrike, characterBox: false), false),
        "\\xcancel": (.enclosed(.crossStrike, characterBox: false), false),
        "\\sout": (.enclosed(.horizontalStrike, characterBox: false), false),
        "\\phase": (.enclosed(.phasorAngle, characterBox: false), false),
        "\\vcenter": (.verticallyCentered, false), "\\pmb": (.shadowed(.ordinary), false),
        "\\mathreflectbox": (.reflected, false)
    ]
    let spelling: String
    var intent: BoxIntent
    let text: Bool
    let token: TeXToken
    let depth: Int
    let primitive: Bool
    private var waiting = false
    /// The enclosing text's style, for a box read inside text.
    let textStyle: TextStyleIntent?
    init(spelling: String, intent: BoxIntent, text: Bool, token: TeXToken, depth: Int, primitive: Bool,
         textStyle: TextStyleIntent? = nil) {
        self.spelling = spelling; self.intent = intent; self.text = text
        self.token = token; self.depth = depth; self.primitive = primitive; self.textStyle = textStyle
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if !waiting {
            // KaTeX's defineFunction default: not allowed as a bare argument.
            guard !primitive else { throw p.failure(.invalidSyntax, "Function " + spelling + " requires braces as a primitive/script argument") }
            waiting = true
            if text {
                guard p.textConstructionEnabled else { throw p.failure(.unsupportedFeature, spelling + " needs text construction") }
                // The text frame reads this command token as its own and its braced argument.
                try m.descend(self, textStyle.map { TeXTextFrame(command: .text, outerStyle: $0, depth: depth + 1) }
                    ?? TeXTextFrame(command: .roman, outerStyle: .init(), depth: depth + 1)); return
            }
            p.cursor += 1
            if case .smash = intent { try smashOption(p) }
            try m.descend(self, TeXScannedBodyFrame(optional: false, depth: depth + 1)); return
        }
        let body: NodeID, end: Int
        if text { body = try m.takeNode(); end = p.span(of: body).end }
        else { let argument = try m.takeBody(); body = argument.body; end = argument.range.upperBound }
        if case .enclosed(let notation, _) = intent { intent = .enclosed(notation, characterBox: Self.characterBox(body, p)) }
        if case .shadowed = intent { intent = .shadowed(TeXStackedFrame.binrelClass(body, p)) }
        m.finishNode(try p.builder.append(.group(body), origin: .init(spans: [p.request.sources.primary.span(token.range.lowerBound..<end)],
            recipeID: "box:" + spelling), boxIntent: intent))
    }
    /// utils.ts isCharacterBox: one character, seen through one-element
    /// groups, colors and font commands.
    static func characterBox(_ id: NodeID, _ p: CompatibilityParser) -> Bool {
        var node = p.builder.nodes[Int(id.rawValue)]
        while true {
            guard node.boxIntent == nil, node.decorationIntent == nil, node.mathStyle == nil, node.mathSize == nil,
                  node.fenceIntent == nil, node.operatorIntent == nil, node.atomClassOverride == nil,
                  node.textIntent == nil, node.spaceIntent == nil else { return false }
            switch node.kind {
            case .atom: return true
            case .row(let children) where children.count == 1: node = p.builder.nodes[Int(children[0].rawValue)]
            case .group(let body): node = p.builder.nodes[Int(body.rawValue)]
            default: return false
            }
        }
    }
    /// smash.js: [tb] letters select height and depth; any other letter selects
    /// neither, and an absent option selects both.
    private func smashOption(_ p: CompatibilityParser) throws {
        let start = p.cursor
        p.skipSpaces()
        guard p.cursor < p.limit, p.text(at: p.cursor) == "[" else { p.cursor = start; return }
        let window = try p.prepareArgumentWindow(optional: true, depth: depth + 1)
        var height = false, depth = false
        for index in p.cursor..<p.limit where !p.tokens[index].isSpace {
            switch p.text(at: index) {
            case "t": height = true
            case "b": depth = true
            default: height = false; depth = false
            }
            if !["t", "b"].contains(p.text(at: index)) { break }
        }
        p.limit = window.outerLimit; p.cursor = window.after
        intent = .smash(height: height, depth: depth)
    }
}

final class TeXStandardCommandFrame: TeXParseFrame {
    let command: CommandDeclaration
    let token: TeXToken
    let spelling: String
    let depth: Int
    let primitive: Bool
    private var phase = 0
    private var numerator: NodeID?
    private var index: NodeID?
    init(command: CommandDeclaration, token: TeXToken, spelling: String, depth: Int, primitive: Bool) {
        self.command = command; self.token = token; self.spelling = spelling; self.depth = depth; self.primitive = primitive
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if phase == 0 {
            if primitive && (spelling == "\\sqrt" || spelling == "\\sum") {
                throw p.failure(.invalidSyntax, "Function " + spelling + " requires braces as a primitive/script argument")
            }
            p.cursor += 1
            switch (spelling, command.recipe, command.requiredMathArguments, command.optionalMathArguments) {
            case ("\\frac", .fraction, 2, 0):
                phase = 1; try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return
            case ("\\sqrt", .radical, 1, 1):
                p.skipSpaces()
                if p.cursor < p.limit, p.text(at: p.cursor) == "[" {
                    phase = 3; try m.descend(self, TeXScannedGroupFrame(optional: true, depth: depth + 1)); return
                }
                try radicalBody(m); return
            case ("\\sum", .largeOperator, 0, 0):
                m.finishNode(try p.declaredSum(token: token, spelling: spelling, featureID: command.featureID)); return
            default: throw TeXFailure(code: .unsupportedFeature, message: "Unsupported command arguments", range: token.range)
            }
        }
        if phase == 1 {
            numerator = try m.takeNode(); phase = 2
            try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return
        }
        if phase == 2 {
            guard let numerator else { throw ContractError.invalid("Missing fraction numerator continuation") }
            m.finishNode(try p.appendOrdinaryFraction(numerator: numerator, denominator: m.takeNode(), start: token.range.lowerBound, featureID: command.featureID)); return
        }
        if phase == 3 { index = try m.takeNode(); try radicalBody(m); return }
        m.finishNode(try p.appendParsedRadical(body: m.takeNode(), index: index, start: token.range.lowerBound, featureID: command.featureID))
    }
    private func radicalBody(_ m: TeXParseMachine) throws {
        m.parser.skipSpaces(); phase = 4
        if index == nil { try m.descend(self, TeXGroupFrame(depth: depth + 1, asPrimitiveArgument: true)) }
        else { try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)) }
    }
}

