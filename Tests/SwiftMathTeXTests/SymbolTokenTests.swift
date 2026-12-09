import Testing
@testable import SwiftMathTeX

@Test func symbolTokensKeepAtWordsControlSymbolsCombiningMarksAndTriviaExact() throws {
    let lexer = TeXLexer(bytes: Array("\\@not \t=\\leqslant x\\And,≤\u{338}\\%".utf8), tokenBudget: 20)
    let tokens = try lexer.scan()
    #expect(tokens.map { lexer.spelling($0) } == ["\\@not", "=", "\\leqslant", "x", "\\And", ",", "≤\u{338}", "\\%"])
    #expect(tokens[0].range == 0..<7)
    #expect(tokens[0].spellingRange == 0..<5)
    let boundary = TeXLexer(bytes: Array("\\leqx\\leq x\\leq@x".utf8), tokenBudget: 10)
    #expect(try boundary.scan().map { boundary.spelling($0) } == ["\\leqx", "\\leq", "x", "\\leq@x"])
}
