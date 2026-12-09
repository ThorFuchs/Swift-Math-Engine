import Foundation

package enum EngineContract {
    package static let revision = "W01.ENGINE.v1"
    package static let schemaVersion = 1
    package static let katexCommit = "6ea2dc97188f0cc282e05a9690418ae7fe5457ba"
}

public enum ContractError: Error, Equatable, Sendable {
    case invalid(String)
    case limitExceeded(String)
}

/// A checked digest supplied by an asset/registry admission step, not a hash of a Swift object.
package struct SHA256Digest: Hashable, Sendable, Codable {
    package let hex: String
    package init(_ hex: String) throws {
        guard hex.utf8.count == 64,
              hex.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else {
            throw ContractError.invalid("SHA-256 must contain 64 lowercase hexadecimal digits")
        }
        self.hex = hex
    }
    package init(from decoder: any Decoder) throws {
        try self.init(decoder.singleValueContainer().decode(String.self))
    }
    package func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(hex)
    }
}

package enum SourceProfile: String, Codable, Hashable, Sendable {
    case katex019 = "KaTeXCompatibility.v0_19_0"
    /// Additive W23 selector. Declaring it does not admit a compiler or RC1 parity.
    case katex0191 = "KaTeXCompatibility.v0_19_1"
    /// Explicit text-construction capability; never an alias for the old source profile.
    case katex0191TextV1 = "KaTeXCompatibility.v0_19_1.text.v1"
    /// Separate finite Unicode text source selection; v1 stays frozen.
    case katex0191TextV2 = "KaTeXCompatibility.v0_19_1.text.v2"
    case katex0191TextV3 = "KaTeXCompatibility.v0_19_1.text.v3"
    case katex0191TextV4 = "KaTeXCompatibility.v0_19_1.text.v4"
    case katex0191RawDataLiteralV1 = "KaTeXCompatibility.v0_19_1.htmlDataLiteral.v1"
}

package enum LayoutProfile: String, Codable, Hashable, Sendable {
    /// Additive structural selection; backend implementation/admission is separate.
    case openTypeW25 = "OpenTypeMath.W25.v1"
    /// Additive signed-table/rule context; implementation and native admission are separate.
    case openTypeW25V2 = "OpenTypeMath.W25.v2"
    case openTypeW25V3 = "OpenTypeMath.W25.v3"
    case openTypeW25V4 = "OpenTypeMath.W25.v4"
    /// Explicit two-scalar additive context; old profiles and defaults stay frozen.
    case openTypeW25V5 = "OpenTypeMath.W25.v5"
    /// Explicit experimental layout; historical W25 profiles remain frozen.
    case openTypeRC1BraceLabelsV1 = "OpenTypeMath.RC1.brace-labels.v1"
    case rhoeTeXW24 = "RhoeTeX.W24.v1"
    /// Explicit finite macro-symbol geometry; W24 resource bytes are reused.
    case rhoeTeXMacroSymbolsV1 = "RC1.S2.RhoeTeX.macro.symbols.v1"
    case rhoeTeXMacroScriptsV1 = "RC1.S2.RhoeTeX.macro.symbols-scripts.v1"
    case rhoeTeXMacroStructuresV1 = "RC1.S2.RhoeTeX.macro.structures.v1"
    case rhoeTeXMacroStructuresV2 = "RC1.S2.RhoeTeX.macro.structures.v2"
    case rhoeTeXMacroDefinitionsV1 = "RC1.S2.RhoeTeX.macro.definitions.v1"
    case rhoeTeXMacroDefinitionsV2 = "RC1.S2.RhoeTeX.macro.definitions.v2"
    case rhoeTeXMacroBuiltinsV1 = "RC1.S2.RhoeTeX.macro.builtins.v1"
    case rhoeTeXMacroSharedV1 = "RC1.S2.RhoeTeX.macro.shared.v1"
    case rhoeTeXMacroSharedV2 = "RC1.S2.RhoeTeX.macro.shared.v2"
    case rhoeTeXMacroSharedV3 = "RC1.S2.RhoeTeX.macro.shared.v3"
    case rhoeTeXMacroSharedV4 = "RC1.S2.RhoeTeX.macro.shared.v4"
    case rhoeTeXMacroSharedV5 = "RC1.S2.RhoeTeX.macro.shared.v5"
    case rhoeTeXMacroSharedV6 = "RC1.S2.RhoeTeX.macro.shared.v6"
    case rhoeTeXMacroSharedV7 = "RC1.S2.RhoeTeX.macro.shared.v7"
    case rhoeTeXMacroSharedV8 = "RC1.S2.RhoeTeX.macro.shared.v8"
    case rhoeTeXMacroSharedV9 = "RC1.S2.RhoeTeX.macro.shared.v9"
    case rhoeTeXMacroSharedV10 = "RC1.S2.RhoeTeX.macro.shared.v10"
    case rhoeTeXMacroSharedV11 = "RC1.S2.RhoeTeX.macro.shared.v11"
    case rhoeTeXMacroSharedV12 = "RC1.S2.RhoeTeX.macro.shared.v12"
    case rhoeTeXMacroSharedV13 = "RC1.S2.RhoeTeX.macro.shared.v13"
    case rhoeTeXMacroSharedV15 = "RC1.S2.RhoeTeX.macro.shared.v15"
    case rhoeTeXMacroSharedV14 = "RC1.S2.RhoeTeX.macro.shared.v14"
    case openTypeW24 = "OpenTypeMath.W24.v1"
    /// Explicit macro-symbol source and layout identity.
    case openTypeMacroSymbolsV1 = "RC1.S2.OpenType.macro.symbols.v1"
    case openTypeMacroScriptsV1 = "RC1.S2.OpenType.macro.symbols-scripts.v1"
    case openTypeMacroStructuresV1 = "RC1.S2.OpenType.macro.structures.v1"
    case openTypeMacroStructuresV2 = "RC1.S2.OpenType.macro.structures.v2"
    case openTypeMacroDefinitionsV1 = "RC1.S2.OpenType.macro.definitions.v1"
    case openTypeMacroDefinitionsV2 = "RC1.S2.OpenType.macro.definitions.v2"
    case openTypeMacroBuiltinsV1 = "RC1.S2.OpenType.macro.builtins.v1"
    case openTypeMacroSharedV1 = "RC1.S2.OpenType.macro.shared.v1"
    case openTypeMacroSharedV2 = "RC1.S2.OpenType.macro.shared.v2"
    case openTypeMacroSharedV3 = "RC1.S2.OpenType.macro.shared.v3"
    case openTypeMacroSharedV4 = "RC1.S2.OpenType.macro.shared.v4"
    case openTypeMacroSharedV5 = "RC1.S2.OpenType.macro.shared.v5"
    case openTypeMacroSharedV6 = "RC1.S2.OpenType.macro.shared.v6"
    case openTypeMacroSharedV7 = "RC1.S2.OpenType.macro.shared.v7"
    case openTypeMacroSharedV8 = "RC1.S2.OpenType.macro.shared.v8"
    case openTypeMacroSharedV9 = "RC1.S2.OpenType.macro.shared.v9"
    case openTypeMacroSharedV10 = "RC1.S2.OpenType.macro.shared.v10"
    case openTypeMacroSharedV11 = "RC1.S2.OpenType.macro.shared.v11"
    case openTypeMacroSharedV12 = "RC1.S2.OpenType.macro.shared.v12"
    case openTypeMacroSharedV13 = "RC1.S2.OpenType.macro.shared.v13"
    case openTypeMacroSharedV15 = "RC1.S2.OpenType.macro.shared.v15"
    case openTypeMacroSharedV14 = "RC1.S2.OpenType.macro.shared.v14"
    case katex019 = "KaTeXGeometry.v0_19_0"
    /// Explicit W08 native quality policy; capability still requires a matching backend/context/card.
    case rhoeTeXQualityV1 = "RhoeTeXQuality.v1"
    case rhoeTeXFontStyleV1 = "RhoeTeXFontStyle.v1"
    case rhoeTeXOperatorDelimiterV1 = "RhoeTeXOperatorDelimiter.v1"
    // Explicit future geometry context; the admitted v1 producer/card stays frozen.
    case rhoeTeXOperatorDelimiterV2 = "RhoeTeXOperatorDelimiter.v2"
    /// Opt-in W12 classless-middle policy. Requires its own implemented context and admission.
    case rhoeTeXOperatorDelimiterV3 = "RhoeTeXOperatorDelimiter.v3"
    case rhoeTeXTableV1 = "RhoeTeXTable.v1"
    case rhoeTeXTableV2 = "RhoeTeXTable.v2"
    case rhoeTeXAuthoringV1 = "RhoeTeXAuthoring.v1"
    case rhoeTeXAuthoringV2 = "RhoeTeXAuthoring.v2"
    /// Explicit W16 compatibility contexts; preparation alone is not native admission.
    case rhoeTeXFeaturesV1 = "RhoeTeXFeatures.v1"
    case rhoeTeXFeaturesV2 = "RhoeTeXFeatures.v2"
    case rhoeTeXFeaturesV3 = "RhoeTeXFeatures.v3"
    case rhoeTeXFeaturesV4 = "RhoeTeXFeatures.v4"
    case rhoeTeXFeaturesV5 = "RhoeTeXFeatures.v5"
    case rhoeTeXFeaturesV6 = "RhoeTeXFeatures.v6"
    /// Opt-in W20 zero-content ordinary-fraction repair; requires its own admission.
    case rhoeTeXFeaturesV7 = "RhoeTeXFeatures.v7"
    case openTypeV1 = "OpenTypeMath.v1"
    /// W17 finite raw-glyph atoms/scripts; requires its own actual O0/O1 admission.
    case openTypeO1 = "OpenTypeMath.O1.v1"
    /// Explicit corrected effective-root-axis policy; historical O1 stays addressable.
    case openTypeO1V2 = "OpenTypeMath.O1.v2"
    /// Finite ordinary-fraction extension; requires actual B/C provider/layout admission.
    case openTypeO2 = "OpenTypeMath.O2.v1"
    /// Explicit W19 delimiters; runtime admission requires its own checked card.
    case openTypeO3 = "OpenTypeMath.O3.v1"
    /// Candidate common-source contexts; require new checked resources/producers/cards.
    case rhoeTeXW23 = "RhoeTeX.W23.v1"
    case rhoeTeXW23RawDataLiteralV1 = "RhoeTeX.W23.RawDataLiteral.v1"
    case openTypeW23 = "OpenTypeMath.W23.v1"
}

public enum MathMode: String, Codable, Hashable, Sendable { case inline, display }
package enum MathStyle: String, Codable, Hashable, Sendable { case display, text, script, scriptScript }
public enum Backend: String, Codable, Hashable, Sendable { case source, notation, resources, layout, quartz, core }
package enum CapabilityState: String, Codable, Hashable, Sendable {
    case notImplemented, supported, unsupported, unverified, requiresCSS
}

package struct RegistryIdentity: Codable, Hashable, Sendable {
    package let revision: String
    package let digest: SHA256Digest
    package init(revision: String, digest: SHA256Digest) {
        self.revision = revision; self.digest = digest
    }
}

package struct NodeID: RawRepresentable, Codable, Hashable, Sendable {
    package let rawValue: UInt32
    package init(rawValue: UInt32) { self.rawValue = rawValue }
}

public struct EngineBudgets: Codable, Hashable, Sendable {
    public var sourceBytes: Int
    public var tokens: Int
    public var expansionSteps: Int
    public var nodes: Int
    public var depth: Int
    public var drawOperations: Int
    public init(sourceBytes: Int = 65_536, tokens: Int = 16_384, expansionSteps: Int = 1_000,
                nodes: Int = 16_384, depth: Int = 128, drawOperations: Int = 65_536) {
        self.sourceBytes = sourceBytes; self.tokens = tokens; self.expansionSteps = expansionSteps
        self.nodes = nodes; self.depth = depth; self.drawOperations = drawOperations
    }
    public func validate() throws {
        guard [sourceBytes, tokens, expansionSteps, nodes, depth, drawOperations].allSatisfy({ $0 > 0 }) else {
            throw ContractError.invalid("Budgets must be positive")
        }
    }
}

public struct Diagnostic: Codable, Hashable, Sendable {
    public enum Severity: String, Codable, Hashable, Sendable { case note, warning, error }
    public enum Code: String, Codable, Hashable, Sendable {
        case invalidSyntax, invalidNotation, unsupportedFeature, missingGlyph, malformedFont
        case resourceMismatch, resourceExhausted, fidelityLoss, cancelled
    }
    public let code: Code
    public let severity: Severity
    public let backend: Backend
    package let sourceProfile: SourceProfile
    public let featureID: String?
    public let spans: [SourceSpan]
    public let message: String
    package init(code: Code, severity: Severity, backend: Backend, sourceProfile: SourceProfile,
                featureID: String? = nil, spans: [SourceSpan] = [], message: String) {
        self.code = code; self.severity = severity; self.backend = backend; self.sourceProfile = sourceProfile
        self.featureID = featureID; self.spans = spans; self.message = message
    }
}

package enum InspectionEncoding {
    /// Stable object-key ordering within schema 1. Not a cross-version canonical hashing format.
    package static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }
}
