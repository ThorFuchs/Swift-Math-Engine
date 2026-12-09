import Testing
import SwiftMathModel
@testable import SwiftMathTeX

@Test func featureSizeLiteralGrammarRetainsBlankSignedZeroAndFirstSubstringMatch() throws {
    for unit in FeatureLengthUnit.allCases {
        let value = try FeatureSizeSyntax.parse("1" + unit.rawValue, range: 3..<8)
        #expect(value.value == .init(value: 1, unit: unit) && !value.isBlank)
    }
    let blank = try FeatureSizeSyntax.parse("", range: 4..<6)
    #expect(blank.isBlank && blank.value == .init(value: 0, unit: .pt))
    let zero = try FeatureSizeSyntax.parse("- 0pt", range: 0..<5)
    #expect(!zero.isBlank && zero.value.value == 0 && zero.value.value.sign == .minus)
    #expect(try FeatureSizeSyntax.parse("junk1.5emignored", range: 0..<16).value == .init(value: 1.5, unit: .em))
    #expect(try FeatureSizeSyntax.parse("1e3pt", range: 0..<5).value == .init(value: 3, unit: .pt))
    #expect(try FeatureSizeSyntax.parse("{.5mu}", range: 0..<6).value == .init(value: 0.5, unit: .mu))
}

@Test func featureSizeIncrementalPrefixStopsAtOriginalTokenBoundary() throws {
    var state = FeatureSizeSyntax.PrefixState.start
    for token in ["-", " ", ".", "5", "e", "m", " "] {
        state = try #require(FeatureSizeSyntax.appending(token, to: state))
    }
    #expect(FeatureSizeSyntax.appending("x", to: state) == nil)
    #expect(FeatureSizeSyntax.appending("3", to: state) == nil)
    #expect(FeatureSizeSyntax.appending(#"\alpha"#, to: .start) == nil)
}

@Test func featureSizeInvalidUnitAndResourceFailuresRemainDistinctWithOriginalRange() {
    for (source, code) in [("1zz2pt", Diagnostic.Code.invalidSyntax), (" ", .invalidSyntax), (".pt", .invalidSyntax),
                            ("1p", .invalidSyntax), ("1025pt", .resourceExhausted), ("0.0000001pt", .resourceExhausted),
                            ("1234567890123pt", .resourceExhausted)] {
        do {
            _ = try FeatureSizeSyntax.parse(source, range: 5..<19)
            Issue.record("Expected bounded literal grammar failure")
        } catch let error as TeXFailure {
            #expect(error.code == code && error.range == 5..<19)
        } catch { Issue.record("Unexpected length grammar error") }
    }
}
