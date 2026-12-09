// Existing notation construction, isolated from live recursive parser frames.
// Pinned MIT attribution: TeXLexer.swift. No parser/builder/provenance policy change.
import SwiftMathModel
import SwiftMathNotation

extension CompatibilityParser {
    // NotationKind has large associated values in other cases. Materialize it
    // only after children have returned, rather than in every Debug recursion.
    @inline(never)
    func appendSequenceRow(_ children: [NodeID], start: Int, end: Int) throws -> NodeID {
        try append(.row(children), start..<end, recipe: "row")
    }

    @inline(never)
    func appendEmptyScriptBase(start: Int) throws -> NodeID {
        try append(.row([]), start..<start, recipe: "empty-script-base")
    }

    @inline(never)
    func appendScannedGroup(body: NodeID, range: Range<Int>, optional: Bool) throws -> NodeID {
        try append(.group(body), range, recipe: optional ? "optional-math-argument" : "math-group")
    }

    @inline(never)
    func appendOrdinaryFraction(numerator: NodeID, denominator: NodeID, start: Int, featureID: String) throws -> NodeID {
        try append(.fraction(numerator: numerator, denominator: denominator, style: .inherited, bar: true),
                   start..<span(of: denominator).end, recipe: featureID)
    }

    @inline(never)
    func appendParsedRadical(body: NodeID, index: NodeID?, start: Int, featureID: String) throws -> NodeID {
        try append(.radical(radicand: body, index: index), start..<span(of: body).end, recipe: featureID)
    }

    @inline(never)
    func finishScriptedAtom(base: NodeID, lower: NodeID?, upper: NodeID?,
                            lowerInvocation: Range<Int>?, upperInvocation: Range<Int>?, start: Int) throws -> NodeID {
        let end = max(span(of: base).end, max(lower.map { span(of: $0).end } ?? 0, upper.map { span(of: $0).end } ?? 0))
        if featureContext, let kind = builder.nodes[Int(base.rawValue)].decorationIntent?.kind, kind.recipe == .brace {
            return try featureBraceScripts(base: base, kind: kind, lower: lower, upper: upper,
                lowerInvocation: lowerInvocation, upperInvocation: upperInvocation, whole: start..<end)
        }
        let placement: AttachmentPlacement
        if builder.nodes[Int(base.rawValue)].operatorIntent != nil { placement = .operatorDefault }
        else if case .largeOperator = builder.nodes[Int(base.rawValue)].kind { placement = .operatorDefault }
        else { placement = .side }
        return try append(.scripts(base: base, lower: lower, upper: upper, placement: placement),
                          start..<end, recipe: "scripts")
    }
}
