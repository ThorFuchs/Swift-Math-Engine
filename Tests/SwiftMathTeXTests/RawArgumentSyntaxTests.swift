import Testing
import SwiftMathModel
@testable import SwiftMathTeX

@Test func rawPercentLiteralRetainsOriginalBytesAndOutsideCommentBoundaries() throws {
    let text = "%before\n{width:50%;}%after\n{x}", lexer = TeXLexer(bytes: Array(text.utf8), tokenBudget: 100)
    let result = try RawArgumentSyntax.scan(lexer, at: 0, maximumDepth: 8)
    #expect(result.text == "width:50%;")
    #expect(String(decoding: lexer.bytes[result.range], as: UTF8.self) == "{width:50%;}")
    #expect(String(decoding: lexer.bytes[result.contents], as: UTF8.self) == "width:50%;")
    #expect(String(decoding: lexer.bytes[result.next...], as: UTF8.self) == "%after\n{x}")
    // The immutable historical lexer still removes ordinary comments. A raw
    // helper call cannot leak category state into the next ordinary invocation.
    let ordinary = TeXLexer(bytes: Array("x%after\ny".utf8), tokenBudget: 10)
    #expect(try ordinary.scan().map { ordinary.spelling($0) } == ["x", "y"])
}

@Test func rawPercentPinnedLiteralStylesAndNestedEscapedBraces() throws {
    for (input, expected) in [
        ("{background-color:hsl(9, 100%, 64%);}", "background-color:hsl(9, 100%, 64%);"),
        (#"{p=50%,escaped=\%,braces=\{x\},nested={a{,}b}}"#, #"p=50%,escaped=\%,braces=\{x\},nested={a{,}b}"#),
        ("{λ=50%,wide=𝒜}", "λ=50%,wide=𝒜"),
        ("{a  \t\nb}", "a b"), ("x+1", "x"), ("{}", "")
    ] {
        let lexer = TeXLexer(bytes: Array(input.utf8), tokenBudget: 200)
        #expect(try RawArgumentSyntax.scan(lexer, at: 0, maximumDepth: 8).text == expected)
    }
}

@Test func rawHtmlDataConsumerUsesFirstEqualsEscapedCommaAndExactWhitespace() throws {
    func attributes(_ text: String) throws -> [[UInt8]: String] {
        Dictionary(uniqueKeysWithValues: try RawArgumentSyntax.htmlData(text, range: 7..<19).map { (Array($0.key.utf8), $0.value) })
    }
    func expected(_ values: [(String, String)]) -> [[UInt8]: String] {
        Dictionary(uniqueKeysWithValues: values.map { (Array($0.0.utf8), $0.1) })
    }
    #expect(try attributes(" first =a=b,last=x{,}y,first= final ")
            == expected([("data-first", " final "), ("data-last", "x,y")]))
    #expect(try attributes("\u{FEFF}id\u{00A0}=x") == expected([("data-id", "x")]))
    #expect(try attributes("\u{0085}id\u{0085}=x") == expected([("data-\u{0085}id\u{0085}", "x")]))
    #expect(try attributes("a=x{,}\u{0301}y") == expected([("data-a", "x,\u{0301}y")]))
    #expect(try attributes("=") == expected([("data-", "")]))
    #expect(try attributes("é=one,e\u{0301}=two") == expected([("data-é", "one"), ("data-e\u{0301}", "two")]))
    for input in ["", "missing", "a=b,", "a=b,bad"] {
        do { _ = try RawArgumentSyntax.htmlData(input, range: 7..<19); Issue.record("Expected malformed htmlData") }
        catch let error as TeXFailure { #expect(error.code == .invalidSyntax && error.range == 7..<19) }
    }
}

@Test func rawSyntaxTruncationExpansionAndBudgetsRemainSeparate() throws {
    let cases: [(String, Int, Int, Diagnostic.Code)] = [
        ("{x", 10, 8, .invalidSyntax), ("}", 10, 8, .invalidSyntax), ("\\", 10, 8, .invalidSyntax),
        ("%no-newline", 10, 8, .unsupportedFeature), (#"{a\,b}"#, 20, 8, .unsupportedFeature),
        (#"{\macro}"#, 20, 8, .unsupportedFeature), ("{~}", 10, 8, .unsupportedFeature),
        ("{x}", 2, 8, .resourceExhausted), ("{{x}}", 10, 1, .resourceExhausted),
        ("{x}", 0, 8, .resourceExhausted)
    ]
    for (text, tokens, depth, code) in cases {
        let lexer = TeXLexer(bytes: Array(text.utf8), tokenBudget: tokens)
        do { _ = try RawArgumentSyntax.scan(lexer, at: 0, maximumDepth: depth); Issue.record("Expected bounded raw syntax failure") }
        catch let failure as TeXFailure { #expect(failure.code == code) }
    }
    let lexer = TeXLexer(bytes: Array("λ{x}".utf8), tokenBudget: 10)
    #expect(throws: TeXFailure.self) { try RawArgumentSyntax.scan(lexer, at: 1, maximumDepth: 8) }
    #expect(try RawArgumentSyntax.scan(lexer, at: 2, maximumDepth: 8).text == "x")
}

@Test func rawPilotLexicalWindowsKeepInnerPercentAndResumeMathComments() throws {
    let text = "\\htmlData %before\n{p=50%}%after\n{x+y}z", lexer = TeXLexer(bytes: Array(text.utf8), tokenBudget: 100)
    let tokens = try lexer.scanRawDataPilot(maximumDepth: 8)
    #expect(tokens.map { lexer.spelling($0) } == [#"\htmlData"#, "{p=50%}", "{", "x", "+", "y", "}", "z"])
    let window = tokens[1]
    #expect(String(decoding: lexer.bytes[window.range], as: UTF8.self) == "{p=50%}")
    #expect(try RawArgumentSyntax.scan(lexer, at: window.range.lowerBound, maximumDepth: 8).text == "p=50%")
}

@Test func rawPilotLexicalBudgetCountsRawTokensDespiteOneWindowMarker() throws {
    let text = #"\htmlData{p=1}{x}"#
    let exact = TeXLexer(bytes: Array(text.utf8), tokenBudget: 9)
    #expect(try exact.scanRawDataPilot(maximumDepth: 8).count == 5) //1command+1window+3math tokens;9actual tokens.
    let short = TeXLexer(bytes: Array(text.utf8), tokenBudget: 8)
    do { _ = try short.scanRawDataPilot(maximumDepth: 8); Issue.record("Raw window must not hide lexical work") }
    catch let failure as TeXFailure { #expect(failure.code == .resourceExhausted) }
    let deep = TeXLexer(bytes: Array(#"\htmlData{a={b}}{x}"#.utf8), tokenBudget: 100)
    #expect(throws: TeXFailure.self) { try deep.scanRawDataPilot(maximumDepth: 1) }
    #expect(try exact.scanRawDataPilot(maximumDepth: 8).count == 5)
}

@Test func rawPilotLexicalNormalModeConservesOriginalTokensAndFreshCallState() throws {
    for text in ["a+b", #"\frac{x}{y}"#, #"\sqrt[3]{x}"#, "α%before\nβ", #"\%+\{x\}"#, "x  \t\ny", "𝒜_{x}"] {
        let lexer = TeXLexer(bytes: Array(text.utf8), tokenBudget: 100)
        let original = try lexer.scan(), pilot = try lexer.scanRawDataPilot(maximumDepth: 8)
        #expect(original.map(\.range) == pilot.map(\.range))
        #expect(original.map(\.spellingRange) == pilot.map(\.spellingRange))
        #expect(original.map { lexer.spelling($0) } == pilot.map { lexer.spelling($0) })
    }
    let lexer = TeXLexer(bytes: Array(#"\htmlData{p=50%}{x}"#.utf8), tokenBudget: 100)
    #expect(throws: TeXFailure.self) { try lexer.scan() } //historical unterminated-comment outcome stays closed.
    #expect(try lexer.scanRawDataPilot(maximumDepth: 8).count == 5)
    #expect(throws: TeXFailure.self) { try lexer.scan() }
}

@Test func rawPilotStrictFalseIgnoresTrailingEOFCommentWithoutChangingOldScanner() throws {
    let text = #"\htmlData{p=50%}{x}%outside-no-newline"#
    let lexer = TeXLexer(bytes: Array(text.utf8), tokenBudget: 100)
    #expect(try lexer.scanRawDataPilot(maximumDepth: 8).map { lexer.spelling($0) }
            == [#"\htmlData"#, "{p=50%}", "{", "x", "}"])
    #expect(throws: TeXFailure.self) { try lexer.scan() }
    #expect(try lexer.scanRawDataPilot(maximumDepth: 8).count == 5)
}

@Test func rawPilotStrictFalseStillRejectsMissingRawArgumentAfterLeadingEOFComment() throws {
    let text = #"\htmlData%comment-before-missing-argument"#
    let lexer = TeXLexer(bytes: Array(text.utf8), tokenBudget: 100)
    do { _ = try lexer.scanRawDataPilot(maximumDepth: 8); Issue.record("Missing raw argument cannot become an empty success") }
    catch let failure as TeXFailure {
        #expect(failure.code == .invalidSyntax)
        #expect(failure.range == text.utf8.count..<text.utf8.count)
    }
    let literal = TeXLexer(bytes: Array("%only-comment".utf8), tokenBudget: 100)
    #expect(throws: TeXFailure.self) { try RawArgumentSyntax.scan(literal, at: 0, maximumDepth: 8) }
    do { _ = try RawArgumentSyntax.scan(literal, at: 0, maximumDepth: 8, ignoreCommentAtEnd: true); Issue.record("Expected absent argument") }
    catch let failure as TeXFailure { #expect(failure.code == .invalidSyntax) }
}
