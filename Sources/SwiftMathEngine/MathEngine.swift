import Foundation
import RhoeMathModel
import RhoeMathCatalog
import SwiftMathStructural

/// Selects request-local macro handling. Definitions in source never persist across calls.
public enum MathMacroPolicy: Sendable { case source, disabled }
public enum MathMode: Sendable { case inline, display }

/// One original TeX \def declaration, with its own immutable source identity.
public struct MathMacroDefinition: Sendable {
    public let source: String
    public let documentID: String
    public let revision: UInt64
    public init(source: String, documentID: String, revision: UInt64 = 0) {
        self.source = source; self.documentID = documentID; self.revision = revision
    }
}

/// Definitions are installed into a fresh namespace for each compilation.
public struct MathMacroSet: Sendable {
    public let definitions: [MathMacroDefinition]
    public init(_ definitions: [MathMacroDefinition]) { self.definitions = definitions }
}


public struct MathResourceLimits: Sendable {
    public var sourceBytes = 65_536
    public var tokens = 16_384
    public var expansionSteps = 1_000
    public var nodes = 16_384
    public var depth = 128
    public var drawOperations = 65_536
    public init() {}
    package var internalValue: EngineBudgets {
        .init(sourceBytes: sourceBytes, tokens: tokens, expansionSteps: expansionSteps,
              nodes: nodes, depth: depth, drawOperations: drawOperations)
    }
}

/// Selects the tag side; an optional layout width places tags at that edge.
public enum MathEquationTagSide: Sendable { case left, right }

public struct MathCompileOptions: Sendable {
    public var mode: MathMode = .inline
    public var documentID = "math"
    public var revision: UInt64 = 0
    public var macros: MathMacroPolicy = .source
    public var macroSet = MathMacroSet([])
    /// First automatic equation number for this compilation; nil selects 1.
    public var startingEquationNumber: Int? = nil
    public var equationTagSide: MathEquationTagSide = .right
    /// Report KaTeX's nonfatal math-mode `\sout` strictness warning.
    public var warnMathModeSout = false
    public var limits = MathResourceLimits()
    public init() {}
}

/// Half-open UTF-8 byte offsets in the specified source revision.
public struct MathSourceRange: Sendable, Equatable {
    public let documentID: String
    public let revision: UInt64
    public let start: Int
    public let end: Int
}
public struct MathDiagnosticCode: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}
public enum MathDiagnosticSeverity: String, Sendable { case note, warning, error }
public struct MathDiagnostic: Sendable, Equatable {
    public let code: MathDiagnosticCode
    public let severity: MathDiagnosticSeverity
    public let message: String
    public let ranges: [MathSourceRange]
    package init(_ diagnostic: Diagnostic) {
        code = .init(rawValue: diagnostic.code.rawValue); severity = .init(rawValue: diagnostic.severity.rawValue) ?? .error; message = diagnostic.message
        ranges = diagnostic.spans.map { .init(documentID: $0.source.documentID, revision: $0.source.revision, start: $0.start, end: $0.end) }
    }
}
public struct MathCompilationError: Error, Sendable {
    public let diagnostics: [MathDiagnostic]
    package init(_ diagnostics: [MathDiagnostic]) { self.diagnostics = diagnostics }
}
public struct MathOutputError: Error, Sendable {
    public enum Kind: String, Sendable { case unavailable, unsupported, failed }
    public let kind: Kind
    public let message: String
    public let diagnostics: [MathDiagnostic]
    package init(_ kind: Kind, _ message: String, diagnostics: [MathDiagnostic] = []) {
        self.kind = kind; self.message = message; self.diagnostics = diagnostics
    }
}
public struct MathMLResult: Sendable {
    public let markup: String
    public let stylesheet: String
    public let diagnostics: [MathDiagnostic]
}

/// Opaque live compilation; it cannot be decoded into an authenticated result.
public struct CompiledMath: Sendable {
    package enum Storage: Sendable { case macro(AuthenticatedMacroCompilation), plain(ValidatedNotationDocument) }
    package let storage: Storage
    package let registry: RegistrySnapshot
    public let source: String
    public let options: MathCompileOptions

    /// Optional nonfatal source diagnostics for the completed compilation.
    public var diagnostics: [MathDiagnostic] {
        guard options.warnMathModeSout else { return [] }
        let document: ValidatedNotationDocument
        switch storage {
        case .macro(let value): document = value.notation
        case .plain(let value): document = value
        }
        let nodes = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
        return document.draft.nodes.compactMap { node in
            guard node.presentationIntent?.enclosure == .sout,
                  case .row(let children) = node.kind, children.count == 1,
                  let body = nodes[children[0]] else { return nil }
            // Text-mode strikeout is represented by its own authenticated text box.
            if case .macroBoxScope(let command, _, _, _, _, _) = body.textIntent, command == "\\sout" { return nil }
            let commandCount = max(0, node.origin.spans.count - body.origin.spans.count)
            let ranges = node.origin.spans.prefix(commandCount).map {
                MathSourceRange(documentID: $0.source.documentID, revision: $0.source.revision, start: $0.start, end: $0.end)
            }
            return MathDiagnostic(code: "mathVsSout", severity: "warning", message: "LaTeX's \\sout works only in text mode", ranges: ranges)
        }
    }

    /// The starting value for the next separately compiled expression.
    public var nextEquationNumber: Int {
        let document: ValidatedNotationDocument
        switch storage {
        case .macro(let value): document = value.notation
        case .plain(let value): document = value
        }
        let numbers = document.draft.nodes.flatMap { node -> [Int] in
            guard case .table(_, let intent) = node.kind else { return [] }
            return intent.rowTags.compactMap { if case .automatic(let n) = $0.kind { return n }; return nil }
        }
        return numbers.max().map { $0 + 1 } ?? options.startingEquationNumber ?? 1
    }
}

/// Structural operations do not load physical fonts or platform rendering frameworks.
public struct MathEngine: Sendable {
    public init() {}

    public func compile(_ source: String, options: MathCompileOptions = .init()) throws -> CompiledMath {
        do {
            let registry = try RegistrySnapshot.w24EverydaySource()
            let document = SourceDocument(key: .init(documentID: options.documentID, revision: options.revision), text: source, profile: W24Contract.sourceProfile)
            guard options.macros == .source || options.macroSet.definitions.isEmpty else {
                throw MathCompilationError([.init(code: "invalidMacroConfiguration", severity: "error", message: "Caller definitions require source macro mode", ranges: [])])
            }
            let definitions = options.macroSet.definitions.map { definition in
                SourceDocument(key: .init(documentID: definition.documentID, revision: definition.revision), text: definition.source, profile: W24Contract.sourceProfile)
            }
            guard options.startingEquationNumber.map({ $0 > 0 }) ?? true else {
                throw MathCompilationError([.init(code: "invalidEquationNumber", severity: "error", message: "The starting equation number must be positive", ranges: [])])
            }
            let request = try CompileRequest(sources: .init(primary: document, definitions: definitions), registry: registry.identity,
                mode: options.mode == .inline ? .inline : .display, budgets: options.limits.internalValue,
                startingEquationNumber: options.startingEquationNumber, equationTagsOnLeft: options.equationTagSide == .left ? true : nil)
            let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
            switch options.macros {
            case .source:
                switch try engine.compileMacro(.init(compile: request, selection: .sharedV15)) {
                case .compiled(let value): return .init(storage: .macro(value), registry: registry, source: source, options: options)
                case .rejected(let diagnostics): throw MathCompilationError(diagnostics.map(MathDiagnostic.init))
                }
            case .disabled:
                switch try engine.compile(request) {
                case .compiled(let value): return .init(storage: .plain(value), registry: registry, source: source, options: options)
                case .rejected(let diagnostics): throw MathCompilationError(diagnostics.map(MathDiagnostic.init))
                case .notRun: throw MathCompilationError([.init(code: "notRun", severity: "error", message: "Compiler did not run", ranges: [])])
                }
            }
        } catch let error as MathCompilationError { throw error }
        catch { throw MathCompilationError([.init(code: "request", severity: "error", message: String(describing: error), ranges: [])]) }
    }

    public func presentationMathML(_ expression: CompiledMath) throws -> MathMLResult {
        try export(expression, target: .presentationW23)
    }
    public func mathMLCore(_ expression: CompiledMath) throws -> MathMLResult {
        try export(expression, target: .candidate2025)
    }
    private func export(_ expression: CompiledMath, target: CoreTarget) throws -> MathMLResult {
        do {
            let engine = StructuralEngine(registry: expression.registry, middleSpacing: .classlessMiddle,
                                          presentationPolicy: target == .candidate2025 ? .core2025V2 : .structuralW26)
            let result: CoreExportOutcome
            switch expression.storage {
            case .macro(let value): result = try engine.exportMacro(value, target: target)
            case .plain(let value): result = try engine.export(value, target: target)
            }
            switch result {
            case .exported(let output): return .init(markup: output.markup, stylesheet: output.css, diagnostics: output.diagnostics.map(MathDiagnostic.init))
            case .unavailable(let d): throw MathOutputError(.unavailable, "MathML is unavailable", diagnostics: d.map(MathDiagnostic.init))
            case .unsupported(let d): throw MathOutputError(.unsupported, "This MathML policy does not support the expression", diagnostics: d.map(MathDiagnostic.init))
            case .failed(let d): throw MathOutputError(.failed, "MathML export failed", diagnostics: d.map(MathDiagnostic.init))
            }
        } catch let error as MathOutputError { throw error }
        catch { throw MathOutputError(.failed, String(describing: error)) }
    }
}

extension MathDiagnostic {
    package init(code: String, severity: String, message: String, ranges: [MathSourceRange]) {
        self.code = .init(rawValue: code); self.severity = .init(rawValue: severity) ?? .error; self.message = message; self.ranges = ranges
    }
}
