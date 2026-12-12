// Finite W14 source lowering; actual shared metadata is in SwiftMathModel.
// Pinned MIT source attribution: TeXLexer.swift.
import Foundation
import SwiftMathModel
import SwiftMathCatalog

extension CompatibilityParser {
    func authoringSpace() throws -> NodeID? {
        let spelling = text(at: cursor)
        if let reserved = AuthoringContract.space(for: spelling), reserved.isNegative, authoringSelection?.permitsNegative != true {
            throw failure(.unsupportedFeature, "Negative explicit spacing is outside primary authoring selection")
        }
        guard let intent = registry.explicitSpace(for: spelling) else { return nil }
        guard !intent.isNegative || authoringSelection?.permitsNegative == true else { throw failure(.unsupportedFeature, "Negative explicit spacing is not activated") }
        let origin = try NotationOrigin(spans: [request.sources.primary.span(tokens[cursor].spellingRange)],
            recipeID: AuthoringContract.spaceRecipeID)
        cursor += 1
        return try builder.append(.row([]), origin: origin, spaceIntent: intent)
    }

    /// Charge decoration planning globally before appending bounded metadata.
    func authoringRecord(isRule: Bool, at index: Int) throws {
        guard authoringMetadataCount < request.budgets.tokens,
              !isRule || authoringRuleCount < request.budgets.drawOperations else {
            throw TeXFailure(code: .resourceExhausted, message: "Global authoring metadata budget exhausted", range: tokens[index].range)
        }
        authoringMetadataCount += 1
        if isRule { authoringRuleCount += 1 }
    }

    /// Both released tiers retain global/table bounds; the exact registry gate
    /// activates repetition only for the E-released stretch selection.
    func authoringRepeatedBoundaryBudget(_ rules: [TableRule], boundary: Int, at index: Int) throws {
        var count = 1
        for rule in rules.reversed() {
            if rule.boundary != boundary { break }
            count += 1
            guard count <= AuthoringContract.maximumRulesPerBoundary else {
                throw TeXFailure(code: .resourceExhausted, message: "Table rules per boundary exceed the finite budget", range: tokens[index].spellingRange)
            }
        }
    }

    /// The finite cr alias never acquires the explicit-double-backslash option.
    /// Report adjacent brackets without consuming or inventing a distance record.
    func rejectBareCrBracket(at index: Int) throws {
        let next = index + 1
        guard next < limit, text(at: next) == "[" else { return }
        throw TeXFailure(code: .unsupportedFeature, message: "Bare cr has no selected optional row-distance production",
            range: tokens[index].spellingRange.lowerBound..<tokens[next].spellingRange.upperBound)
    }

    /// Read the token spellings between the brackets, as the pinned
    /// parseSizeGroup does: macro expansion runs before parsing (ADR 0001), so
    /// the tokens may come from a definition. Spaces read as one ASCII space.
    func authoringDistance(after breakIndex: Int) throws -> (length: TableLength, after: Int, origin: NotationOrigin) {
        let open = breakIndex + 1
        var close = open + 1
        while close < limit, text(at: close) != "]" { close += 1 }
        let range = tokens[breakIndex].spellingRange.lowerBound..<(close < limit ? tokens[close].range.upperBound : eofOffset)
        func fail(_ code: Diagnostic.Code, _ message: String) -> TeXFailure {
            .init(code: code, message: message, range: range)
        }
        guard close < limit else { throw fail(.invalidSyntax, "Unterminated adjacent row distance") }
        var bytes: [UInt8] = []
        for index in (open + 1)..<close {
            if tokens[index].isSpace { bytes.append(32) } else { bytes += Array(text(at: index).utf8) }
        }
        let end = bytes.count
        var i = 0
        func spaces() { while i < end, bytes[i] == 32 { i += 1 } }
        func digit(_ at: Int) -> Bool { at < end && (48...57).contains(bytes[at]) }
        spaces()
        let negative = i < end && bytes[i] == 45
        if i < end, bytes[i] == 43 || bytes[i] == 45 { i += 1; spaces() }
        let numberStart = i
        var digits = 0, fractionDigits = 0
        while digit(i) { digits += 1; i += 1 }
        if i < end, bytes[i] == 46 {
            i += 1
            while digit(i) { digits += 1; fractionDigits += 1; i += 1 }
        }
        guard digits > 0 else { throw fail(.invalidSyntax, "Row distance requires literal decimal digits") }
        let numberEnd = i
        spaces()
        let unitStart = i
        while i < end, (65...90).contains(bytes[i]) || (97...122).contains(bytes[i]) { i += 1 }
        let unit = String(decoding: bytes[unitStart..<i], as: UTF8.self)
        spaces()
        guard i == end else { throw fail(.invalidSyntax, "Row distance must fully match the finite literal grammar") }
        let admittedUnit = TableLengthUnit(rawValue: unit)
        let excludedUnits = ["mm", "cm", "in", "bp", "pc", "dd", "cc", "nd", "nc", "sp", "px", "mu"]
        guard admittedUnit != nil || excludedUnits.contains(unit) else { throw fail(.invalidSyntax, "Unknown row distance unit") }
        guard digits <= AuthoringContract.maximumNumericDigits, fractionDigits <= AuthoringContract.maximumFractionDigits else {
            throw fail(.resourceExhausted, "Row distance authored digit budget exhausted")
        }
        guard let value = Double(String(decoding: bytes[numberStart..<numberEnd], as: UTF8.self)), value.isFinite,
              value <= AuthoringContract.maximumLengthMagnitude else {
            throw fail(.resourceExhausted, "Row distance magnitude exceeds the finite budget")
        }
        guard let admittedUnit else { throw fail(.unsupportedFeature, "Row distance unit is outside pt/em/ex selection") }
        guard !negative || authoringSelection?.permitsNegative == true else { throw fail(.unsupportedFeature, "Negative row distances are reserved to a separate stretch selection") }
        try authoringRecord(isRule: false, at: breakIndex)
        return (.init(value: negative ? -value : value, unit: admittedUnit), close + 1,
            try .init(spans: [request.sources.primary.span(range)], recipeID: "W14.authoring.row-distance.v1"))
    }
}
