// Port of the parser and its state machines in KaTeX's
// contrib/mhchem/mhchem.js; see the notice in Mhchem.swift.

/// The buffers of mhchem.js under its letters: a amount, b and p left
/// superscript and subscript, o entity, q and d right subscript and
/// superscript, r arrow, rd and rq its texts above and below, rdt and rqt
/// their types.
enum MhchemField: Int, CaseIterable {
    case a, b, p, o, q, d, r, rd, rq, rdt, rqt, upright, text
}

struct MhchemBuffer {
    private var texts = [MhchemText](repeating: [], count: MhchemField.allCases.count)
    var kind: MhchemScriptKind?
    var spaceBefore = false
    var beginsWithBond = false
    var parenthesisLevel = 0

    subscript(field: MhchemField) -> MhchemText {
        get { texts[field.rawValue] }
        _modify { yield &texts[field.rawValue] }
    }
    func has(_ field: MhchemField) -> Bool { !self[field].isEmpty }
    mutating func take(_ field: MhchemField) -> MhchemText {
        let text = self[field]
        self[field] = []
        return text
    }
    /// Everything but the parenthesis level and whether a bond came first.
    mutating func clear() {
        for index in texts.indices { texts[index] = [] }
        kind = nil; spaceBefore = false
    }
}

/// The state machines of mhchem.js.
enum MhchemMachine: CaseIterable {
    case ce
    case amount // 'a'
    case entity // 'o'
    case text
    case `subscript` // 'pq'
    case superscript // 'bd'
    case oxidation
    case math // 'tex-math'
    case tightMath // 'tex-math tight'
    case decimal // '9,9'
    case pu
    case unit // 'pu-2'
    case unitNumber // 'pu-9,9'
}

/// The actions of the tables. An action that mhchem.js names alike in several
/// machines has a case for each.
enum MhchemAction {
    case append(MhchemField)
    case set(MhchemField)
    case insert(MhchemMark)
    case copy
    case upright // rm
    case parse(MhchemMachine) // text, tex-math, ce, 9,9
    case groupedText // {text}
    case groupedOxidation // oxidation-output
    case simpleFraction // 1/2
    case bond(String?)
    case mathOperator(String?)
    case firstLevelEscape
    case comma // comma in ce
    case enumerationComma // comma enumeration S
    case colorSwitch
    case color(MhchemMachine)
    case stateOfAggregation, stateOfAggregationSubscript

    /// `output` of ce: 0 nothing else follows, 1 an entity follows, 2 one that can have an amount.
    case output(Int)
    case entityAfterSuperscript // o after d
    case krogerVinkSuperscript // d= kv
    case chargeOrBond
    case minusAfterEntity(afterSuperscript: Bool) // - after o/d
    case amountToEntity // a to o
    case spaceBefore(Bool) // sb=
    case beginsWithBond(Bool)
    case parenthesis(Int)
    case command(String) // \frac, \overset, \underset
    case underbrace

    case outputText, outputMath, outputUnits, outputUnit, outputInteger, outputFraction
    case tightOperator
    case scientificNumber // enumber
    case power // number^
    case unitExponent // ^(-1)
}

struct MhchemTransition {
    let pattern: MhchemPattern
    let actions: [MhchemAction]
    let next: String?
    let revisit: Bool
    let toContinue: Bool
}

/// The core parser of mhchem.js.
struct MhchemParser {
    /// The most scalars looked at for one \ce: well above what a formula of
    /// ordinary length needs, and soon reached by one made to take long.
    private static let workLimit = 4_000_000
    private var work = 0
    private var depth = 0

    /// Reads an authored argument.
    mutating func parse(_ argument: MhchemText, as machine: MhchemMachine) throws(MhchemError) -> [MhchemOutput] {
        var input: MhchemText = []
        for scalar in argument {
            switch scalar {
            case "\n": input.append(" ")
            case "\u{2212}", "\u{2013}", "\u{2014}", "\u{2010}": input.append("-")
            case "\u{2026}": input.append(contentsOf: [".", ".", "."])
            default: input.append(scalar)
            }
        }
        return try go(input, machine)
    }

    private mutating func go(_ input: MhchemText, _ machine: MhchemMachine) throws(MhchemError) -> [MhchemOutput] {
        if input.isEmpty { return [] }
        guard depth < Mhchem.nestingLimit else { throw .exhausted }
        depth += 1
        defer { depth -= 1 }
        let table = MhchemTables.transitions[machine] ?? [:]
        var input = input, state = "0", buffer = MhchemBuffer(), output: [MhchemOutput] = []
        // A step that neither reads on nor ends is a loop: mhchem.js allows ten.
        var watchdog = 10, last = -1
        while true {
            if last != input.startIndex { watchdog = 10; last = input.startIndex } else { watchdog -= 1 }
            for transition in table[state] ?? table["*"] ?? [] {
                work += 1
                guard let match = try transition.pattern.match(input, work: &work) else { continue }
                guard work <= Self.workLimit else { throw .exhausted }
                for action in transition.actions { try perform(action, match, &buffer, &output) }
                state = transition.next ?? state
                if input.isEmpty { return output }
                if !transition.revisit { input = match.rest }
                if !transition.toContinue { break }
            }
            if watchdog <= 0 { throw .invalid("Unexpected input") }
        }
    }

    private mutating func perform(_ action: MhchemAction, _ match: MhchemMatch, _ buffer: inout MhchemBuffer,
                                  _ output: inout [MhchemOutput]) throws(MhchemError) {
        let m = match.text
        switch action {
        case .append(let field): buffer[field].append(contentsOf: m)
        case .set(let field): buffer[field] = m
        case .insert(let mark): output.append(.mark(mark))
        case .copy: output.append(.tex(m))
        case .upright: output.append(.upright(m))
        case .parse(let machine): output += try go(m, machine)
        case .groupedText, .groupedOxidation:
            output.append(.tex(["{"]))
            if case .groupedText = action { output += try go(m, .text) } else { output += try go(m, .oxidation) }
            output.append(.tex(["}"]))
        case .simpleFraction: output += Self.simpleFraction(m)
        case .bond(let kind): output.append(.bond(kind ?? Self.string(m)))
        case .mathOperator(let name): output.append(.mathOperator(name ?? Self.string(m)))
        case .firstLevelEscape: output.append(.firstLevelEscape(m))
        case .comma:
            let mark = m.prefix(1)
            output.append(.comma(mark, space: m.count > 1 && buffer.parenthesisLevel == 0 ? 6 : 3))
        case .enumerationComma: output.append(.comma(m, space: 1))
        case .colorSwitch: output.append(.colorSwitch(m.prefix(1))) // mhchem.js takes the first letter alone
        case .color(let machine): output.append(.color(m, try go(match.second, machine)))
        case .stateOfAggregation: output.append(.stateOfAggregation(try go(m, .entity)))
        case .stateOfAggregationSubscript: output.append(.stateOfAggregationSubscript(try go(m, .entity)))

        case .output(let follows): output += try entity(&buffer, follows: follows)
        case .entityAfterSuperscript:
            if buffer.has(.d), buffer[.d].allSatisfy({ ("0"..."9").contains($0) }) {
                let mass = buffer.take(.d)
                output += try entity(&buffer)
                buffer[.b] = mass
            } else { output += try entity(&buffer) }
            buffer[.o].append(contentsOf: m)
        case .krogerVinkSuperscript: buffer[.d] = m; buffer.kind = .krogerVink
        case .chargeOrBond:
            guard buffer.beginsWithBond else { buffer[.d] = m; return }
            output += try entity(&buffer)
            output.append(.bond("-"))
        case .minusAfterEntity(let afterSuperscript):
            try minus(m, afterSuperscript: afterSuperscript, &buffer, &output)
        case .amountToEntity: buffer[.o] = buffer.take(.a)
        case .spaceBefore(let value): buffer.spaceBefore = value
        case .beginsWithBond(let value): buffer.beginsWithBond = value
        case .parenthesis(let step): buffer.parenthesisLevel += step
        case .command(let name): output.append(.command(name, try go(m, .ce), try go(match.second, .ce)))
        case .underbrace: output.append(.underbrace(try go(m, .ce), try go(match.second, .ce)))

        case .outputText:
            if buffer.has(.text) { output.append(.text(buffer.take(.text))) }
        case .outputMath:
            if buffer.has(.o) { output.append(.math(buffer.take(.o))) }
        case .tightOperator:
            buffer[.o].append("{")
            buffer[.o].append(contentsOf: m)
            buffer[.o].append("}")
        case .outputUnits: output += try units(&buffer)
        case .outputUnit:
            let unit = buffer.take(.upright)
            if let content = try content(of: unit) { output += try go(content, .pu) } else if !unit.isEmpty { output.append(.upright(unit)) }
        case .unitExponent:
            buffer[.upright].append(contentsOf: ["^", "{"])
            buffer[.upright].append(contentsOf: m)
            buffer[.upright].append("}")
        case .outputInteger: Self.group(buffer.take(.text), fromRight: true, &output)
        case .outputFraction: Self.group(buffer.take(.text), fromRight: false, &output)
        case .scientificNumber: try number(match, isPower: false, &output)
        case .power: try number(match, isPower: true, &output)
        }
    }

    // MARK: \ce

    /// The 'output' action of ce: the entity or arrow the buffers hold.
    private mutating func entity(_ buffer: inout MhchemBuffer, follows: Int = 0) throws(MhchemError) -> [MhchemOutput] {
        defer { buffer.clear() }
        guard !buffer.has(.r) else {
            return [.arrow(buffer[.r], above: try arrowText(buffer[.rd], type: buffer[.rdt].first),
                           below: try arrowText(buffer[.rq], type: buffer[.rqt].first))]
        }
        let hasBody = buffer.has(.o) || buffer.has(.q) || buffer.has(.d)
        let hasLeft = buffer.has(.b) || buffer.has(.p)
        guard hasBody || hasLeft || buffer.has(.a) || follows > 0 else { return [] }
        var output: [MhchemOutput] = []
        if buffer.spaceBefore { output.append(.mark(.entitySpace)) }
        if !hasBody, !hasLeft, follows != 2 {
            buffer[.o] = buffer.take(.a)
        } else if !hasBody, hasLeft {
            buffer[.o] = buffer.take(.a)
            buffer[.d] = buffer.take(.b)
            buffer[.q] = buffer.take(.p)
        } else if buffer.has(.o), buffer.kind == .krogerVink {
            if try MhchemPattern.scriptOxidation.match(buffer[.d], work: &work) != nil { buffer.kind = .oxidation }
            else if !buffer.has(.q) { buffer.kind = nil }
        }
        output.append(.entity(amount: try go(buffer[.a], .amount), leftSuperscript: try go(buffer[.b], .superscript),
                              leftSubscript: try go(buffer[.p], .subscript), body: try go(buffer[.o], .entity),
                              subscript: try go(buffer[.q], .subscript),
                              superscript: try go(buffer[.d], buffer.kind == .oxidation ? .oxidation : .superscript),
                              kind: buffer.kind))
        return output
    }

    private mutating func arrowText(_ text: MhchemText, type: Unicode.Scalar?) throws(MhchemError) -> [MhchemOutput] {
        switch type {
        case "M": try go(text, .math)
        case "T": [.text(text)]
        default: try go(text, .ce)
        }
    }

    /// '- after o/d': a hyphen after an orbital or a single letter, a charge, or a bond.
    private mutating func minus(_ m: MhchemText, afterSuperscript: Bool, _ buffer: inout MhchemBuffer,
                                _ output: inout [MhchemOutput]) throws(MhchemError) {
        let body = buffer[.o]
        let orbital = try MhchemPattern.orbital.match(body, work: &work)
        let isLatin = MhchemPattern.isLowerLatinLetter(body)
        let hyphenFollows = orbital?.rest.isEmpty == true || isLatin || MhchemPattern.isLowerGreekLetter(body)
            || MhchemPattern.isMathLowerLatinLetter(body)
        if hyphenFollows {
            if isLatin, orbital == nil, ![.a, .b, .p, .d, .q].contains(where: { buffer.has($0) }) {
                buffer[.o] = ["$"] + body + ["$"]
            }
            output += try entity(&buffer)
            output.append(.mark(.hyphen))
        } else if afterSuperscript, buffer.has(.d), buffer[.d].allSatisfy({ ("0"..."9").contains($0) }) {
            buffer[.d].append(contentsOf: m)
            output += try entity(&buffer)
        } else {
            output += try entity(&buffer)
            output.append(.bond("-"))
        }
    }

    /// '1/2': 1/2, -n/2, 3/2x
    private static func simpleFraction(_ text: MhchemText) -> [MhchemOutput] {
        var output: [MhchemOutput] = [], text = text
        if let sign = text.first, sign == "+" || sign == "-" { output.append(.tex([sign])); text = text.dropFirst() }
        let parts = text.split(separator: "/", maxSplits: 1)
        guard parts.count == 2, let numerator = parts.first, let rest = parts.last else { return output }
        let denominator = rest.prefix { ("0"..."9").contains($0) }
        output.append(.fraction(numerator.filter { $0 != "$" }[...], denominator))
        let variable = rest.dropFirst(denominator.count).filter { $0 != "$" }
        if !variable.isEmpty { output.append(.math(variable[...])) }
        return output
    }

    // MARK: \pu

    /// The content of a text that is one braced group.
    private mutating func content(of text: MhchemText) throws(MhchemError) -> MhchemText? {
        guard let match = try MhchemPattern.groupContent.match(text, work: &work), match.rest.isEmpty else { return nil }
        return match.text
    }

    private mutating func units(_ buffer: inout MhchemBuffer) throws(MhchemError) -> [MhchemOutput] {
        defer { buffer.clear() }
        let numerator = Self.degrees(try content(of: buffer[.d]) ?? buffer[.d])
        let denominator = Self.degrees(try content(of: buffer[.q]) ?? buffer[.q])
        if denominator.isEmpty { return try go(numerator, .unit) }
        let above = try go(numerator, .pu), below = try go(denominator, .pu)
        if buffer[.o].count == 2 { return [.unitFraction(above, below)] } // the operator is //
        return above + [.mark(above.count > 1 || below.count > 1 ? .spacedSlash : .slash)] + below
    }

    /// °C, ^oC and ^{o}C, and the same with F, as {}^{\circ}C.
    private static func degrees(_ text: MhchemText) -> MhchemText {
        var output: MhchemText = [], index = text.startIndex
        while index < text.endIndex {
            let rest = text[index...]
            if let spelling = ["\u{B0}", "^o", "^{o}"].first(where: { rest.starts(with: $0.unicodeScalars) }),
               let scale = rest.dropFirst(spelling.unicodeScalars.count).first, scale == "C" || scale == "F" {
                output.append(contentsOf: "{}^{\\circ}".unicodeScalars)
                output.append(scale)
                index += spelling.unicodeScalars.count + 1
            } else { output.append(text[index]); index += 1 }
        }
        return output
    }

    /// 'enumber' and 'number^': a sign, a number and a power.
    private mutating func number(_ match: MhchemMatch, isPower: Bool, _ output: inout [MhchemOutput]) throws(MhchemError) {
        let texts = match.texts, sign = match.text, mantissa = match.second
        if sign.starts(with: "+-".unicodeScalars) || sign.starts(with: "+/-".unicodeScalars) {
            output.append(.tex(ArraySlice("\\pm ".unicodeScalars)))
        } else if !sign.isEmpty { output.append(.tex(sign)) }
        func power(_ base: String, _ exponent: MhchemText) {
            output.append(.tex(ArraySlice((base + "^{").unicodeScalars) + exponent + ["}"]))
        }
        if isPower {
            output += try go(mantissa, .unitNumber)
            power("", texts[2])
            return
        }
        let hasPower = texts.count == 6
        if !mantissa.isEmpty {
            output += try go(mantissa, .unitNumber)
            if let uncertainty = texts.dropFirst(2).first, !uncertainty.isEmpty {
                if uncertainty.contains(where: { $0 == "," || $0 == "." }) { output += try go(uncertainty, .unitNumber) }
                else { output.append(.tex(uncertainty)) }
            }
            if hasPower {
                // 1e3 and 1*10^3 take a dot, 1E3 and 1x10^3 a cross.
                let isDot = texts[4].isEmpty ? texts[3].first == "e" : texts[4].first == "*"
                output.append(.mark(isDot ? .dot : .times))
            }
        }
        if hasPower { power("10", texts[5]) }
    }

    /// The digits in groups of three when there are more than four.
    private static func group(_ digits: MhchemText, fromRight: Bool, _ output: inout [MhchemOutput]) {
        guard digits.count > 4 else { output.append(.tex(digits)); return }
        var rest = digits, size = fromRight && !digits.count.isMultiple(of: 3) ? digits.count % 3 : 3
        while true {
            output.append(.tex(rest.prefix(size)))
            rest = rest.dropFirst(size)
            size = 3
            if rest.isEmpty { return }
            output.append(.mark(.thousandsSeparator))
        }
    }

    private static func string(_ text: MhchemText) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: text)
        return String(view)
    }
}

/// The transition tables of mhchem.js, row by row: patterns, the states they
/// apply in (`*` for all), actions and next state.
enum MhchemTables {
    static let transitions: [MhchemMachine: [String: [MhchemTransition]]] = Dictionary(
        uniqueKeysWithValues: MhchemMachine.allCases.map { ($0, table(rows($0))) })

    private struct Row {
        let patterns: [MhchemPattern], states: [String], actions: [MhchemAction], next: String?
        let revisit: Bool, toContinue: Bool
        init(_ patterns: MhchemPattern..., in states: String, do actions: [MhchemAction] = [], next: String? = nil,
             revisit: Bool = false, toContinue: Bool = false) {
            self.patterns = patterns
            self.states = states.split(separator: "|").map(String.init)
            self.actions = actions; self.next = next
            self.revisit = revisit; self.toContinue = toContinue
        }
    }

    /// createTransitions: a row for `*` applies in every state the table names.
    private static func table(_ rows: [Row]) -> [String: [MhchemTransition]] {
        var table: [String: [MhchemTransition]] = [:]
        for state in rows.flatMap(\.states) { table[state] = [] }
        for row in rows {
            for state in row.states {
                for pattern in row.patterns {
                    let transition = MhchemTransition(pattern: pattern, actions: row.actions, next: row.next,
                                                      revisit: row.revisit, toContinue: row.toContinue)
                    for name in state == "*" ? Array(table.keys) : [state] { table[name]?.append(transition) }
                }
            }
        }
        return table
    }

    private static func rows(_ machine: MhchemMachine) -> [Row] {
        switch machine {
        case .ce: ce
        case .amount: amount
        case .entity: entity
        case .text: text
        case .subscript: `subscript`
        case .superscript: superscript
        case .oxidation: oxidation
        case .math: math(tight: false)
        case .tightMath: math(tight: true)
        case .decimal: decimal
        case .pu: pu
        case .unit: unit
        case .unitNumber: unitNumber
        }
    }

    private static let ce: [Row] = ceOperators + ceEntities + ceCommands

    private static let ceOperators: [Row] = [
        Row(.empty, in: "*", do: [.output(0)]),
        Row(.any, in: "0|1|2", do: [.beginsWithBond(false)], revisit: true, toContinue: true),
        Row(.oxidation, in: "0", do: [.groupedOxidation]),
        Row(.arrowTextType, in: "r", do: [.set(.rdt)], next: "rt"),
        Row(.arrowTextType, in: "rd", do: [.set(.rqt)], next: "rdt"),
        Row(.arrowUpDown, in: "0|1|2|as", do: [.spaceBefore(false), .output(0), .mathOperator(nil)], next: "1"),
        Row(.uprightEntity, in: "0|1|2", do: [.append(.o), .output(0)], next: "1"),
        Row(.orbital, in: "0|1|2|3", do: [.append(.o)], next: "o"),
        Row(.arrow, in: "0|1|2|3", do: [.set(.r)], next: "r"),
        Row(.arrow, in: "a|as", do: [.output(0), .set(.r)], next: "r"),
        Row(.arrow, in: "*", do: [.output(0), .set(.r)], next: "r"),
        Row(.plus, in: "o", do: [.krogerVinkSuperscript], next: "d"),
        Row(.plus, in: "d|D", do: [.append(.d)], next: "d"),
        Row(.plus, in: "q", do: [.append(.d)], next: "qd"),
        Row(.plus, in: "qd|qD", do: [.append(.d)], next: "qd"),
        Row(.plus, in: "dq", do: [.output(0), .append(.d)], next: "d"),
        Row(.plus, in: "3", do: [.spaceBefore(false), .output(0), .mathOperator(nil)], next: "0"),
        Row(.amount, in: "0|2", do: [.append(.a)], next: "a"),
        Row(.plusMinus, in: "0|1|2|a|as", do: [.spaceBefore(false), .output(0), .mathOperator("\\pm")], next: "0"),
        Row(.mathOperator, in: "0|1|2|a|as", do: [.spaceBefore(false), .output(0), .mathOperator(nil)], next: "0"),
        Row(.finalMinus, in: "o|q", do: [.chargeOrBond, .output(0)], next: "qd"),
        Row(.finalMinus, in: "d", do: [.append(.d)], next: "d"),
        Row(.finalMinus, in: "D", do: [.output(0), .bond("-")], next: "3"),
        Row(.finalMinus, in: "q", do: [.append(.d)], next: "qd"),
        Row(.finalMinus, in: "qd", do: [.append(.d)], next: "qd"),
        Row(.finalMinus, in: "qD|dq", do: [.output(0), .bond("-")], next: "3"),
        Row(.minusBeforeDigit, in: "3|o", do: [.output(0), .insert(.hyphen)], next: "3"),
        Row(.orbitalOverlap, in: "o", do: [.output(0), .insert(.hyphen)], next: "2"),
        Row(.orbitalOverlap, in: "d", do: [.output(0), .insert(.hyphen)], next: "2"),
        Row(.minus, in: "0|1|2", do: [.output(1), .beginsWithBond(true), .bond("-")], next: "3"),
        Row(.minus, in: "3", do: [.bond("-")]),
        Row(.minus, in: "a", do: [.output(0), .insert(.hyphen)], next: "2"),
        Row(.minus, in: "as", do: [.output(2), .bond("-")], next: "3"),
        Row(.minus, in: "b", do: [.append(.b)]),
        Row(.minus, in: "o", do: [.minusAfterEntity(afterSuperscript: false)], next: "2"),
        Row(.minus, in: "q", do: [.minusAfterEntity(afterSuperscript: false)], next: "2"),
        Row(.minus, in: "d|qd|dq", do: [.minusAfterEntity(afterSuperscript: true)], next: "2"),
        Row(.minus, in: "D|qD|p", do: [.output(0), .bond("-")], next: "3")
    ]

    private static let ceEntities: [Row] = [
        Row(.amount, in: "1|3", do: [.append(.a)], next: "a"),
        Row(.letters, in: "0|1|2|3|a|as|b|p|bp|o", do: [.append(.o)], next: "o"),
        Row(.letters, in: "q|dq", do: [.output(0), .append(.o)], next: "o"),
        Row(.letters, in: "d|D|qd|qD", do: [.entityAfterSuperscript], next: "o"),
        Row(.digits, in: "o", do: [.append(.q)], next: "q"),
        Row(.digits, in: "d|D", do: [.append(.q)], next: "dq"),
        Row(.digits, in: "q", do: [.output(0), .append(.o)], next: "o"),
        Row(.digits, in: "a", do: [.append(.o)], next: "o"),
        Row(.spaceBeforeCapital, in: "b|p|bp"),
        Row(.space, in: "0", do: [.spaceBefore(false)]),
        Row(.space, in: "a", next: "as"),
        Row(.space, in: "1|2", do: [.spaceBefore(true)]),
        Row(.space, in: "r|rt|rd|rdt|rdq", do: [.output(0)], next: "0"),
        Row(.space, in: "*", do: [.output(0), .spaceBefore(true)], next: "1"),
        Row(.firstLevelEscape, in: "1|2", do: [.output(0), .firstLevelEscape]),
        Row(.firstLevelEscape, in: "*", do: [.output(0), .firstLevelEscape], next: "0"),
        Row(.bracketContent, in: "r|rt", do: [.set(.rd)], next: "rd"),
        Row(.bracketContent, in: "rd|rdt", do: [.set(.rq)], next: "rdq"),
        Row(.ellipsis, in: "o|d|D|dq|qd|qD", do: [.output(0), .bond("...")], next: "3"),
        Row(.ellipsis, in: "*", do: [.output(1), .insert(.ellipsis)], next: "1"),
        Row(.dotAndSpace, .starAndSpace, in: "*", do: [.output(0), .insert(.additionCompound)], next: "1"),
        Row(.stateOfAggregation, in: "*", do: [.output(0), .stateOfAggregation], next: "1"),
        Row(.open, in: "a|as|o", do: [.append(.o), .output(0), .parenthesis(1)], next: "2"),
        Row(.open, in: "0|1|2|3", do: [.append(.o), .output(0), .parenthesis(1)], next: "2"),
        Row(.open, in: "*", do: [.output(0), .append(.o), .output(0), .parenthesis(1)], next: "2"),
        Row(.close, in: "0|1|2|3|b|p|bp|o", do: [.append(.o), .parenthesis(-1)], next: "o"),
        Row(.close, in: "a|as|d|D|q|qd|qD|dq", do: [.output(0), .append(.o), .parenthesis(-1)], next: "o"),
        Row(.commaAndSpace, in: "*", do: [.output(0), .comma], next: "0"),
        Row(.strayScript, in: "*"),
        Row(.superscriptGroup, .superscriptMath, in: "0|1|2|as", do: [.append(.b)], next: "b"),
        Row(.superscriptGroup, .superscriptMath, in: "p", do: [.append(.b)], next: "bp"),
        Row(.superscriptGroup, .superscriptMath, in: "3|o", do: [.krogerVinkSuperscript], next: "D"),
        Row(.superscriptGroup, .superscriptMath, in: "q", do: [.append(.d)], next: "qD"),
        Row(.superscriptGroup, .superscriptMath, in: "d|D|qd|qD|dq", do: [.output(0), .append(.d)], next: "D"),
        superscriptRow("0|1|2|as", [.append(.b)], "b"),
        superscriptRow("p", [.append(.b)], "bp"),
        superscriptRow("3|o", [.krogerVinkSuperscript], "d"),
        superscriptRow("q", [.append(.d)], "qd"),
        superscriptRow("d|qd|D|qD", [.append(.d)], nil),
        superscriptRow("dq", [.output(0), .append(.d)], "d"),
        Row(.subscriptStateOfAggregation, in: "d|D|q|qd|qD|dq", do: [.output(0), .append(.q)], next: "q"),
        subscriptRow("0|1|2|as", [.append(.p)], "p"),
        subscriptRow("b", [.append(.p)], "bp"),
        subscriptRow("3|o", [.append(.q)], "q"),
        subscriptRow("d|D", [.append(.q)], "dq"),
        subscriptRow("q|qd|qD|dq", [.output(0), .append(.q)], "q")
    ]
    private static func superscriptRow(_ states: String, _ actions: [MhchemAction], _ next: String?) -> Row {
        Row(.superscriptCharacter, .superscriptCommand2, .superscriptCommand1, .superscriptCommand, .prime,
            in: states, do: actions, next: next)
    }
    private static func subscriptRow(_ states: String, _ actions: [MhchemAction], _ next: String?) -> Row {
        Row(.subscriptGroup, .subscriptMath, .subscriptCharacter, .subscriptCommand2, .subscriptCommand1, .subscriptCommand,
            in: states, do: actions, next: next)
    }

    private static let ceCommands: [Row] = [
        Row(.comparison, in: "0|1|2|3|a|as|o|q|d|D|qd|qD|dq", do: [.output(2), .bond(nil)], next: "3"),
        Row(.hash, in: "0|1|2|3|a|as|o", do: [.output(2), .bond("#")], next: "3"),
        Row(.emptyGroup, in: "*", do: [.output(1)], next: "1"),
        Row(.group, in: "0|1|2|3|a|as|b|p|bp", do: [.append(.o)], next: "o"),
        Row(.group, in: "o|d|D|q|qd|qD|dq", do: [.output(0), .append(.o)], next: "o"),
        Row(.math, in: "a", do: [.append(.a)]),
        Row(.math, in: "0|1|2|3|as|b|p|bp|o", do: [.append(.o)], next: "o"),
        Row(.math, in: "as|o", do: [.append(.o)]),
        Row(.math, in: "q|d|D|qd|qD|dq", do: [.output(0), .append(.o)], next: "o"),
        Row(.bond, in: "*", do: [.output(2), .bond(nil)], next: "3"),
        Row(.fraction, in: "*", do: [.output(1), .command("\\frac")], next: "3"),
        Row(.overset, in: "*", do: [.output(2), .command("\\overset")], next: "3"),
        Row(.underset, in: "*", do: [.output(2), .command("\\underset")], next: "3"),
        Row(.underbrace, in: "*", do: [.output(2), .underbrace], next: "3"),
        Row(.colorGroup, .colorCommandGroup, in: "*", do: [.output(2), .color(.ce)], next: "3"),
        Row(.colorSwitch, in: "*", do: [.output(2), .colorSwitch]),
        Row(.nested, in: "*", do: [.output(2), .parse(.ce)], next: "3"),
        Row(.spacingCommand, in: "*", do: [.output(1), .copy], next: "1"),
        Row(.command2, .command1, .command, in: "0|1|2|3|a|as|b|p|bp|o|c0", do: [.append(.o), .output(0)], next: "3"),
        Row(.command2, .command1, .command, in: "*", do: [.output(0), .append(.o), .output(0)], next: "3"),
        Row(.others, in: "*", do: [.output(1), .copy], next: "3"),
        Row(.any, in: "a", do: [.amountToEntity], next: "o", revisit: true),
        Row(.any, in: "as", do: [.output(0), .spaceBefore(true)], next: "1", revisit: true),
        Row(.any, in: "r|rt|rd|rdt|rdq", do: [.output(0)], next: "0", revisit: true),
        Row(.any, in: "*", do: [.output(0), .copy], next: "3")
    ]

    private static let amount: [Row] = [
        Row(.empty, in: "*"),
        Row(.simpleFraction, in: "0", do: [.simpleFraction]),
        Row(.any, in: "0", next: "1", revisit: true),
        Row(.mathContent, in: "*", do: [.parse(.tightMath)], next: "1"),
        Row(.comma, in: "*", do: [.insert(.decimalComma)]),
        Row(.any, in: "*", do: [.copy])
    ]
    private static let entity: [Row] = [
        Row(.empty, in: "*"),
        Row(.simpleFraction, in: "0", do: [.simpleFraction]),
        Row(.any, in: "0", next: "1", revisit: true),
        Row(.letters, in: "*", do: [.upright]),
        Row(.circa, in: "*", do: [.insert(.circa)]),
        Row(.command2, .command1, .command, in: "*", do: [.copy]),
        Row(.groupedMathContent, .mathContent, in: "*", do: [.parse(.math)]),
        Row(.groupContent, in: "*", do: [.groupedText]),
        Row(.any, in: "*", do: [.copy])
    ]
    private static let text: [Row] = [
        Row(.empty, in: "*", do: [.outputText]),
        Row(.group, in: "*", do: [.append(.text)]),
        Row(.groupedMathContent, .mathContent, in: "*", do: [.parse(.math)]),
        Row(.greek, in: "*", do: [.outputText, .upright]),
        Row(.spacingCommand, .command2, .command1, .command, in: "*", do: [.outputText, .copy]),
        Row(.any, in: "*", do: [.append(.text)])
    ]
    private static let `subscript`: [Row] = [
        Row(.empty, in: "*"),
        Row(.stateOfAggregation, in: "*", do: [.stateOfAggregationSubscript]),
        Row(.lastI, in: "0", next: "!f", revisit: true),
        Row(.krogerVinkLetters, in: "0", do: [.upright], next: "0"),
        Row(.formula, in: "0", next: "f", revisit: true),
        Row(.simpleFraction, in: "0", do: [.simpleFraction]),
        Row(.any, in: "0", next: "!f", revisit: true),
        Row(.groupedMathContent, .mathContent, in: "*", do: [.parse(.math)]),
        Row(.groupContent, in: "*", do: [.parse(.text)]),
        Row(.lowercase, in: "f", do: [.parse(.math)]),
        Row(.letters, in: "*", do: [.upright]),
        Row(.number, in: "*", do: [.parse(.decimal)]),
        Row(.comma, in: "*", do: [.enumerationComma])
    ] + scriptCommands(.subscript)
    private static let superscript: [Row] = [
        Row(.empty, in: "*"),
        Row(.lastX, in: "0", next: "!f", revisit: true),
        Row(.formula, in: "0", next: "f", revisit: true),
        Row(.any, in: "0", next: "!f", revisit: true),
        Row(.numberWithLeadingDigit, in: "*", do: [.parse(.decimal)]),
        Row(.dot, in: "*", do: [.insert(.electronDot)]),
        Row(.lowercase, in: "f", do: [.parse(.math)]),
        Row(.x, in: "*", do: [.insert(.krogerVinkX)]),
        Row(.letters, in: "*", do: [.upright]),
        Row(.prime, in: "*", do: [.insert(.prime)]),
        Row(.groupedMathContent, .mathContent, in: "*", do: [.parse(.math)]),
        Row(.groupContent, in: "*", do: [.parse(.text)])
    ] + scriptCommands(.superscript)
    private static func scriptCommands(_ machine: MhchemMachine) -> [Row] {
        [Row(.colorGroup, .colorCommandGroup, in: "*", do: [.color(machine)]),
         Row(.colorSwitch, in: "*", do: [.colorSwitch]),
         Row(.nested, in: "*", do: [.parse(.ce)]),
         Row(.spacingCommand, .command2, .command1, .command, in: "*", do: [.copy]),
         Row(.any, in: "*", do: [.copy])]
    }
    private static let oxidation: [Row] = [
        Row(.empty, in: "*"),
        Row(.romanNumeral, in: "*", do: [.upright]),
        Row(.groupedMathContent, .mathContent, in: "*", do: [.parse(.math)]),
        Row(.any, in: "*", do: [.copy])
    ]
    private static func math(tight: Bool) -> [Row] {
        [Row(.empty, in: "*", do: [.outputMath]),
         Row(.nested, in: "*", do: [.outputMath, .parse(.ce)]),
         Row(.group, .spacingCommand, .command2, .command1, .command, in: "*", do: [.append(.o)])]
            + (tight ? [Row(.minus, .plus, in: "*", do: [.tightOperator])] : [])
            + [Row(.any, in: "*", do: [.append(.o)])]
    }
    private static let decimal: [Row] = [
        Row(.empty, in: "*"),
        Row(.comma, in: "*", do: [.insert(.decimalComma)]),
        Row(.any, in: "*", do: [.copy])
    ]

    private static let pu: [Row] = [
        Row(.empty, in: "*", do: [.outputUnits]),
        Row(.lastSpace, in: "*", do: [.outputUnits, .insert(.entitySpace)]),
        Row(.open, .close, in: "0|a", do: [.copy]),
        Row(.power, in: "0", do: [.power], next: "a"),
        Row(.scientificNumber, in: "0", do: [.scientificNumber], next: "a"),
        Row(.space, in: "0|a"),
        Row(.plusMinus, in: "0|a", do: [.mathOperator("\\pm")], next: "0"),
        Row(.mathOperator, in: "0|a", do: [.copy], next: "0"),
        Row(.doubleSlash, in: "d", do: [.append(.o)], next: "/"),
        Row(.slash, in: "d", do: [.append(.o)], next: "/"),
        Row(.group, .any, in: "0|d", do: [.append(.d)], next: "d"),
        Row(.group, .any, in: "a", do: [.insert(.entitySpace), .append(.d)], next: "d"),
        Row(.group, .any, in: "/|q", do: [.append(.q)], next: "q")
    ]
    private static let unit: [Row] = [
        Row(.empty, in: "*", do: [.outputUnit]),
        Row(.times, in: "*", do: [.outputUnit, .insert(.tightDot)], next: "0"),
        Row(.command, in: "*", do: [.append(.upright)]),
        Row(.space, in: "*", do: [.outputUnit, .insert(.unitSpace)], next: "0"),
        Row(.superscriptGroup, .superscriptInteger, in: "1", do: [.unitExponent]),
        Row(.number, in: "0", do: [.append(.upright)], next: "0"),
        Row(.number, in: "1", do: [.unitExponent], next: "0"),
        Row(.group, .any, in: "*", do: [.append(.upright)], next: "1")
    ]
    private static let unitNumber: [Row] = [
        Row(.empty, in: "0", do: [.outputInteger]),
        Row(.empty, in: "o", do: [.outputFraction]),
        Row(.comma, in: "0", do: [.outputInteger, .insert(.decimalComma)], next: "o"),
        Row(.dot, in: "0", do: [.outputInteger, .copy], next: "o"),
        Row(.any, in: "*", do: [.append(.text)])
    ]
}
