import Testing
import SwiftMathModel
import SwiftMathCatalog
@testable import SwiftMathNotation

private func logicalAtom(_ text: String, role: AtomRole = .identifier, cls: AtomClass = .ordinary,
                         variant: MathVariant = .normal, recipe: FontAtomRecipe? = nil) -> NotationNode {
    .init(id: .init(rawValue: 7), kind: .atom(text: text, role: role, atomClass: cls, variant: variant),
          origin: .init(spans: []), fontRecipe: recipe)
}

@Test func logicalProjectionMapsLatinGreekVariantsAndPreservesCase() throws {
    let cases: [(String, MathVariant, [UInt32])] = [
        ("Azah", .italic, [0x1D434, 0x1D467, 0x1D44E, 0x210E]),
        ("ΓΩαωςσ", .italic, [0x1D6E4, 0x1D6FA, 0x1D6FC, 0x1D714, 0x1D70D, 0x1D70E]),
        ("ϴ∇∂ϵϑϰϕϱϖ", .italic, [0x1D6F3, 0x1D6FB, 0x1D715, 0x1D716, 0x1D717, 0x1D718, 0x1D719, 0x1D71A, 0x1D71B]),
        ("ıȷ", .italic, [0x1D6A4, 0x1D6A5]),
        ("Azα∂", .bold, [0x1D400, 0x1D433, 0x1D6C2, 0x1D6DB]),
        ("Azα∂", .boldItalic, [0x1D468, 0x1D49B, 0x1D736, 0x1D74F]),
        ("09", .bold, [0x1D7CE, 0x1D7D7])
    ]
    for (text, variant, expected) in cases {
        var remaining = 100
        #expect(try OpenTypeLogicalScalars.atom(logicalAtom(text, variant: variant), remaining: &remaining) == expected)
        #expect(remaining == 100 - expected.count)
    }
}

@Test func logicalProjectionPreservesAllAtomClassesAndOrdinaryDelimiterMeaning() throws {
    let cases: [(String, AtomClass)] = [("x", .ordinary), ("+", .binary), ("≤", .relation), ("(", .open),
                                      (")", .close), (",", .punctuation), ("…", .inner), ("∑", .operator)]
    for (text, cls) in cases {
        var remaining = 10
        let atom = logicalAtom(text, role: .symbol, cls: cls)
        #expect(try OpenTypeLogicalScalars.atom(atom, remaining: &remaining) == text.unicodeScalars.map(\.value))
        #expect(atom.delimiterIntent == nil && atom.fenceIntent == nil)
    }
    for text in ["[", "]", "∣", "∥", "ℂ", "𝒜", "ℎ", "ϝ"] {
        var remaining = 10
        #expect(try OpenTypeLogicalScalars.atom(logicalAtom(text), remaining: &remaining) == text.unicodeScalars.map(\.value))
    }
}

@Test func logicalProjectionUsesReleasedRecipeMeaningWithoutPhysicalOrDoubleStyling() throws {
    let recipes = FontStyleContract.recipes
    #expect(!recipes.isEmpty)
    for recipe in recipes {
        var remaining = 16_384
        let atom = logicalAtom(recipe.physicalText, role: recipe.source.role, cls: recipe.source.atomClass,
                               variant: recipe.source.variant, recipe: recipe)
        #expect(try OpenTypeLogicalScalars.atom(atom, remaining: &remaining) == recipe.logicalText.unicodeScalars.map(\.value))
    }
}

@Test func logicalProjectionPreservesLargeOperatorMeaningAndRetainedLimitPolicy() throws {
    for (text, policy) in [("∑", LimitsPolicy.display), ("∏", .display), ("∫", .never)] {
        let node = NotationNode(id: .init(rawValue: 3), kind: .largeOperator(symbolID: text, text: text, limits: policy), origin: .init(spans: []))
        var remaining = 1
        #expect(try OpenTypeLogicalScalars.largeOperator(node, remaining: &remaining) == text.unicodeScalars.map(\.value))
        #expect(remaining == 0)
        #expect(node.kind == .largeOperator(symbolID: text, text: text, limits: policy))
    }
}

@Test func logicalProjectionFailsClosedWithoutPartialBudgetDebit() throws {
    for text in ["", "\u{E020}", "\u{F0001}", "\u{100001}"] {
        var remaining = 9
        #expect(throws: OpenTypeProjectionFailure.self) { try OpenTypeLogicalScalars.atom(logicalAtom(text), remaining: &remaining) }
        #expect(remaining == 9)
    }
    for (text, cap) in [("12", 1), ("x", 0), (String(repeating: "x", count: 16_385), 20_000)] {
        var remaining = cap
        do {
            _ = try OpenTypeLogicalScalars.atom(logicalAtom(text), remaining: &remaining)
            Issue.record("Expected scalar budget refusal")
        } catch let failure as OpenTypeProjectionFailure {
            #expect(failure.code == .resourceExhausted && failure.nodeID == .init(rawValue: 7))
        }
        #expect(remaining == cap)
    }
    var remaining = 10
    #expect(throws: OpenTypeProjectionFailure.self) { try OpenTypeLogicalScalars.atom(logicalAtom("hello", role: .text), remaining: &remaining) }
    #expect(throws: OpenTypeProjectionFailure.self) { try OpenTypeLogicalScalars.atom(logicalAtom("+", variant: .italic), remaining: &remaining) }
    #expect(remaining == 10)
    #expect(try OpenTypeLogicalScalars.atom(logicalAtom("x", variant: .italic), remaining: &remaining) == [0x1D465])
    #expect(remaining == 9)
}

@Test func logicalProjectionAccountsForEveryCurrentSelectedSymbolDeclaration() throws {
    // Candidate scalar-lowering evidence only: these nodes are synthetic unit
    // inputs, not a source/compiler/native sweep or new registry admission.
    let registry = try RegistrySnapshot.featuresConvergenceDotless()
    for symbol in registry.manifest.symbols {
        var remaining = 16_384
        if let limits = symbol.limits {
            let node = NotationNode(id: .init(rawValue: 1), kind: .largeOperator(symbolID: symbol.id, text: symbol.text, limits: limits), origin: .init(spans: []))
            #expect(try OpenTypeLogicalScalars.largeOperator(node, remaining: &remaining) == symbol.text.unicodeScalars.map(\.value))
        } else {
            let recipe = symbol.fontRecipeID.flatMap { FontStyleContract.recipe(id: $0) }
            if symbol.fontRecipeID != nil { #expect(recipe != nil) }
            let node = NotationNode(id: .init(rawValue: 1), kind: .atom(text: symbol.text, role: symbol.role,
                atomClass: symbol.atomClass, variant: symbol.variant), origin: .init(spans: []), coreText: symbol.coreText, fontRecipe: recipe)
            let values = try OpenTypeLogicalScalars.atom(node, remaining: &remaining)
            #expect(!values.isEmpty && remaining == 16_384 - values.count)
            if let recipe { #expect(values == recipe.logicalText.unicodeScalars.map(\.value)) }
            else if symbol.variant == .normal { #expect(values == (symbol.coreText ?? symbol.text).unicodeScalars.map(\.value)) }
        }
    }
}
