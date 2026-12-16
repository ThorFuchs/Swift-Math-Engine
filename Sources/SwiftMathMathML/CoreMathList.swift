// KaTeX-derived class rules: pinned src/buildHTML.ts and spacingData.ts.
// MIT attribution is retained in SwiftMathTeX/TeXLexer.swift and ThirdParty/KaTeX-0.19.1.
import SwiftMathModel

/// Backend-only spacing facts. A middle remains a semantic relation in Notation,
/// but this boundary has no atom class and still interrupts list adjacency.
enum CoreSpacingClass: Equatable {
    case atom(AtomClass)
    case classlessMiddle
    var atomClass: AtomClass? { if case .atom(let value) = self { value } else { nil } }
}

/// Core serialization of source math-list classes, independent of native geometry.
/// Only the explicit W08 context uses these rules; historical output stays frozen.
enum CoreMathList {
    /// E12 opt-in policy: keep anonymous delimiter boundaries in both passes.
    /// Deleting them, or substituting ordinary/relation, changes binary behavior.
    static func effectiveClasses(_ declared: [CoreSpacingClass]) -> [CoreSpacingClass] {
        var result = declared
        let left: Set<AtomClass> = [.binary, .open, .relation, .operator, .punctuation]
        let right: Set<AtomClass> = [.relation, .close, .punctuation]
        for index in result.indices {
            if index > 0, result[index - 1] == .atom(.binary),
               let current = result[index].atomClass, right.contains(current) {
                result[index - 1] = .atom(.ordinary)
            } else if result[index] == .atom(.binary),
                      index == 0 || result[index - 1].atomClass.map(left.contains) == true {
                result[index] = .atom(.ordinary)
            }
        }
        if result.last == .atom(.binary) { result[result.count - 1] = .atom(.ordinary) }
        return result
    }

    static func mu(between left: CoreSpacingClass, and right: CoreSpacingClass, style: MathStyle) -> Int {
        guard case .atom(let lhs) = left, case .atom(let rhs) = right else { return 0 }
        return mu(between: lhs, and: rhs, style: style)
    }

    static func effectiveClasses(_ declared: [AtomClass]) -> [AtomClass] {
        var result = declared
        let left: Set<AtomClass> = [.binary, .open, .relation, .operator, .punctuation]
        let right: Set<AtomClass> = [.relation, .close, .punctuation]
        for index in result.indices {
            if index > 0, result[index - 1] == .binary, right.contains(result[index]) {
                result[index - 1] = .ordinary
            } else if result[index] == .binary, index == 0 || left.contains(result[index - 1]) {
                result[index] = .ordinary
            }
        }
        if result.last == .binary { result[result.count - 1] = .ordinary }
        return result
    }

    static func mu(between left: AtomClass, and right: AtomClass, style: MathStyle) -> Int {
        if style == .script || style == .scriptScript {
            if right == .operator && [.ordinary, .operator, .close, .inner].contains(left) { return 3 }
            return left == .operator && right == .ordinary ? 3 : 0
        }
        switch (left, right) {
        case (.ordinary, .operator), (.ordinary, .inner),
             (.operator, .ordinary), (.operator, .operator), (.operator, .inner),
             (.close, .operator), (.close, .inner),
             (.punctuation, .ordinary), (.punctuation, .operator), (.punctuation, .open),
             (.punctuation, .close), (.punctuation, .punctuation), (.punctuation, .inner),
             (.inner, .ordinary), (.inner, .operator), (.inner, .open), (.inner, .punctuation), (.inner, .inner): return 3
        case (.ordinary, .binary), (.close, .binary), (.inner, .binary),
             (.binary, .ordinary), (.binary, .operator), (.binary, .open), (.binary, .inner): return 4
        case (.ordinary, .relation), (.operator, .relation), (.close, .relation),
             (.punctuation, .relation), (.inner, .relation),
             (.relation, .ordinary), (.relation, .operator), (.relation, .open), (.relation, .inner): return 5
        default: return 0
        }
    }

    static func width(forMu mu: Int) -> String {
        // TeX math quad/18, serialized as portable Core em lengths. No glyph
        // metrics, point-size inference or font-specific correction is applied.
        switch mu {
        case 3: "0.166666666667em"
        case 4: "0.222222222222em"
        case 5: "0.277777777778em"
        default: "0em"
        }
    }
}
