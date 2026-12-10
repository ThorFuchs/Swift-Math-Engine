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
}

package enum LayoutProfile: String, Codable, Hashable, Sendable {
    /// Explicit two-scalar additive context; old profiles and defaults stay frozen.
    case openTypeW25V5 = "OpenTypeMath.W25.v5"
    /// Explicit experimental layout; historical W25 profiles remain frozen.
    case openTypeRC1BraceLabelsV1 = "OpenTypeMath.RC1.brace-labels.v1"
    case rhoeTeXW24 = "RhoeTeX.W24.v1"
    /// The one grammar's KaTeX layout with text; W24 resource bytes are reused.
    case kaTeXSharedText = "RC1.S2.RhoeTeX.macro.shared.v15"
    case openTypeW24 = "OpenTypeMath.W24.v1"
    /// The one grammar's OpenType layout with text and structures.
    case openTypeSharedText = "RC1.S2.OpenType.macro.shared.v15"
    case katex019 = "KaTeXGeometry.v0_19_0"
    /// Explicit W16 compatibility contexts; preparation alone is not native admission.
    case rhoeTeXFeaturesV1 = "RhoeTeXFeatures.v1"
}

public enum MathMode: String, Codable, Hashable, Sendable { case inline, display }
package enum MathStyle: String, Codable, Hashable, Sendable { case display, text, script, scriptScript }

/// KaTeX's sizing commands (src/functions/sizing.js, src/Options.js): eleven
/// sizes from \tiny to \Huge, where \normalsize is 6.
package enum MathSize: Int, Codable, Hashable, Sendable, CaseIterable {
    case tiny = 1, sixptsize, scriptsize, footnotesize, small, normalsize, large, Large, LARGE, huge, Huge

    package static let commands = ["\\tiny", "\\sixptsize", "\\scriptsize", "\\footnotesize", "\\small",
                                   "\\normalsize", "\\large", "\\Large", "\\LARGE", "\\huge", "\\Huge"]
    private static let multipliers = [0.5, 0.6, 0.7, 0.8, 0.9, 1.0, 1.2, 1.44, 1.728, 2.074, 2.488]
    /// sizeStyleMap: the size of script and scriptscript style at each text size.
    private static let scriptSizes = [(1, 1), (1, 1), (1, 1), (2, 1), (2, 1), (3, 1), (4, 2), (6, 3), (7, 6), (8, 7), (10, 9)]

    package init?(command: String) {
        guard let index = Self.commands.firstIndex(of: command) else { return nil }
        self.init(rawValue: index + 1)
    }
    package var command: String { Self.commands[rawValue - 1] }
    /// The font size relative to \normalsize.
    package var multiplier: Double { Self.multipliers[rawValue - 1] }
    /// The MathML `mathsize` value, spelled as KaTeX spells the multiplier.
    package var mathMLSize: String {
        ["0.5em", "0.6em", "0.7em", "0.8em", "0.9em", "1em", "1.2em", "1.44em", "1.728em", "2.074em", "2.488em"][rawValue - 1]
    }
    /// The size that `style` takes at this text size (KaTeX's sizeAtStyle).
    package func atStyle(_ style: MathStyle) -> MathSize {
        let scripts = Self.scriptSizes[rawValue - 1]
        switch style {
        case .display, .text: return self
        case .script: return MathSize(rawValue: scripts.0)!
        case .scriptScript: return MathSize(rawValue: scripts.1)!
        }
    }
    /// The style whose font-metric set KaTeX uses at this size (getGlobalMetrics).
    package var metricStyle: MathStyle { rawValue >= 5 ? .text : rawValue >= 3 ? .script : .scriptScript }
}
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
