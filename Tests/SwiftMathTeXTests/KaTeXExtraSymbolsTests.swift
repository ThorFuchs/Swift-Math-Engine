import XCTest
@testable import SwiftMathTeX

/// The extra-symbol table is built without crashing, so a lost entry would
/// be silent; this checks that every authored spelling survives.
final class KaTeXExtraSymbolsTests: XCTestCase {
    func testEverySpellingBuildsADeclaration() {
        let inputs = KaTeXExtraSymbols.math.map(\.input)
        XCTAssertEqual(inputs, ["!", "?", "\\@ulcorner", "┌", "\\@urcorner", "┐", "\\@llcorner", "└",
                                "\\@lrcorner", "┘", "\\origof", "⊶", "\\imageof", "⊷", "\\@not", "☺"])
        XCTAssertEqual(Set(KaTeXExtraSymbols.math.map(\.id)).count, inputs.count)
    }
}
