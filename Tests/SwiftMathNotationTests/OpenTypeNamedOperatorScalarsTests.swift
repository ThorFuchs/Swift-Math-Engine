import Testing
import SwiftMathModel
@testable import SwiftMathNotation

private func namedLogicalNode(_ id: String, text: String? = nil,
                              controls: [OperatorLimitControl] = []) throws -> NotationNode {
    let definition = try #require(OperatorDelimiterContract.operatorDefinition(id: id))
    return .init(id: .init(rawValue: 4), kind: .largeOperator(symbolID: id,
        text: text ?? definition.logicalText, limits: definition.defaultLimits ? .display : .never),
        origin: .init(spans: []), operatorIntent: .init(definitionID: id, controls: controls))
}

private func nameLogicalLeaf(_ source: String, normalized: String, recipeID: String? = nil) throws -> NotationNode {
    let recipe = try #require(OperatorDelimiterContract.nameGlyph(key: .init(sourceText: source,
        normalizedText: normalized, face: .mainRegular)))
    return .init(id: .init(rawValue: 7), kind: .atom(text: source, role: .text, atomClass: .ordinary, variant: .normal),
        origin: .init(spans: []), operatorNameAtom: .init(sourceText: source, normalizedText: normalized,
        owner: .init(rawValue: 2), glyphRecipeID: recipeID ?? recipe.id))
}

@Test func candidateNamedOperatorKeepsUprightLabelAndOriginalLimitControls() throws {
    // Development helper witnesses, not public source/projection/native admission.
    let key = SourceKey(documentID: "W24.logical.name", revision: 1)
    let control = OperatorLimitControl(kind: .limits, span: .init(source: key, start: 4, end: 11))
    for id in [#"\sin"#, #"\lim"#] {
        for controls in [[], [control]] {
            let node = try namedLogicalNode(id, controls: controls)
            let before = try InspectionEncoding.encode(node)
            var remaining = 4
            #expect(try OpenTypeLogicalScalars.namedOperator(node, remaining: &remaining)
                == Array(id.dropFirst().unicodeScalars).map(\.value))
            #expect(remaining == 1)
            #expect(try InspectionEncoding.encode(node) == before)
            #expect(node.operatorIntent?.controls == controls)
        }
    }
}

@Test func candidateNamedOperatorDoesNotConflatePlainStarredAndExplicitLimits() throws {
    let key = SourceKey(documentID: "W24.logical.limits", revision: 1)
    let limits = OperatorLimitControl(kind: .limits, span: .init(source: key, start: 0, end: 7))
    let noLimits = OperatorLimitControl(kind: .nolimits, span: .init(source: key, start: 7, end: 16))
    #expect(!OperatorIntent(definitionID: #"\sin"#).usesLimits(in: .display))
    #expect(OperatorIntent(definitionID: #"\lim"#).usesLimits(in: .display))
    #expect(!OperatorIntent(definitionID: #"\lim"#).usesLimits(in: .text))
    #expect(OperatorIntent(definitionID: #"\lim"#, controls: [limits]).usesLimits(in: .text))
    #expect(!OperatorIntent(definitionID: #"\lim"#, controls: [limits, noLimits]).usesLimits(in: .display))
    // Pinned operatorname consumes controls differently from an op node.
    #expect(!OperatorIntent(definitionID: #"\operatorname"#, controls: [limits]).usesLimits(in: .display))
    #expect(OperatorIntent(definitionID: #"\operatorname*"#).usesLimits(in: .display))
    #expect(!OperatorIntent(definitionID: #"\operatorname*"#).usesLimits(in: .text))
    #expect(OperatorIntent(definitionID: #"\operatorname*"#, controls: [limits]).usesLimits(in: .text))
}

@Test func candidateNamedOperatorUsesActualInheritedBoldSymbolScope() throws {
    let node = try namedLogicalNode(#"\sin"#)
    for alphabet in [MathAlphabet.roman, .textItalic] {
        var remaining = 3
        #expect(try OpenTypeLogicalScalars.namedOperator(node, alphabet: alphabet, remaining: &remaining)
            == [0x73, 0x69, 0x6E])
        #expect(remaining == 0)
    }
    var remaining = 3
    #expect(try OpenTypeLogicalScalars.namedOperator(node, alphabet: .boldSymbol, remaining: &remaining)
        == [0x1D42C, 0x1D422, 0x1D427])
    #expect(remaining == 0)
}

@Test func candidateNameLeafUsesFiniteMinusAndAsteriskMeaningOnce() throws {
    for (source, normalized, scalar) in [("r", "r", UInt32(0x72)), ("−", "-", 0x2D), ("∗", "*", 0x2A)] {
        let node = try nameLogicalLeaf(source, normalized: normalized)
        let before = try InspectionEncoding.encode(node)
        var remaining = 1
        #expect(try OpenTypeLogicalScalars.operatorNameAtom(node, remaining: &remaining) == [scalar])
        #expect(remaining == 0)
        #expect(node.operatorNameAtom?.sourceText.utf8.elementsEqual(source.utf8) == true)
        #expect(node.operatorNameAtom?.owner == .init(rawValue: 2))
        #expect(try InspectionEncoding.encode(node) == before)
    }
}

@Test func candidateNamedOperatorRejectsForgedLabelAndSymbolWithoutBudgetDebit() throws {
    let sum = try namedLogicalNode(#"\sum"#)
    for node in [try namedLogicalNode(#"\sin"#, text: "cos"), sum] {
        var remaining = 10
        #expect(throws: OpenTypeProjectionFailure.self) {
            try OpenTypeLogicalScalars.namedOperator(node, remaining: &remaining)
        }
        #expect(remaining == 10)
    }
    let valid = try namedLogicalNode(#"\sin"#)
    var remaining = 3
    #expect(try OpenTypeLogicalScalars.namedOperator(valid, remaining: &remaining) == [0x73, 0x69, 0x6E])
    #expect(remaining == 0)
}

@Test func candidateNameLeafRefusesForgedRecipeAndGeneralText() throws {
    let a = try nameLogicalLeaf("r", normalized: "r", recipeID: "unknown-recipe")
    let b = NotationNode(id: .init(rawValue: 9), kind: .atom(text: "rank", role: .text,
        atomClass: .ordinary, variant: .normal), origin: .init(spans: []))
    for node in [a, b] {
        var remaining = 10
        #expect(throws: OpenTypeProjectionFailure.self) {
            try OpenTypeLogicalScalars.operatorNameAtom(node, remaining: &remaining)
        }
        #expect(remaining == 10)
    }
    var remaining = 1
    #expect(try OpenTypeLogicalScalars.operatorNameAtom(nameLogicalLeaf("r", normalized: "r"), remaining: &remaining) == [0x72])
}

@Test func candidateNamedOperatorBudgetRefusalIsAtomicAndRecoveryIsFresh() throws {
    let node = try namedLogicalNode(#"\sin"#)
    for cap in [0, 2] {
        var remaining = cap
        do {
            _ = try OpenTypeLogicalScalars.namedOperator(node, remaining: &remaining)
            Issue.record("Named label exceeded its unchanged scalar budget")
        } catch let failure as OpenTypeProjectionFailure {
            #expect(failure.code == .resourceExhausted && failure.nodeID == node.id)
        }
        #expect(remaining == cap)
    }
    let leaf = try nameLogicalLeaf("r", normalized: "r")
    var remaining = 0
    #expect(throws: OpenTypeProjectionFailure.self) {
        try OpenTypeLogicalScalars.operatorNameAtom(leaf, remaining: &remaining)
    }
    #expect(remaining == 0)
    remaining = 4
    #expect(try OpenTypeLogicalScalars.namedOperator(node, remaining: &remaining) == [0x73, 0x69, 0x6E])
    #expect(try OpenTypeLogicalScalars.operatorNameAtom(leaf, remaining: &remaining) == [0x72])
    #expect(remaining == 0)
}
