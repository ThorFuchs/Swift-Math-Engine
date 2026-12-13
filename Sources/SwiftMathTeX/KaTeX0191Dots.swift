// Derived from KaTeX 0.19.1 src/macros.ts, MIT; see TeXLexer.swift.
// This resolver is an internal, unselected seam: it never creates source
// tokens or changes a released compiler's macro namespace on its own.
enum KaTeX0191Dots {
    enum AtomFamily { case binary, relation, other }
    enum Piece: String, Equatable { case centered, baseline, negativeThinSpace, thinSpace }
    enum Command: String, CaseIterable {
        case automatic = "\\dots", centered = "\\cdots", binary = "\\dotsb", multiplication = "\\dotsm"
        case integral = "\\dotsi", comma = "\\dotsc", other = "\\dotso", forcedExtra = "\\dotsx"
    }

    /// `expandedNext` is the actual result of KaTeX's expandAfterFuture for
    /// automatic dots; `future` is the current future token seen by the
    /// selected dots macro. The caller owns lazy expansion and provenance.
    static func resolve(_ command: Command, expandedNext: String?, expandedNextFamily: AtomFamily?, future: String?) -> [Piece] {
        let selected: Command
        if command == .automatic {
            if let next = expandedNext, let mapped = special[next] { selected = mapped }
            else if expandedNext?.hasPrefix("\\not") == true || expandedNextFamily == .binary || expandedNextFamily == .relation { selected = .binary }
            else { selected = .other }
        } else { selected = command }
        let trailing = future.map { spaceAfter.contains($0) } ?? false
        switch selected {
        case .centered, .binary, .multiplication:
            return trailing ? [.centered, .thinSpace] : [.centered]
        case .integral:
            return trailing ? [.negativeThinSpace, .centered, .thinSpace] : [.negativeThinSpace, .centered]
        case .comma:
            return trailing && future != "," ? [.baseline, .thinSpace] : [.baseline]
        case .other:
            return trailing ? [.baseline, .thinSpace] : [.baseline]
        case .forcedExtra: return [.baseline, .thinSpace]
        case .automatic: return trailing ? [.baseline, .thinSpace] : [.baseline] // unreachable: resolved above
        }
    }

    /// The command KaTeX's \dots chooses for the token after it.
    static func automatic(next: String?, family: AtomFamily?) -> Command {
        if let next, let mapped = special[next] { return mapped }
        if next?.hasPrefix("\\not") == true || family == .binary || family == .relation { return .binary }
        return .other
    }
    /// Whether a thin space follows dots before this token (KaTeX's spaceAfterDots).
    static func spaceFollows(_ token: String?) -> Bool { token.map { spaceAfter.contains($0) } ?? false }

    private static let spaceAfter: Set<String> = [")", "]", "\\rbrack", "\\}", "\\rbrace", "\\rangle", "\\rceil", "\\rfloor", "\\rgroup", "\\rmoustache", "\\right", "\\bigr", "\\biggr", "\\Bigr", "\\Biggr", "$", ";", ".", ","]
    private static let special: [String: Command] = {
        var result: [String: Command] = [",": .comma, "\\DOTSX": .forcedExtra]
        for token in ["\\not", "+", "=", "<", ">", "-", "*", ":", "\\DOTSB", "\\coprod", "\\bigvee", "\\bigwedge", "\\biguplus", "\\bigcap", "\\bigcup", "\\prod", "\\sum", "\\bigotimes", "\\bigoplus", "\\bigodot", "\\bigsqcup", "\\And", "\\longrightarrow", "\\Longrightarrow", "\\longleftarrow", "\\Longleftarrow", "\\longleftrightarrow", "\\Longleftrightarrow", "\\mapsto", "\\longmapsto", "\\hookrightarrow", "\\doteq", "\\mathbin", "\\mathrel", "\\relbar", "\\Relbar", "\\xrightarrow", "\\xleftarrow"] { result[token] = .binary }
        for token in ["\\DOTSI", "\\int", "\\oint", "\\iint", "\\iiint", "\\iiiint", "\\idotsint"] { result[token] = .integral }
        return result
    }()
}
