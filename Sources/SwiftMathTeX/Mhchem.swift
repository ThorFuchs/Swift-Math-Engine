/*
 Swift port of KaTeX's mhchem extension, contrib/mhchem/mhchem.js of KaTeX
 0.19.1 (ThirdParty/KaTeX-0.19.1/Source/contrib/mhchem), which is mhchem 3.3.0.
 Its own notice:

 KaTeX mhchem.js
 This file implements a KaTeX version of mhchem version 3.3.0.
 It is adapted from MathJax/extensions/TeX/mhchem.js.
 This code, as other KaTeX code, is released under the MIT license.

 MathJax/extensions/TeX/mhchem.js
 Implements the \ce command for handling chemical formulas from the mhchem
 LaTeX package.
 Copyright (c) 2011-2015 The MathJax Consortium
 Copyright (c) 2015-2018 Martin Hensel
 Licensed under the Apache License, Version 2.0 (the "License");
 you may not use this file except in compliance with the License.
 You may obtain a copy of the License at
     http://www.apache.org/licenses/LICENSE-2.0
 Unless required by applicable law or agreed to in writing, software
 distributed under the License is distributed on an "AS IS" BASIS,
 WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 See the License for the specific language governing permissions and
 limitations under the License.

 Changed for Swift: patterns are matched by hand instead of with regular
 expressions, and the nesting, the work and the length of the result are bounded.
 */

import SwiftMathModel

/// Why \ce or \pu cannot be read.
enum MhchemError: Error, Equatable {
    case invalid(String)
    case exhausted
}

/// \ce and \pu: the argument in mhchem's notation, as the TeX that draws it.
enum Mhchem {
    enum Command: String, CaseIterable {
        case ce = "\\ce"
        case pu = "\\pu"
    }

    /// \ce{…} in \ce{…} and the like nest at most this deep: a level takes
    /// several stack frames, on threads whose stack may be small.
    static let nestingLimit = 24

    /// The TeX for `argument`, of at most `limit` UTF-8 bytes.
    static func tex(_ argument: String, command: Command, limit: Int) throws(MhchemError) -> String {
        var parser = MhchemParser()
        let output = try parser.parse(ArraySlice(argument.unicodeScalars), as: command == .ce ? .ce : .pu)
        return try MhchemTeXWriter(limit: limit).formula(output)
    }
}

extension Mhchem.Command {
    /// The spellings of the tokens that stand for the command and `argument`.
    /// A failure is reported at `site`, the command.
    func tokens(for argument: String, site: Range<Int>, budgets: EngineBudgets) throws -> [String] {
        let exhausted = TeXFailure(code: .resourceExhausted, message: rawValue + " is too long or nested too deeply", range: site)
        do {
            let tex = try Mhchem.tex(argument, command: self, limit: budgets.sourceBytes)
            let lexer = TeXLexer(bytes: Array(tex.utf8), tokenBudget: budgets.tokens)
            return try lexer.scan().map { lexer.spelling($0) }
        } catch MhchemError.invalid(let message) {
            throw TeXFailure(code: .invalidSyntax, message: rawValue + ": " + message, range: site)
        } catch MhchemError.exhausted {
            throw exhausted
        } catch let failure as TeXFailure {
            throw failure.code == .resourceExhausted ? exhausted
                : TeXFailure(code: failure.code, message: rawValue + ": " + failure.message, range: site)
        }
    }
}

extension TeXToken {
    /// Whether the source has a space here that the token's spelling does not
    /// show: after a control word, or a second one after a space. mhchem reads
    /// spaces, and mhchem.js restores one from the positions of the tokens. It
    /// also adds one where a macro's argument begins, which this does not copy.
    var hasUnreadSpace: Bool { isSpace ? range.count > 1 : range.upperBound > spellingRange.upperBound }
}

/// What the parser hands to the writer; the cases are mhchem.js's `type_`.
indirect enum MhchemOutput {
    case tex(MhchemText)
    /// An entity with what stands around it: amount, left superscript and
    /// subscript, the entity itself, right subscript and superscript.
    case entity(amount: [MhchemOutput], leftSuperscript: [MhchemOutput], leftSubscript: [MhchemOutput],
                body: [MhchemOutput], subscript: [MhchemOutput], superscript: [MhchemOutput], kind: MhchemScriptKind?)
    case upright(MhchemText) // rm, roman numeral
    case text(MhchemText)
    case stateOfAggregation([MhchemOutput])
    case stateOfAggregationSubscript([MhchemOutput])
    case bond(String)
    case fraction(MhchemText, MhchemText)
    case unitFraction([MhchemOutput], [MhchemOutput])
    case math(MhchemText)
    /// \frac, \overset or \underset with its two arguments
    case command(String, [MhchemOutput], [MhchemOutput])
    case underbrace([MhchemOutput], [MhchemOutput])
    case color(MhchemText, [MhchemOutput])
    case colorSwitch(MhchemText)
    case arrow(MhchemText, above: [MhchemOutput], below: [MhchemOutput])
    case mathOperator(String)
    case firstLevelEscape(MhchemText)
    case comma(MhchemText, space: Int)
    case mark(MhchemMark)
}

/// Fixed pieces of TeX.
enum MhchemMark: String {
    case entitySpace = "~" // entitySkip, pu-space-1
    case unitSpace = "\\mkern3mu " // pu-space-2
    case thousandsSeparator = "\\mkern2mu "
    case decimalComma = "{,}"
    case hyphen = "\\text{-}"
    case additionCompound = "\\,{\\cdot}\\,"
    case electronDot = "\\mkern1mu \\bullet\\mkern1mu "
    case krogerVinkX = "{\\times}"
    case prime = "\\prime "
    case dot = "\\cdot "
    case tightDot = "\\mkern1mu{\\cdot}\\mkern1mu "
    case times = "\\times "
    case circa = "{\\sim}"
    case ellipsis = "\\ldots "
    case slash = "/"
    case spacedSlash = "\\,/\\,"
}

/// How the scripts of an entity are set: 'kv' (Kröger-Vink notation) one
/// above the other, otherwise one after the other.
enum MhchemScriptKind {
    case krogerVink
    case oxidation
}

/// texify in mhchem.js: the parser's output as TeX.
struct MhchemTeXWriter {
    let limit: Int

    /// The whole formula, in a group unless it holds `&`, `\\` or \hline.
    func formula(_ output: [MhchemOutput]) throws(MhchemError) -> String {
        let tex = try write(output)
        let escapes = output.contains { if case .firstLevelEscape = $0 { true } else { false } }
        return tex.isEmpty || escapes ? tex : "{" + tex + "}"
    }

    private func write(_ output: [MhchemOutput]) throws(MhchemError) -> String {
        var tex = ""
        for item in output {
            tex += try write(item)
            guard tex.utf8.count <= limit else { throw .exhausted }
        }
        return tex
    }

    private static func string(_ text: MhchemText) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: text)
        return String(view)
    }
    private static func inEveryStyle(_ fraction: String) -> String {
        "\\mathchoice{\\textstyle" + fraction + "}{" + fraction + "}{" + fraction + "}{" + fraction + "}"
    }
    private static func signsGrouped(_ tex: String) -> String {
        tex.hasPrefix("+") || tex.hasPrefix("-") ? "{" + tex + "}" : tex
    }

    private func write(_ item: MhchemOutput) throws(MhchemError) -> String {
        switch item {
        case .tex(let text): return Self.string(text)
        case .entity(let amount, let leftSuperscript, let leftSubscript, let body, let `subscript`, let superscript, let kind):
            let a = try write(amount), b = try write(leftSuperscript), p = try write(leftSubscript)
            let o = try write(body), q = try write(`subscript`), d = try write(superscript)
            var tex = ""
            if !a.isEmpty { tex += Self.signsGrouped(a) + "\\," }
            if !b.isEmpty || !p.isEmpty {
                tex += "{\\vphantom{X}}^{\\hphantom{" + b + "}}_{\\hphantom{" + p + "}}"
                tex += "{\\vphantom{X}}^{\\smash[t]{\\vphantom{2}}\\mathllap{" + b + "}}"
                tex += "_{\\vphantom{2}\\mathllap{\\smash[t]{" + p + "}}}"
            }
            tex += Self.signsGrouped(o)
            let strut = "{\\vphantom{X}}"
            let upper = d.isEmpty ? "" : "^{" + d + "}", lower = q.isEmpty ? "" : "_{\\smash[t]{" + q + "}}"
            switch kind {
            case .krogerVink:
                if !upper.isEmpty || !lower.isEmpty { tex += strut + upper + lower }
            case .oxidation:
                for script in [upper, lower] where !script.isEmpty { tex += strut + script }
            case nil:
                for script in [lower, upper] where !script.isEmpty { tex += strut + script }
            }
            return tex
        case .upright(let text): return "\\mathrm{" + Self.string(text) + "}"
        case .text(let text):
            guard text.contains(where: { $0 == "^" || $0 == "_" }) else { return "\\text{" + Self.string(text) + "}" }
            // The first space and the first hyphen, as in mhchem.js.
            var tex: [String] = text.map { String($0) }
            if let space = tex.firstIndex(of: " ") { tex[space] = "~" }
            if let hyphen = tex.firstIndex(of: "-") { tex[hyphen] = "\\text{-}" }
            return "\\mathrm{" + tex.joined() + "}"
        case .stateOfAggregation(let state): return try "\\mskip2mu " + write(state)
        case .stateOfAggregationSubscript(let state): return try "\\mskip1mu " + write(state)
        case .bond(let kind):
            guard let bond = Self.bonds[kind] else { throw .invalid("Unknown bond type (" + kind + ")") }
            return bond
        case .fraction(let numerator, let denominator):
            return Self.inEveryStyle("\\frac{" + Self.string(numerator) + "}{" + Self.string(denominator) + "}")
        case .unitFraction(let numerator, let denominator):
            return try Self.inEveryStyle("\\frac{" + write(numerator) + "}{" + write(denominator) + "}")
        case .math(let text): return Self.string(text) + " "
        case .command(let name, let first, let second):
            return try name + "{" + write(first) + "}{" + write(second) + "}"
        case .underbrace(let body, let label):
            return try "\\underbrace{" + write(body) + "}_{" + write(label) + "}"
        case .color(let color, let body):
            return try "{\\color{" + Self.string(color) + "}{" + write(body) + "}}"
        case .colorSwitch(let color): return "\\color{" + Self.string(color) + "}"
        case .arrow(let arrow, let above, let below):
            guard let name = Self.arrows[Self.string(arrow)] else { throw .invalid("Unknown arrow") }
            let over = try write(above), under = try write(below)
            return name + (under.isEmpty ? "" : "[{" + under + "}]") + "{" + over + "}"
        case .mathOperator(let name):
            guard let tex = Self.operators[name] else { throw .invalid("Unknown operator (" + name + ")") }
            return tex
        case .firstLevelEscape(let text): return Self.string(text) + " "
        case .comma(let text, let space): return "{" + Self.string(text) + "}\\mkern\(space)mu "
        case .mark(let mark): return mark.rawValue
        }
    }

    private static let arrows: [String: String] = [
        "->": "\\xrightarrow", "\u{2192}": "\\xrightarrow", "\u{27F6}": "\\xrightarrow", "<-": "\\xleftarrow",
        "<->": "\\xleftrightarrow", "<-->": "\\xrightleftarrows", "<=>": "\\xrightleftharpoons",
        "\u{21CC}": "\\xrightleftharpoons", "<=>>": "\\xrightequilibrium", "<<=>": "\\xleftequilibrium"]
    private static let bonds: [String: String] = [
        "-": "{-}", "1": "{-}", "=": "{=}", "2": "{=}", "#": "{\\equiv}", "3": "{\\equiv}", "~": "{\\tripledash}",
        "~-": "{\\mathrlap{\\raisebox{-.1em}{$-$}}\\raisebox{.1em}{$\\tripledash$}}",
        "~=": "{\\mathrlap{\\raisebox{-.2em}{$-$}}\\mathrlap{\\raisebox{.2em}{$\\tripledash$}}-}",
        "~--": "{\\mathrlap{\\raisebox{-.2em}{$-$}}\\mathrlap{\\raisebox{.2em}{$\\tripledash$}}-}",
        "-~-": "{\\mathrlap{\\raisebox{-.2em}{$-$}}\\mathrlap{\\raisebox{.2em}{$-$}}\\tripledash}",
        "...": "{{\\cdot}{\\cdot}{\\cdot}}", "....": "{{\\cdot}{\\cdot}{\\cdot}{\\cdot}}",
        "->": "{\\rightarrow}", "<-": "{\\leftarrow}", "<": "{<}", ">": "{>}"]
    private static let operators: [String: String] = [
        "+": " {}+{} ", "-": " {}-{} ", "=": " {}={} ", "<": " {}<{} ", ">": " {}>{} ", "<<": " {}\\ll{} ",
        ">>": " {}\\gg{} ", "\\pm": " {}\\pm{} ", "\\approx": " {}\\approx{} ", "$\\approx$": " {}\\approx{} ",
        "v": " \\downarrow{} ", "(v)": " \\downarrow{} ", "^": " \\uparrow{} ", "(^)": " \\uparrow{} "]
}
