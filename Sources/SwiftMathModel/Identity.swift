import Foundation

package enum EngineContract {
    package static let revision = "W01.ENGINE.v1"
    package static let schemaVersion = 1
    package static let katexCommit = "6ea2dc97188f0cc282e05a9690418ae7fe5457ba"
}

/// A value that breaks the engine's internal rules. Public entry points turn
/// it into a ``FormulaFailure``.
package enum ContractError: Error, Equatable, Sendable {
    /// The value is invalid; the string says why.
    case invalid(String)
    /// A limit was exceeded; the string names it.
    case limitExceeded(String)
}

extension ContractError {
    /// The error as a failure's message: the reason, or the limit that was exceeded.
    package var message: String {
        switch self {
        case .invalid(let reason): reason
        case .limitExceeded(let limit): "Limit exceeded: " + limit
        }
    }

    /// A failure's message for an error from inside the engine: a contract
    /// error's ``message``, the `message` of an internal failure, or the text
    /// of an error case such as `unsupported("…")`; otherwise its description.
    package static func message(for error: any Error) -> String {
        if let contract = error as? ContractError { return contract.message }
        let mirror = Mirror(reflecting: error)
        if let message = mirror.children.first(where: { $0.label == "message" })?.value as? String { return message }
        if mirror.displayStyle == .enum, mirror.children.count == 1, let text = mirror.children.first?.value as? String {
            return text
        }
        return String(describing: error)
    }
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
    /// Additive selector. Declaring it does not admit a compiler or RC1 parity.
    case katex0191 = "KaTeXCompatibility.v0_19_1"
}

package enum LayoutProfile: String, Codable, Hashable, Sendable {
    case katexEveryday = "RhoeTeX.W24.v1"
    /// The one grammar's KaTeX layout with text; resource bytes are reused.
    case kaTeXSharedText = "RC1.S2.RhoeTeX.macro.shared.v15"
    /// The one grammar's OpenType layout with text and structures.
    case openTypeSharedText = "RC1.S2.OpenType.macro.shared.v15"
    case katex019 = "KaTeXGeometry.v0_19_0"
    /// Explicit W16 compatibility contexts; preparation alone is not native admission.
    case rhoeTeXFeaturesV1 = "RhoeTeXFeatures.v1"
}

/// How a formula is set: in running text, or as a display on its own line.
public enum MathMode: String, Codable, Hashable, Sendable {
    /// Text style, as KaTeX's `displayMode: false`.
    case inline
    /// Display style, as KaTeX's `displayMode: true`.
    case display
}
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
        case .script: return MathSize(rawValue: scripts.0) ?? self
        case .scriptScript: return MathSize(rawValue: scripts.1) ?? self
        }
    }
    /// The style whose font-metric set KaTeX uses at this size (getGlobalMetrics).
    package var metricStyle: MathStyle { rawValue >= 5 ? .text : rawValue >= 3 ? .script : .scriptScript }
}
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

/// Limits that bound the work of one render, so that untrusted input cannot
/// exhaust time or memory. A formula that exceeds a limit fails with a
/// `resourceExhausted` diagnostic. Every limit must be positive.
public struct EngineBudgets: Codable, Hashable, Sendable {
    /// The longest source, in UTF-8 bytes.
    public var sourceBytes: Int
    /// The most tokens the lexer produces.
    public var tokens: Int
    /// The most macro expansions. ``RenderOptions/maxExpand`` is KaTeX's own
    /// limit on the same count; a larger `maxExpand` raises this one with it.
    public var expansionSteps: Int
    /// The most nodes in the formula tree.
    public var nodes: Int
    /// The deepest nesting of groups and structures.
    public var depth: Int
    /// The most glyphs, rules and paths in a native drawing.
    public var drawOperations: Int
    /// Budgets with the given limits; the defaults suit formulas from untrusted sources.
    ///
    /// - Parameters:
    ///   - sourceBytes: The longest source, in UTF-8 bytes.
    ///   - tokens: The most tokens the lexer produces.
    ///   - expansionSteps: The most macro expansions.
    ///   - nodes: The most nodes in the formula tree.
    ///   - depth: The deepest nesting of groups and structures.
    ///   - drawOperations: The most glyphs, rules and paths in a native drawing.
    public init(sourceBytes: Int = 65_536, tokens: Int = 16_384, expansionSteps: Int = 1_000,
                nodes: Int = 16_384, depth: Int = 128, drawOperations: Int = 65_536) {
        self.sourceBytes = sourceBytes; self.tokens = tokens; self.expansionSteps = expansionSteps
        self.nodes = nodes; self.depth = depth; self.drawOperations = drawOperations
    }
    /// Checks that every limit is positive. The engines call it before a render.
    ///
    /// - Throws: ``FormulaFailure`` with the stage ``FormulaFailure/Stage/request``
    ///   when a limit is zero or negative.
    public func validate() throws {
        guard [sourceBytes, tokens, expansionSteps, nodes, depth, drawOperations].allSatisfy({ $0 > 0 }) else {
            throw FormulaFailure(.request, "Budgets must be positive")
        }
    }
}

/// An error, warning or note about a formula, with the source it refers to.
public struct Diagnostic: Codable, Hashable, Sendable {
    /// How serious a diagnostic is.
    public enum Severity: String, Codable, Hashable, Sendable {
        /// Information that needs no action.
        case note
        /// The formula was rendered, but not exactly as written.
        case warning
        /// The formula, or part of it, could not be rendered.
        case error
    }
    /// What kind of problem a diagnostic reports.
    public enum Code: String, Codable, Hashable, Sendable {
        /// The source is not valid TeX, for example an unbalanced brace.
        case invalidSyntax
        /// The source is valid TeX but not a valid formula, for example `\frac` with one argument.
        case invalidNotation
        /// The source uses a command or option the engine does not support.
        case unsupportedFeature
        /// A font has no glyph for a character.
        case missingGlyph
        /// A font could not be read.
        case malformedFont
        /// A font or resource is not the one the engine expects.
        case resourceMismatch
        /// The formula exceeded one of the ``EngineBudgets``.
        case resourceExhausted
        /// The output cannot show part of the formula exactly.
        case fidelityLoss
        /// The task running the render was cancelled.
        case cancelled
    }
    /// The part of the engine that reported a diagnostic.
    public enum Component: String, Codable, Hashable, Sendable {
        /// The TeX parser and macro expander.
        case source
        /// The checked formula tree the parser builds.
        case notation
        /// Font loading and checking.
        case resources
        /// Native layout.
        case layout
        /// Native drawing.
        case drawing
        /// MathML export.
        case mathML
        /// Typst export.
        case typst
        /// Office Math (OMML) export.
        case omml
        /// OpenDocument formula (MathML and StarMath) export.
        case odf
    }
    /// What kind of problem this is.
    public let code: Code
    /// How serious it is.
    public let severity: Severity
    /// The part of the engine that reported it.
    public let component: Component
    package let sourceProfile: SourceProfile
    /// The engine's identifier for the feature concerned, when there is one.
    /// It helps to report a problem; it is not stable across releases.
    public let featureID: String?
    /// The parts of the source the diagnostic refers to.
    public let spans: [SourceSpan]
    /// A description for people.
    public let message: String
    package init(code: Code, severity: Severity, component: Component, sourceProfile: SourceProfile,
                featureID: String? = nil, spans: [SourceSpan] = [], message: String) {
        self.code = code; self.severity = severity; self.component = component; self.sourceProfile = sourceProfile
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

/// The value of an optional that an invariant says is present. A broken
/// invariant throws ``ContractError/invalid(_:)`` instead of crashing.
package func required<T>(_ value: T?, _ what: @autoclosure () -> String) throws -> T {
    guard let value else { throw ContractError.invalid("Missing " + what()) }
    return value
}
