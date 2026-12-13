import Foundation
import Testing
import SwiftMathGalleryEditing

@Suite struct PlaygroundEditingTests {
    private let editing = PlaygroundEditing(display: true)

    // MARK: Problems

    @Test func problemsBecomeUnderlines() throws {
        let source = #"\frac{a}{"#
        let problems = editing.problems(in: source)
        let underline = try #require(PlaygroundEditing.underlines(problems).first)
        #expect(underline.severity == .error)
        #expect(underline.source == "KaTeX")
        #expect(!underline.message.isEmpty)
        #expect(NSMaxRange(underline.range) <= source.utf16.count)
        #expect(editing.problems(in: #"\frac{a}{b}"#).isEmpty)
    }

    @Test func anUnsupportedCommandSaysWhy() throws {
        let problems = editing.problems(in: #"\label{x} y"#)
        let problem = try #require(problems.first)
        #expect(problem.message.contains("KaTeX does not support"))
        let underline = try #require(PlaygroundEditing.underlines(problems).first)
        #expect(underline.range.location == problem.range.lowerBound)
        #expect(underline.range.length == problem.range.count)
    }

    @Test func underlinesCountUTF16() throws {
        // "𝑥" is two UTF-16 code units: the problem after it starts at 3.
        let problems = editing.problems(in: #"𝑥 \frac{a}{"#)
        let underline = try #require(PlaygroundEditing.underlines(problems).first)
        #expect(underline.range.location >= 3)
    }

    // MARK: Colours

    @Test func commandsAreColouredByWhatTheyAreInKaTeX() {
        let source = #"\sum_{i=1}^n \alpha_i \text{ok} \notacommand"#
        let highlights = editing.highlights(in: source)
        let scopes = Dictionary(highlights.map { ((source as NSString).substring(with: $0.range), $0.scope) },
                                uniquingKeysWith: { first, _ in first })
        #expect(scopes[#"\alpha"#] == "variable.constant")
        #expect(scopes[#"\notacommand"#] == "deletion")
        #expect(scopes[#"\sum"#] == "operator")
        #expect(highlights.allSatisfy { NSMaxRange($0.range) <= source.utf16.count })
    }

    @Test func bracketsKeepTheGrammarsColour() {
        #expect(PlaygroundEditing.scope(.bracket) == nil)
        let others = MathLanguageService.Token.Kind.allCases.filter { $0 != .bracket }
        #expect(others.allSatisfy { PlaygroundEditing.scope($0)?.isEmpty == false })
        let source = #"{x}"#
        #expect(!editing.highlights(in: source).contains { (source as NSString).substring(with: $0.range) == "{" })
    }

    // MARK: Completion

    @Test func acceptingASuggestionPutsTheCursorInTheFirstArgument() throws {
        let source = #"x + \fr"#
        let completion = try #require(editing.completions(in: source, at: source.utf16.count))
        let frac = try #require(completion.suggestions.first { $0.label == #"\frac"# })
        let (text, cursor) = PlaygroundEditing.accept(frac, replacing: completion.range, in: source)
        #expect(text == #"x + \frac{}{}"#)
        #expect(cursor == #"x + \frac{"#.utf16.count)
    }

    @Test func acceptingInTheMiddleKeepsWhatFollows() throws {
        let source = #"\al + y"#
        let completion = try #require(editing.completions(in: source, at: 3))
        let alpha = try #require(completion.suggestions.first { $0.label == #"\alpha"# })
        let (text, cursor) = PlaygroundEditing.accept(alpha, replacing: completion.range, in: source)
        #expect(text == #"\alpha + y"#)
        #expect(cursor == #"\alpha"#.utf16.count)
    }

    @Test func acceptingAfterTheTextChangedDoesNotTrap() throws {
        let source = #"x + \fr"#
        let completion = try #require(editing.completions(in: source, at: source.utf16.count))
        let suggestion = try #require(completion.suggestions.first)
        // The text was cleared after the suggestions were shown.
        let (text, cursor) = PlaygroundEditing.accept(suggestion, replacing: completion.range, in: "")
        #expect(text == suggestion.insertText)
        #expect(cursor <= text.utf16.count)
    }

    @Test func environmentsCompleteAfterBegin() throws {
        let source = #"\begin{pmat"#
        let completion = try #require(editing.completions(in: source, at: source.utf16.count))
        #expect(completion.suggestions.contains { $0.label == "pmatrix" || $0.label.contains("pmatrix") })
    }

    // MARK: Signatures

    @Test func signatureMarksTheActiveArgument() throws {
        let help = try #require(editing.signature(in: #"\frac{a}{b}"#, at: 9))
        #expect(help.command.name == #"\frac"#)
        #expect(help.activeParameter == 1)
        let range = try #require(PlaygroundEditing.activeParameter(of: help))
        let label = help.label as NSString
        #expect(label.substring(with: NSRange(location: range.lowerBound, length: range.count)) == "#2")
    }

    @Test func noSignatureOutsideAnArgument() {
        #expect(editing.signature(in: #"x + y"#, at: 2) == nil)
    }

    // MARK: Offsets

    @Test func offsetsAndIndicesRoundTrip() {
        let text = "α + 𝑥 + \\beta"
        let characterOffsets = text.indices.map { PlaygroundEditing.offset(of: $0, in: text) } + [text.utf16.count]
        for case let offset? in characterOffsets {
            let index = PlaygroundEditing.index(at: offset, in: text)
            #expect(PlaygroundEditing.offset(of: index, in: text) == offset)
        }
        #expect(characterOffsets.allSatisfy { $0 != nil })
    }

    @Test func anOffsetInsideASurrogatePairMovesToItsCharacter() {
        let text = "a𝑥b"
        // 2 is between the halves of 𝑥, which starts at 1.
        let index = PlaygroundEditing.index(at: 2, in: text)
        #expect(PlaygroundEditing.offset(of: index, in: text) == 1)
        #expect(text[index] == "𝑥")
    }

    @Test func offsetsAreClampedToTheText() {
        let text = "abc"
        #expect(PlaygroundEditing.index(at: -4, in: text) == text.startIndex)
        #expect(PlaygroundEditing.index(at: 99, in: text) == text.endIndex)
        let range = PlaygroundEditing.indices(of: 2..<99, in: text)
        #expect(text[range] == "c")
        #expect(PlaygroundEditing.indices(of: 3..<3, in: text).isEmpty)
    }

    @Test func anIndexFromLongerTextHasNoOffset() {
        let longer = "abcdef"
        let text = "abc"
        #expect(PlaygroundEditing.offset(of: longer.index(longer.startIndex, offsetBy: 5), in: text) == nil)
    }
}
