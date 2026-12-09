// Explicit pinned feature continuations. MIT attribution: TeXLexer.swift.
import SwiftMathModel
import SwiftMathCatalog

/// Internal cursor migration: consume the real command and argument through
/// the same worklist. It is not selected by a public compiler profile.
final class TeXMacroBraceFrame: TeXParseFrame {
    let command: TextMacroParserCursor.Token
    let kind: DecorationKind
    let depth: Int
    private var waiting = false
    init(command: TextMacroParserCursor.Token, kind: DecorationKind, depth: Int) {
        self.command = command; self.kind = kind; self.depth = depth
    }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let input = p.activeMacroCursor else { throw ContractError.invalid("Missing live macro cursor") }
        if !waiting {
            let spans = p.macroPilotSpans(command.location)
            guard !spans.isEmpty else { throw ContractError.invalid("Missing actual macro brace command origin") }
            try input.chargeFeatureWork()
            waiting = true
            try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1))
            return
        }
        let base = try m.takeNode()
        let commandSpans = p.macroPilotSpans(command.location), bodySpans = p.builder.nodes[Int(base.rawValue)].origin.spans
        guard commandSpans.count <= p.request.budgets.tokens,
              bodySpans.count <= p.request.budgets.tokens - commandSpans.count else {
            throw ContractError.limitExceeded("macro decoration provenance")
        }
        try input.chargeRetainedSpans(commandSpans.count + bodySpans.count)
        try input.chargeRetainedSpans(p.builder.nodes.count)
        let nodes = Dictionary(uniqueKeysWithValues: p.builder.nodes.map { ($0.id, $0) })
        let wide = [.widehat, .widecheck, .widetilde, .utilde].contains(kind) ? p.featureWideItems(base) : nil
        let node = try p.builder.append(.group(base),
            origin: .init(spans: commandSpans + bodySpans, recipeID: FeatureContract.decorationRecipeID(kind)),
            decorationIntent: .init(kind: kind, nucleus: FeatureContract.nucleus(of: base, nodes: nodes), wideSourceItems: wide))
        try input.bindDecoration(node: node, commandID: command.id)
        m.finishNode(node)
    }
}

final class TeXDecorationFrame: TeXParseFrame {
    let kind: DecorationKind
    let depth: Int
    let primitive: Bool
    private var command: Range<Int>?
    init(kind: DecorationKind, depth: Int, primitive: Bool) { self.kind = kind; self.depth = depth; self.primitive = primitive }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let command else {
            guard p.featureSelection?.admits(kind) == true, kind.isPrimary || p.compatibilityStretchContext else {
                throw p.failure(.unsupportedFeature, "Decoration is outside the implemented primary feature batch")
            }
            guard !primitive else { throw p.failure(.invalidSyntax, "Decoration requires braces as a primitive/script argument") }
            let command = p.tokens[p.cursor].spellingRange
            try p.featureDebit(at: command); p.cursor += 1; self.command = command
            try m.descend(self, TeXScannedBodyFrame(optional: false, depth: depth + 1)); return
        }
        let argument = try m.takeBody()
        let normalize = kind.recipe == .fixedAccent || (kind.recipe == .stretchAccent && kind.placement == .above)
        let base = try normalize ? argument.body : p.append(.group(argument.body), argument.range, recipe: "math-group")
        let byID = Dictionary(uniqueKeysWithValues: p.builder.nodes.map { ($0.id, $0) })
        let wide = [.widehat, .widecheck, .widetilde, .utilde].contains(kind) ? p.featureWideItems(base) : nil
        m.finishNode(try p.builder.append(.group(base),
            origin: .init(spans: [p.request.sources.primary.span(command.lowerBound..<argument.range.upperBound)], recipeID: FeatureContract.decorationRecipeID(kind)),
            decorationIntent: .init(kind: kind, nucleus: FeatureContract.nucleus(of: base, nodes: byID), wideSourceItems: wide)))
    }
}

/// Metadata temporaries are discarded at exactly the original checkpoint. Work
/// is not refunded, and no discarded node ID is retained as an AST child.
final class TeXMetadataFrame: TeXParseFrame {
    let depth: Int
    private var checkpoint: Int?
    init(depth: Int) { self.depth = depth }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let checkpoint else {
            self.checkpoint = p.builder.nodes.count
            try m.descend(self, TeXScannedBodyFrame(optional: false, depth: depth)); return
        }
        let argument = try m.takeBody(), normalized = p.builder.nodes[Int(argument.body.rawValue)]
        var expansions: [ExpansionOrigin] = [], seen = Set<ExpansionOrigin>()
        for node in p.builder.nodes[checkpoint...] {
            for expansion in node.origin.expansions where seen.insert(expansion).inserted { expansions.append(expansion) }
        }
        let origin = try NotationOrigin(spans: [p.request.sources.primary.span(argument.range)], expansions: expansions)
        try p.builder.discardAppendedNodes(from: checkpoint)
        m.finishMetadata(normalized, origin: origin)
    }
}

final class TeXFeatureFractionFrame: TeXParseFrame {
    let command: FeatureFractionCommand
    let depth: Int
    private var phase = 0
    private var token: Range<Int> = 0..<0
    private var lhs: (node: NotationNode, origin: NotationOrigin)?
    private var numerator: NodeID?
    private var arguments: [FractionArgumentSource] = []
    private var left: String?, right: String?
    private var thickness = FractionThickness.defaultRule
    private var thicknessOrigin: NotationOrigin?
    private var style = FeatureFractionStyle.inherited
    init(command: FeatureFractionCommand, depth: Int) { self.command = command; self.depth = depth }
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if phase == 0 {
            guard p.featureSelection?.admits(command) == true, command.isPrimary || p.compatibilityStretchContext else {
                throw p.failure(.unsupportedFeature, "Fraction is outside the implemented primary feature batch")
            }
            if !command.isPrimary {
                guard p.compatibilityStretchContext, [.cfrac, .genfrac].contains(command) else {
                    throw p.failure(.invalidSyntax, "Infix fraction requires its current expression group")
                }
            }
            token = p.tokens[p.cursor].spellingRange
            try p.featureDebit(at: token); p.cursor += 1
            if command == .genfrac {
                phase = 1; try m.descend(self, TeXMetadataFrame(depth: depth + 1)); return
            }
            style = command.isPrimary ? ([.dfrac, .dbinom].contains(command) ? .display : [.tfrac, .tbinom].contains(command) ? .text : .inherited) : .display
            if command.isPrimary, [.binom, .dbinom, .tbinom].contains(command) { thickness = .none; left = "("; right = ")" }
            try numeratorChild(m); return
        }
        if phase == 1 {
            lhs = try m.takeMetadata(); phase = 2
            try m.descend(self, TeXMetadataFrame(depth: depth + 1)); return
        }
        if phase == 2 {
            let rhs = try m.takeMetadata()
            guard let lhs else { throw ContractError.invalid("Missing genfrac left metadata continuation") }
            // Both arguments finish before either delimiter is interpreted.
            left = try p.featureDelimiter(lhs.node, atomClass: .open)
            right = try p.featureDelimiter(rhs.node, atomClass: .close)
            arguments += [.init(role: .leftDelimiter, origin: lhs.origin), .init(role: .rightDelimiter, origin: rhs.origin)]
            let size = try p.featureSizeArgument(depth: depth + 1)
            if !size.isBlank { thickness = .explicit(size.value); thicknessOrigin = size.origin }
            arguments.append(.init(role: .thickness, origin: size.origin))
            let rawStyle = try p.featureRawArgument(depth: depth + 1)
            if rawStyle.text.contains("\\") {
                throw TeXFailure(code: .unsupportedFeature, message: "Style-argument control expansion is outside this finite literal role", range: rawStyle.range)
            }
            if rawStyle.text.first == "{" {
                throw TeXFailure(code: .invalidSyntax, message: "genfrac style requires a first textord, not a nested group", range: rawStyle.range)
            }
            if rawStyle.text.unicodeScalars.first?.value == 32 {
                throw TeXFailure(code: .invalidSyntax, message: "genfrac style starts with spacing rather than a textord", range: rawStyle.range)
            }
            if let first = rawStyle.text.unicodeScalars.first, first.value > 127 {
                throw TeXFailure(code: .unsupportedFeature, message: "Non-ASCII text-mode style atoms are outside this finite literal role", range: rawStyle.range)
            }
            switch rawStyle.text.unicodeScalars.first?.value {
            case 48: style = .display
            case 49: style = .text
            case 50: style = .script
            case 51: style = .scriptScript
            default: style = .inherited
            }
            arguments.append(try p.featureArgument(.style, rawStyle.range))
            try numeratorChild(m); return
        }
        if phase == 3 {
            numerator = try m.takeNode(); phase = 4
            try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1)); return
        }
        guard let numerator else { throw ContractError.invalid("Missing feature numerator continuation") }
        let denominator = try m.takeNode()
        let scope = token.lowerBound..<p.span(of: denominator).end
        let provenance: FractionSourceProvenance?
        if command.isPrimary { provenance = nil }
        else {
            let n = p.span(of: numerator), d = p.span(of: denominator)
            arguments += [try p.featureArgument(.numerator, n.start..<n.end), try p.featureArgument(.denominator, d.start..<d.end)]
            provenance = try .init(command: p.request.sources.primary.span(token), scope: p.request.sources.primary.span(scope), arguments: arguments)
        }
        let intent = GeneralizedFractionIntent(command: command, style: style, thickness: thickness,
            thicknessOrigin: thicknessOrigin, leftDelimiterID: left, rightDelimiterID: right, provenance: provenance)
        m.finishNode(try p.builder.append(.fraction(numerator: numerator, denominator: denominator, style: style.legacyStyle, bar: thickness.hasBar),
            origin: .init(spans: [p.request.sources.primary.span(scope)], recipeID: FeatureContract.fractionRecipeID(command)), generalizedFractionIntent: intent))
    }
    private func numeratorChild(_ m: TeXParseMachine) throws {
        phase = 3; try m.descend(self, TeXScannedGroupFrame(optional: false, depth: depth + 1))
    }
}
