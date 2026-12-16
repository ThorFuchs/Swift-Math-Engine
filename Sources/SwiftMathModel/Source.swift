import Foundation

/// Names a formula's source inside the engine, so that diagnostics can say
/// which source they refer to.
package struct SourceKey: Codable, Hashable, Sendable {
    package let documentID: String
    package let revision: UInt64
    package init(documentID: String, revision: UInt64) {
        self.documentID = documentID; self.revision = revision
    }
}

/// A range of a formula's source, as UTF-8 byte offsets.
///
/// The range is half-open: `start` is the first byte, `end` the byte after
/// the last. Both fall on Unicode scalar boundaries. ``range(in:)`` and
/// ``utf16Range(in:)`` convert them for Swift strings and text views.
public struct SourceSpan: Codable, Hashable, Sendable {
    package let source: SourceKey
    /// The offset of the first byte.
    public let start: Int
    /// The offset after the last byte.
    public let end: Int
    package init(source: SourceKey, start: Int, end: Int) {
        self.source = source; self.start = start; self.end = end
    }

    /// The span as a range of the formula's text, for highlighting or
    /// replacing what it covers.
    ///
    /// - Parameter text: The TeX source the span was reported for.
    /// - Returns: The range, or nil when the span does not fall on character
    ///   boundaries of `text`, for example because it belongs to another source.
    public func range(in text: String) -> Range<String.Index>? {
        let utf8 = text.utf8
        guard start >= 0, start <= end, end <= utf8.count,
              let lower = utf8.index(utf8.startIndex, offsetBy: start, limitedBy: utf8.endIndex)
                .flatMap({ $0.samePosition(in: text.unicodeScalars) }),
              let upper = utf8.index(utf8.startIndex, offsetBy: end, limitedBy: utf8.endIndex)
                .flatMap({ $0.samePosition(in: text.unicodeScalars) }) else { return nil }
        return lower..<upper
    }

    /// The span as UTF-16 offsets, the unit of `NSString`, `NSRange`,
    /// AppKit and UIKit text views and the Language Server Protocol.
    ///
    /// - Parameter text: The TeX source the span was reported for.
    /// - Returns: The UTF-16 offsets, or nil when the span does not fall on
    ///   character boundaries of `text`.
    public func utf16Range(in text: String) -> Range<Int>? {
        guard let range = range(in: text) else { return nil }
        return text.utf16.distance(from: text.startIndex, to: range.lowerBound)
            ..< text.utf16.distance(from: text.startIndex, to: range.upperBound)
    }
}

package struct SourceDocument: Codable, Hashable, Sendable {
    package let key: SourceKey
    package let text: String
    package let profile: SourceProfile
    package init(key: SourceKey, text: String, profile: SourceProfile) {
        self.key = key; self.text = text; self.profile = profile
    }
    package init(key: SourceKey, utf8: Data, profile: SourceProfile) throws {
        guard let text = String(data: utf8, encoding: .utf8) else {
            throw ContractError.invalid("Source is not valid UTF-8")
        }
        self.init(key: key, text: text, profile: profile)
    }
    // Swift String equality is canonically equivalent; source/cache identity must be byte-exact.
    package static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.key == rhs.key && lhs.profile == rhs.profile && lhs.text.utf8.elementsEqual(rhs.text.utf8)
    }
    package func hash(into hasher: inout Hasher) {
        hasher.combine(key); hasher.combine(profile); hasher.combine(text.utf8.count)
        for byte in text.utf8 { hasher.combine(byte) }
    }
    package func span(_ range: Range<Int>) throws -> SourceSpan {
        let span = SourceSpan(source: key, start: range.lowerBound, end: range.upperBound)
        try validate(span)
        return span
    }
    package func validate(_ span: SourceSpan) throws {
        guard span.source == key, span.start >= 0, span.end >= span.start,
              span.end <= text.utf8.count else {
            throw ContractError.invalid("Source span is outside its exact source revision")
        }
        for offset in [span.start, span.end] where offset < text.utf8.count {
            let index = text.utf8.index(text.utf8.startIndex, offsetBy: offset)
            guard text.utf8[index] & 0xc0 != 0x80 else {
                throw ContractError.invalid("Source span splits a UTF-8 scalar")
            }
        }
    }
    package func slice(_ span: SourceSpan) throws -> String {
        try validate(span)
        return String(decoding: text.utf8.dropFirst(span.start).prefix(span.end - span.start), as: UTF8.self)
    }
    package func utf16Range(_ span: SourceSpan) throws -> Range<Int> {
        try validate(span)
        let prefix = String(decoding: text.utf8.prefix(span.start), as: UTF8.self)
        let body = try slice(span)
        return prefix.utf16.count..<(prefix.utf16.count + body.utf16.count)
    }
}

/// Inspection of an actual generated relation token. This data alone does not
/// authenticate a compilation; the live parser validates the token and event.
package struct GeneratedRelationProvenance: Codable, Hashable, Sendable {
    package let tokenID: UInt32
    package let eventIndex: Int
    package let contributors: [SourceSpan]
    package init(tokenID: UInt32, eventIndex: Int, contributors: [SourceSpan]) {
        self.tokenID = tokenID; self.eventIndex = eventIndex; self.contributors = contributors
    }
}

package struct ExpansionOrigin: Codable, Hashable, Sendable {
    package let macroName: String
    package let invocation: SourceSpan
    package let definition: SourceSpan?
    package let pinnedDefinition: PinnedBuiltinDefinition?
    package let fontDefinition: FontBuiltinDefinition?
    package let operatorDefinition: OperatorBuiltinDefinition?
    package let relationDefinition: RelationBuiltinDefinition?
    package let generatedRelation: GeneratedRelationProvenance?
    package init(macroName: String, invocation: SourceSpan, definition: SourceSpan?, pinnedDefinition: PinnedBuiltinDefinition? = nil,
                fontDefinition: FontBuiltinDefinition? = nil, operatorDefinition: OperatorBuiltinDefinition? = nil, relationDefinition: RelationBuiltinDefinition? = nil) {
        self.macroName = macroName; self.invocation = invocation; self.definition = definition
        self.pinnedDefinition = pinnedDefinition; self.fontDefinition = fontDefinition
        self.operatorDefinition = operatorDefinition; self.relationDefinition = relationDefinition
        self.generatedRelation = nil
    }
    package init(macroName: String, invocation: SourceSpan, relationDefinition: RelationBuiltinDefinition,
                 generatedRelation: GeneratedRelationProvenance) {
        self.macroName = macroName; self.invocation = invocation; self.definition = nil
        self.pinnedDefinition = nil; self.fontDefinition = nil; self.operatorDefinition = nil
        self.relationDefinition = relationDefinition; self.generatedRelation = generatedRelation
    }
}

package struct NotationOrigin: Codable, Hashable, Sendable {
    package let spans: [SourceSpan]
    package let expansions: [ExpansionOrigin]
    package let recipeID: String?
    package init(spans: [SourceSpan], expansions: [ExpansionOrigin] = [], recipeID: String? = nil) {
        self.spans = spans; self.expansions = expansions; self.recipeID = recipeID
    }
}

/// Retains original bytes separately from expansion products; no source reconstruction promise.
package struct SourceArchive: Codable, Hashable, Sendable {
    package let primary: SourceDocument
    package let definitions: [SourceDocument]
    package init(primary: SourceDocument, definitions: [SourceDocument] = []) {
        self.primary = primary; self.definitions = definitions
    }
    package func validate(budgets: EngineBudgets) throws {
        try budgets.validate()
        guard definitions.count <= budgets.expansionSteps else { throw ContractError.limitExceeded("definition sources") }
        var keys = Set<SourceKey>()
        var remaining = budgets.sourceBytes
        for source in [primary] + definitions {
            guard !source.key.documentID.isEmpty, keys.insert(source.key).inserted,
                  source.profile == primary.profile else {
                throw ContractError.invalid("Source identities must be unique, nonempty and use the request profile")
            }
            guard source.text.utf8.count <= remaining else { throw ContractError.limitExceeded("sourceBytes") }
            remaining -= source.text.utf8.count
        }
    }
    /// An expansion's invocation may be the macro call that produced the token
    /// (macro expansion runs before parsing), so only its span is checked.
    package func validate(_ origin: NotationOrigin) throws {
        let documents = [primary] + definitions
        let spans = origin.spans + origin.expansions.flatMap { [$0.invocation] + ($0.definition.map { [$0] } ?? []) }
        guard !origin.spans.isEmpty else { throw ContractError.invalid("Notation origin needs a source span") }
        for expansion in origin.expansions {
            guard expansion.generatedRelation == nil else {
                throw ContractError.invalid("Generated relation provenance is not produced by the one grammar")
            }
            guard [expansion.pinnedDefinition != nil, expansion.fontDefinition != nil, expansion.operatorDefinition != nil, expansion.relationDefinition != nil].filter({ $0 }).count <= 1 else {
                throw ContractError.invalid("Expansion has conflicting finite authorities")
            }
            if let relation = expansion.relationDefinition {
                try relation.validate()
                guard expansion.definition == nil, expansion.macroName.utf8.elementsEqual(relation.macroName.utf8) else {
                    throw ContractError.invalid("Finite relation invocation/definition mismatch")
                }
                for source in relation.definitionSources {
                    try source.validate(.init(source:source.key,start:0,end:source.text.utf8.count))
                }
            }
            if let op = expansion.operatorDefinition {
                try op.validate()
                guard expansion.definition == nil, expansion.macroName == op.macroName else {
                    throw ContractError.invalid("Finite operator invocation/definition mismatch")
                }
                try op.replacement.validate(op.definitionSpan)
            }
            if let font = expansion.fontDefinition {
                try font.validate()
                guard expansion.definition == nil, expansion.macroName == font.macroName else {
                    throw ContractError.invalid("Pinned font companion invocation mismatch")
                }
                try font.replacement.validate(font.definitionSpan)
            }
            if let pinned = expansion.pinnedDefinition {
                try pinned.validate()
                guard expansion.definition == nil, expansion.macroName == pinned.macroName else {
                    throw ContractError.invalid("Pinned alias invocation/definition mismatch")
                }
                try pinned.replacement.validate(pinned.definitionSpan)
            }
        }
        for span in spans {
            guard let document = documents.first(where: { $0.key == span.source }) else {
                throw ContractError.invalid("Unknown source revision in provenance")
            }
            try document.validate(span)
        }
    }
}
