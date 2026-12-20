import XCTest
import SwiftMathLanguageService

final class MathLanguageServiceTests: XCTestCase {
    private let service = MathLanguageService()

    // MARK: Command table

    func testTableHoldsKaTeXCommandsAndEnvironments() throws {
        XCTAssertGreaterThan(MathLanguageService.commands.count, 1_000)
        let frac = try XCTUnwrap(MathLanguageService.command(named: #"\frac"#))
        XCTAssertEqual(frac.kind, .function)
        XCTAssertEqual(frac.arguments, 2)
        XCTAssertEqual(frac.section, "Fractions and Binomials")
        XCTAssertEqual(frac.signature.label, #"\frac{#1}{#2}"#)
        let sqrt = try XCTUnwrap(MathLanguageService.command(named: #"\sqrt"#))
        XCTAssertEqual(sqrt.optionalArguments, 1)
        XCTAssertEqual(sqrt.signature.label, #"\sqrt[#1]{#2}"#)
        XCTAssertEqual(sqrt.signature.parameters.map { Array(sqrt.signature.label.utf16)[$0].count }, [2, 2])
        let leq = try XCTUnwrap(MathLanguageService.command(named: #"\leq"#))
        XCTAssertEqual(leq.character, "≤")
        XCTAssertEqual(leq.symbolClass, "rel")
        XCTAssertEqual(MathLanguageService.command(named: #"\label"#)?.kind, .unsupported)
        XCTAssertEqual(MathLanguageService.command(named: #"\operatorname"#)?.arguments, 1)
        XCTAssertTrue(MathLanguageService.command(named: #"\text"#)?.isText ?? false)
        XCTAssertTrue(MathLanguageService.environments.contains { $0.name == "pmatrix" })
        XCTAssertEqual(MathLanguageService.environments.first { $0.name == "array" }?.arguments, 1)
    }

    // MARK: Diagnostics

    func testValidFormulaHasNoProblems() {
        XCTAssertEqual(service.diagnostics(in: #"\frac{a}{b} + \sqrt[3]{x}"#), [])
        XCTAssertEqual(service.diagnostics(in: "\\begin{pmatrix} a & b \\\\ c & d \\end{pmatrix}"), [])
    }

    func testUnknownCommandIsMarked() throws {
        let source = #"a + \foo{b}"#
        let problem = try XCTUnwrap(service.diagnostics(in: source).first)
        XCTAssertEqual(problem.severity, .error)
        XCTAssertEqual(text(source, problem.range), #"\foo"#)
    }

    func testRangesCountUTF16() throws {
        // "α" and "𝔸" take one and two UTF-16 units but two and four UTF-8 bytes.
        let source = #"α𝔸 + \foo"#
        let problem = try XCTUnwrap(service.diagnostics(in: source).first)
        XCTAssertEqual(text(source, problem.range), #"\foo"#)
        XCTAssertEqual(problem.range.lowerBound, 6)
    }

    func testUnbalancedBraceIsAnError() {
        let problems = service.diagnostics(in: #"\frac{a}{b"#)
        XCTAssertEqual(problems.count, 1)
        XCTAssertEqual(problems.first?.severity, .error)
    }

    func testUnsupportedCommandGetsTheTablesNote() throws {
        let problem = try XCTUnwrap(service.diagnostics(in: #"\array"#).first)
        XCTAssertTrue(problem.message.contains("KaTeX does not support \\array"), problem.message)
        XCTAssertTrue(problem.message.contains("{array}"), problem.message)
    }

    func testMacrosFromOptionsAreKnown() {
        let withMacro = MathLanguageService(options: RenderOptions(macros: [#"\RR"#: #"\mathbb{R}"#]))
        XCTAssertEqual(withMacro.diagnostics(in: #"x \in \RR"#), [])
        XCTAssertFalse(service.diagnostics(in: #"x \in \RR"#).isEmpty)
    }

    // MARK: Completion

    func testCompletesCommandsByPrefixAndUse() throws {
        let source = #"x = \fr"#
        let completion = try XCTUnwrap(service.completions(in: source, at: source.utf16.count))
        XCTAssertEqual(text(source, completion.range), #"\fr"#)
        let first = try XCTUnwrap(completion.suggestions.first)
        XCTAssertEqual(first.label, #"\frac"#)
        XCTAssertEqual(first.insertText, #"\frac{}{}"#)
        XCTAssertEqual(first.cursorOffset, 6)
        XCTAssertEqual(first.snippet, #"\\frac{$1}{$2}$0"#)
        XCTAssertTrue(completion.suggestions.allSatisfy { $0.label.dropFirst().lowercased().hasPrefix("fr") })
    }

    func testBareBackslashSuggestsEverythingAndSkipsUnsupported() throws {
        let completion = try XCTUnwrap(service.completions(in: #"\"#, at: 1))
        XCTAssertGreaterThan(completion.suggestions.count, 500)
        XCTAssertFalse(completion.suggestions.contains { $0.command?.kind == .unsupported })
    }

    func testTextModeSuggestsOnlyTextCommands() throws {
        let source = #"\text{a \tex"#
        let completion = try XCTUnwrap(service.completions(in: source, at: source.utf16.count))
        XCTAssertTrue(completion.suggestions.allSatisfy { $0.command?.isText == true })
        XCTAssertTrue(completion.suggestions.contains { $0.label == #"\textbf"# })
        let math = try XCTUnwrap(service.completions(in: #"\al"#, at: 3))
        let alpha = try XCTUnwrap(math.suggestions.prefix(5).first { $0.label == #"\alpha"# })
        XCTAssertEqual(alpha.detail, "α · Letters and Unicode")
    }

    func testCompletesEnvironments() throws {
        let source = #"\begin{pm"#
        let completion = try XCTUnwrap(service.completions(in: source, at: source.utf16.count))
        XCTAssertEqual(text(source, completion.range), "pm")
        let first = try XCTUnwrap(completion.suggestions.first)
        XCTAssertEqual(first.label, "pmatrix")
        XCTAssertEqual(first.insertText, "pmatrix}\n\n\\end{pmatrix}")
        XCTAssertEqual(first.cursorOffset, "pmatrix}\n".utf16.count)
        XCTAssertEqual(first.snippet, "pmatrix\\}\n\t$0\n\\\\end{pmatrix\\}")
    }

    func testEndSuggestsTheOpenEnvironmentFirst() throws {
        let source = "\\begin{cases} a \\\\ b \\end{"
        let completion = try XCTUnwrap(service.completions(in: source, at: source.utf16.count))
        XCTAssertEqual(completion.suggestions.first?.label, "cases")
        XCTAssertEqual(completion.suggestions.first?.insertText, "cases}")
    }

    func testEnvironmentCompletionReplacesAClosingBrace() throws {
        let source = #"\begin{ma}"#
        let completion = try XCTUnwrap(service.completions(in: source, at: 9))
        XCTAssertEqual(text(source, completion.range), "ma}")
    }

    func testNothingToCompleteOutsideACommand() {
        XCTAssertNil(service.completions(in: "x + y", at: 3))
        XCTAssertNil(service.completions(in: "a \\\\", at: 4))
    }

    // MARK: Signature help

    func testSignatureHelpFollowsTheArgument() throws {
        let source = #"\frac{a}{b}"#
        let first = try XCTUnwrap(service.signatureHelp(in: source, at: 6))
        XCTAssertEqual(first.command.name, #"\frac"#)
        XCTAssertEqual(first.activeParameter, 0)
        XCTAssertEqual(service.signatureHelp(in: source, at: 9)?.activeParameter, 1)
        XCTAssertNil(service.signatureHelp(in: source, at: 0))
    }

    func testSignatureHelpPicksTheInnermostCommand() throws {
        let source = #"\frac{\sqrt[3]{x}}{2}"#
        let inner = try XCTUnwrap(service.signatureHelp(in: source, at: 15))
        XCTAssertEqual(inner.command.name, #"\sqrt"#)
        XCTAssertEqual(inner.activeParameter, 1)
        XCTAssertEqual(service.signatureHelp(in: source, at: 12)?.activeParameter, 0)
        XCTAssertEqual(service.signatureHelp(in: source, at: 19)?.command.name, #"\frac"#)
    }

    func testSignatureHelpWorksWhileTyping() throws {
        let source = #"\frac{a}{"#
        XCTAssertEqual(service.signatureHelp(in: source, at: source.utf16.count)?.activeParameter, 1)
    }

    // MARK: Hover

    func testHoverDescribesCommands() throws {
        let hover = try XCTUnwrap(service.hover(in: #"x \leq y"#, at: 4))
        XCTAssertEqual(hover.range, 2..<6)
        XCTAssertTrue(hover.markdown.contains("≤"))
        XCTAssertTrue(hover.markdown.contains("relation"))
        let frac = try XCTUnwrap(service.hover(in: #"\frac ab"#, at: 2))
        XCTAssertTrue(frac.markdown.contains(#"`\frac{#1}{#2}`"#), frac.markdown)
        XCTAssertTrue(frac.markdown.contains("```latex"), frac.markdown)
        XCTAssertNil(service.hover(in: "x + y", at: 1))
        XCTAssertNil(try XCTUnwrap(service.hover(in: #"\foo"#, at: 1)).command)
    }

    func testHoverDescribesEnvironmentNames() throws {
        let source = #"\begin{array}{cc} a & b \end{array}"#
        let hover = try XCTUnwrap(service.hover(in: source, at: 9))
        XCTAssertEqual(text(source, hover.range), "array")
        XCTAssertEqual(hover.environment?.arguments, 1)
        XCTAssertEqual(text(source, try XCTUnwrap(service.hover(in: source, at: 31)).range), "array")
    }

    // MARK: Tokens and structure

    func testTokensClassifyTheSource() {
        let source = #"\sum_{i=1}^n \alpha_i \leq \text{all} % note"#
        let kinds = Dictionary(service.tokens(in: source).map { (text(source, $0.range), $0.kind) }, uniquingKeysWith: { a, _ in a })
        XCTAssertEqual(kinds[#"\sum"#], .largeOperator)
        XCTAssertEqual(kinds["_"], .script)
        XCTAssertEqual(kinds["i"], .variable)
        XCTAssertEqual(kinds["="], .operator)
        XCTAssertEqual(kinds["1"], .number)
        XCTAssertEqual(kinds[#"\alpha"#], .symbol)
        XCTAssertEqual(kinds[#"\leq"#], .operator)
        XCTAssertEqual(kinds[#"\text"#], .function)
        XCTAssertEqual(kinds["all"], .text)
        XCTAssertEqual(kinds["% note"], .comment)
        XCTAssertEqual(kinds["{"], .bracket)
    }

    func testTokensMarkEnvironmentsAndUnknownCommands() {
        let source = "\\begin{matrix} a \\\\ b \\end{matrix} \\foo"
        let tokens = service.tokens(in: source).map { (text(source, $0.range), $0.kind) }
        XCTAssertTrue(tokens.contains { $0 == ("matrix", .environment) })
        XCTAssertTrue(tokens.contains { $0 == (#"\begin"#, .environment) })
        XCTAssertTrue(tokens.contains { $0 == (#"\\"#, .alignment) })
        XCTAssertTrue(tokens.contains { $0 == (#"\foo"#, .unknown) })
    }

    func testDelimiterPairsAndEnvironments() {
        let source = #"\left( \frac{a}{b} \right) \begin{matrix} x \end{matrix}"#
        let pairs = service.delimiterPairs(in: source).map { (text(source, $0.open), text(source, $0.close)) }
        XCTAssertTrue(pairs.contains { $0 == (#"\left"#, #"\right"#) })
        XCTAssertEqual(pairs.filter { $0 == ("{", "}") }.count, 4)
        XCTAssertTrue(pairs.contains { $0 == ("matrix", "matrix") })
        let environments = service.environments(in: source)
        XCTAssertEqual(environments.map(\.name), ["matrix"])
        XCTAssertTrue(environments[0].isClosed)
        XCTAssertFalse(service.environments(in: #"\begin{cases} a"#)[0].isClosed)
    }

    func testHalfTypedSourceNeverTraps() {
        for source in [#"\"#, "{", "}", "[", #"\begin{"#, #"\end{x}"#, #"\left"#, #"\frac{"#, #"\sqrt["#, "\u{1D538}\\", "%"] {
            let length = source.utf16.count
            for offset in 0...length {
                _ = service.completions(in: source, at: offset)
                _ = service.signatureHelp(in: source, at: offset)
                _ = service.hover(in: source, at: offset)
            }
            _ = service.tokens(in: source)
            _ = service.delimiterPairs(in: source)
            _ = service.diagnostics(in: source)
        }
    }

    private func text(_ source: String, _ range: Range<Int>) -> String {
        String(decoding: Array(source.utf16)[range], as: UTF16.self)
    }
    // MARK: Macros from the render options

    private let withMacros = MathLanguageService(options: RenderOptions(macros: [#"\RR"#: #"\mathbb{R}"#, #"\norm"#: #"\left\lVert #1 \right\rVert"#]))

    func testMacrosAreCompletedFirst() throws {
        let completion = try XCTUnwrap(withMacros.completions(in: #"\R"#, at: 2))
        // The exact match comes first, then the writer's macro, then KaTeX's \Re.
        XCTAssertEqual(completion.suggestions.prefix(2).map(\.label), [#"\R"#, #"\RR"#])
        XCTAssertEqual(completion.suggestions[1].detail, "Your macro")
        let norm = try XCTUnwrap(withMacros.completions(in: #"\no"#, at: 3)?.suggestions.first { $0.label == #"\norm"# })
        XCTAssertEqual(norm.insertText, #"\norm{}"#)
        XCTAssertEqual(norm.snippet, #"\\norm{$1}$0"#)
        XCTAssertNil(service.completions(in: #"\R"#, at: 2)?.suggestions.first { $0.label == #"\RR"# })
    }

    func testMacrosHaveHoverAndSignature() throws {
        let hover = try XCTUnwrap(withMacros.hover(in: #"\RR + x"#, at: 2))
        XCTAssertEqual(hover.command?.expansion, #"\mathbb{R}"#)
        XCTAssertTrue(hover.markdown.contains("your macro"), hover.markdown)
        XCTAssertTrue(hover.markdown.contains(#"\mathbb{R}"#), hover.markdown)
        XCTAssertTrue(try XCTUnwrap(service.hover(in: #"\RR"#, at: 2)).markdown.contains("not a KaTeX command"))
        let signature = try XCTUnwrap(withMacros.signatureHelp(in: #"\norm{x}"#, at: 7))
        XCTAssertEqual(signature.label, #"\norm{#1}"#)
        XCTAssertEqual(withMacros.tokens(in: #"\RR"#).first?.kind, .function)
        XCTAssertEqual(service.tokens(in: #"\RR"#).first?.kind, .unknown)
    }

    func testCommandMarkdownIsPublic() throws {
        let frac = try XCTUnwrap(MathLanguageService.command(named: #"\frac"#))
        XCTAssertEqual(frac.markdown, service.hover(in: #"\frac"#, at: 1)?.markdown)
        XCTAssertNil(frac.expansion)
    }

    func testUnsupportedNoteReadsAsSentences() throws {
        let problem = try XCTUnwrap(service.diagnostics(in: #"\bbox{x}"#).first)
        XCTAssertEqual(problem.message, #"Undefined control sequence: \bbox. KaTeX does not support \bbox."#)
    }
}


final class DocumentationExampleTests: XCTestCase {
    /// The example of the module's documentation.
    func testOverviewExample() throws {
        let service = MathLanguageService()
        let source = #"\frac{a}{\sqr"#
        XCTAssertEqual(service.diagnostics(in: source).first?.severity, .error)
        XCTAssertEqual(service.completions(in: source, at: 13)?.suggestions.first?.label, #"\sqrt"#)
        let signature = try XCTUnwrap(service.signatureHelp(in: source, at: 9))
        XCTAssertEqual(signature.command.name, #"\frac"#)
        XCTAssertEqual(signature.activeParameter, 1)
    }
}
