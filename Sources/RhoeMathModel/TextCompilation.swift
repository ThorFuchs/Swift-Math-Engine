/// Explicit source selection for the first bounded, text-only construction
/// capability. It does not admit user macros, a native profile or a release.
public enum TextSelection: String, Codable, Hashable, Sendable {
    case inlineTextV1 = "E26.text.inline.v1"
    case inlineTextV2 = "E26.text.inline.v2"
    case inlineTextV3 = "E26.text.inline.v3"
    case inlineTextV4 = "E26.text.inline.v4"

    public var sourceProfile: SourceProfile {
        switch self { case .inlineTextV1: .katex0191TextV1; case .inlineTextV2: .katex0191TextV2; case .inlineTextV3: .katex0191TextV3; case .inlineTextV4: .katex0191TextV4 }
    }
    public var compilerProducer: String {
        switch self { case .inlineTextV1: TextCompilationContract.compilerProducer; case .inlineTextV2: TextCompilationContract.unicodeCompilerProducer; case .inlineTextV3: TextCompilationContract.accentCompilerProducer; case .inlineTextV4: TextCompilationContract.expandedCompilerProducer }
    }
}

public struct TextCompileRequest: Codable, Hashable, Sendable {
    public let compile: CompileRequest
    public let selection: TextSelection

    public init(compile: CompileRequest, selection: TextSelection = .inlineTextV1) throws {
        guard compile.sources.primary.profile == selection.sourceProfile,
              compile.sources.definitions.isEmpty,
              compile.registry == (try W24Contract.sourceRegistry) else {
            throw ContractError.invalid("Text request requires its explicit source profile and W24 base registry")
        }
        self.compile = compile; self.selection = selection
    }

    private enum CodingKeys: String, CodingKey { case compile, selection }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(compile: c.decode(CompileRequest.self, forKey: .compile),
                      selection: c.decode(TextSelection.self, forKey: .selection))
    }
}

/// A saved inspection is data only. Decoding it never creates a live authority.
public struct TextCompilationInspection: Codable, Hashable, Sendable {
    public let request: TextCompileRequest
    public let draft: NotationDraft
    package init(request: TextCompileRequest, draft: NotationDraft) {
        self.request = request; self.draft = draft
    }
}

/// A live value is issued only by a compiler in this package after the actual
/// parse and validation. It is intentionally not Codable or publicly creatable.
public struct AuthenticatedTextCompilation: Sendable {
    public let request: TextCompileRequest
    package let notation: ValidatedNotationDocument
    public var inspection: TextCompilationInspection { .init(request: request, draft: notation.draft) }

    package init(request: TextCompileRequest, draft: NotationDraft) throws {
        guard draft.sources == request.compile.sources, draft.registry == request.compile.registry,
              draft.mode == request.compile.mode,
              draft.producer == .compatibilityCompiler(revision: request.selection.compilerProducer) else {
            throw ContractError.invalid("Text result does not match the actual request and producer")
        }
        self.request = request
        self.notation = try ValidatedNotationDocument(draft, budgets: request.compile.budgets, authenticatedText: true)
    }
}

public enum TextCompileOutcome: Sendable {
    case compiled(AuthenticatedTextCompilation)
    case rejected([Diagnostic])
}

public enum TextCompilationAvailability: Sendable {
    case unavailable([Diagnostic])
    case completed(TextCompileOutcome)
}

public protocol TextCompiling {
    func compileText(_ request: TextCompileRequest) throws -> TextCompileOutcome
}

public protocol TextCoreExporting {
    func exportText(_ compilation: AuthenticatedTextCompilation, target: CoreTarget) throws -> CoreExportOutcome
}

/// Structural validation supplements the single parser computation. This is not
/// a second parser and does not authenticate a decoded inspection by itself.
public enum TextCompilationContract {
    public static let notationSchemaVersion = 10
    public static let compilerProducer = "E26.B.TeX.text.inline.v1"
    public static let unicodeCompilerProducer = "E26.B.TeX.text.inline.v2"
    public static let unicodeNotationSchemaVersion = 11
    public static let accentNotationSchemaVersion = 12
    public static let accentCompilerProducer = "E26.B.TeX.text.inline.v3"
    public static let expandedNotationSchemaVersion = 13
    public static let expandedCompilerProducer = "E26.B.TeX.text.inline.v4"
    public static let pin = "8000fbd4e29cca2c0cb1e88b745af3ed2f436b66"

    package static func validate(_ draft: NotationDraft, budgets: EngineBudgets, sharedMacro: Bool = false) throws {
        let source = draft.sources.primary
        let expectedProducer = sharedMacro ? (draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV15CompilerProducer) ? MacroCompilationContract.sharedV15CompilerProducer : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV14CompilerProducer) ? MacroCompilationContract.sharedV14CompilerProducer : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV13CompilerProducer) ? MacroCompilationContract.sharedV13CompilerProducer : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV12CompilerProducer) ? MacroCompilationContract.sharedV12CompilerProducer : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV11CompilerProducer) ? MacroCompilationContract.sharedV11CompilerProducer : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV10CompilerProducer) ? MacroCompilationContract.sharedV10CompilerProducer : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV9CompilerProducer) ? MacroCompilationContract.sharedV9CompilerProducer : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV8CompilerProducer) ? MacroCompilationContract.sharedV8CompilerProducer : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV7CompilerProducer) ? MacroCompilationContract.sharedV7CompilerProducer : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV6CompilerProducer) ? MacroCompilationContract.sharedV6CompilerProducer : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV5CompilerProducer) ? MacroCompilationContract.sharedV5CompilerProducer : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV4CompilerProducer) ? MacroCompilationContract.sharedV4CompilerProducer : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV3CompilerProducer) ? MacroCompilationContract.sharedV3CompilerProducer : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV2CompilerProducer) ? MacroCompilationContract.sharedV2CompilerProducer : MacroCompilationContract.sharedCompilerProducer) : source.profile == .katex0191TextV1 ? compilerProducer
            : source.profile == .katex0191TextV2 ? unicodeCompilerProducer : source.profile == .katex0191TextV3 ? accentCompilerProducer : expandedCompilerProducer
        guard ((sharedMacro && source.profile == .katex0191) || (!sharedMacro && (source.profile == .katex0191TextV1 || source.profile == .katex0191TextV2 || source.profile == .katex0191TextV3 || source.profile == .katex0191TextV4))), (draft.sources.definitions.isEmpty || (sharedMacro && expectedProducer == MacroCompilationContract.sharedV15CompilerProducer)),
              draft.registry == (try W24Contract.sourceRegistry),
              draft.producer == .compatibilityCompiler(revision: expectedProducer) else {
            throw ContractError.invalid("Text notation has an incompatible source selection")
        }
        func validateContributor(_ span: SourceSpan) throws {
            guard let document = ([source] + draft.sources.definitions).first(where: { $0.key == span.source }) else {
                throw ContractError.invalid("Text contributor source is missing")
            }
            try document.validate(span)
        }
        var nodes: [NodeID: NotationNode] = [:]
        for node in draft.nodes { nodes[node.id] = node }
        var work: [(NodeID, TextStyleIntent?, MathAlphabet?, Int)] = [(draft.root, nil, nil, 1)]
        while let (id, inherited, inheritedAlphabet, depth) = work.popLast() {
            guard depth <= budgets.depth, let node = nodes[id] else { throw ContractError.limitExceeded("text ownership depth") }
            var childStyle = inherited
            var childAlphabet = node.fontScope ?? inheritedAlphabet
            if case .table = node.kind { childAlphabet = nil }
            if let intent = node.textIntent {
                switch intent {
                case .scope(let command, let commandSpan, let argumentSpan, let effective):
                    guard case .row = node.kind,
                          (try source.slice(commandSpan)).utf8.elementsEqual(command.rawValue.utf8),
                          commandSpan.end <= argumentSpan.start,
                          effective == (inherited ?? .init(inheritedMathFont: childAlphabet)).applying(command) else {
                        throw ContractError.invalid("Text scope command, owner or inherited style mismatch")
                    }
                    try source.validate(argumentSpan)
                    childStyle = effective
                case .macroScope(let command, _, _, _, let contributors, let effective):
                    guard sharedMacro,
                          (draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV6CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV7CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV8CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV9CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV10CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV11CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV12CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV13CompilerProducer) || (draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV14CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV15CompilerProducer))),
                          case .row = node.kind, !contributors.isEmpty,
                          contributors.count <= budgets.tokens, node.origin.spans == contributors,
                          effective == (inherited ?? .init(inheritedMathFont: childAlphabet)).applying(command) else {
                        throw ContractError.invalid("Macro text scope has invalid contributors or inherited style")
                    }
                    for span in contributors { try validateContributor(span) }
                    childStyle = effective
                case .macroBoxScope(let command, _, _, _, let contributors, let effective):
                    guard sharedMacro, expectedProducer == MacroCompilationContract.sharedV15CompilerProducer,
                          ["\\colorbox", "\\fcolorbox", "\\fbox", "\\sout", "\\tag", "\\angl"].contains(command), case .row = node.kind,
                          !contributors.isEmpty, contributors.count <= budgets.tokens, node.origin.spans == contributors,
                          effective == (inherited ?? TextStyleIntent()) else { throw ContractError.invalid("Invalid color-box text scope") }
                    for span in contributors { try validateContributor(span) }
                    childStyle = effective; childAlphabet = nil
                case .equationTagScope(let contributors, let effective):
                    guard sharedMacro, expectedProducer == MacroCompilationContract.sharedV15CompilerProducer,
                          case .row = node.kind, !contributors.isEmpty, contributors.count <= budgets.tokens,
                          node.origin.spans == contributors, effective == (inherited ?? TextStyleIntent()) else {
                        throw ContractError.invalid("Invalid authenticated equation-label scope")
                    }
                    for span in contributors { try validateContributor(span) }
                    childStyle = effective; childAlphabet = nil
                case .equationTagLeaf(let contributors, let logical):
                    guard sharedMacro, expectedProducer == MacroCompilationContract.sharedV15CompilerProducer,
                          inherited != nil, case .atom(let text, .text, .ordinary, .normal) = node.kind,
                          text == logical, logical.utf8.count == 1,
                          logical.utf8.allSatisfy({ (48...57).contains($0) || $0 == 40 || $0 == 41 }),
                          !contributors.isEmpty, contributors.count <= budgets.tokens, node.origin.spans == contributors else {
                        throw ContractError.invalid("Invalid authenticated equation-label glyph")
                    }
                    for span in contributors { try validateContributor(span) }
                case .leaf(let kind, let authoredSpan, let logical):
                    guard inherited != nil, case .atom(let text, .text, .ordinary, .normal) = node.kind,
                          text.utf8.elementsEqual(logical.utf8) else {
                        throw ContractError.invalid("Text leaf is not owned by a text scope")
                    }
                    let actual = try source.slice(authoredSpan)
                    switch kind {
                    case .space:
                        guard logical == "\u{00a0}", !actual.isEmpty,
                              actual.unicodeScalars.allSatisfy({ [9,10,13,32].contains($0.value) }) || ["\\ ","\\space","\\nobreakspace"].contains(actual) else {
                            throw ContractError.invalid("Text space does not match authored input")
                        }
                    case .ordinary:
                        let escaped = ["\\%", "\\$", "\\{", "\\}", "\\_", "\\#", "\\&"]
                        guard actual.utf8.elementsEqual(logical.utf8) || (escaped.contains(actual) && String(actual.dropFirst()).utf8.elementsEqual(logical.utf8)) ||
                              (sharedMacro && expectedProducer == MacroCompilationContract.sharedV15CompilerProducer &&
                               TextControlLiteral.resolve(actual).map { $0.kind == .ordinary && $0.logical == logical } == true) else {
                            throw ContractError.invalid("Text leaf does not match its authored spelling")
                        }
                    case .ligature: throw ContractError.invalid("Text ligatures are not selected in this construction slice")
                    }
                case .generatedLeaf(let kind, _, let contributors, let logical):
                    guard sharedMacro, (draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV5CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV6CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV7CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV8CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV9CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV10CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV11CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV12CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV13CompilerProducer) || (draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV14CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV15CompilerProducer))),
                          inherited != nil, case .atom(let text, .text, .ordinary, .normal) = node.kind,
                          text.utf8.elementsEqual(logical.utf8), !contributors.isEmpty,
                          contributors.count <= budgets.tokens, node.origin.spans == contributors else {
                        throw ContractError.invalid("Generated text leaf lacks its selected contributor identity")
                    }
                    for span in contributors { try validateContributor(span) }
                    guard (kind == .space && logical == "\u{00a0}") ||
                          (kind == .ordinary && (logical.unicodeScalars.count == 1 ||
                           (expectedProducer == MacroCompilationContract.sharedV15CompilerProducer && SharedTextUnicodeV15.accentCommand(for: logical) != nil))) else {
                        throw ContractError.invalid("Generated text leaf is outside the selected text slice")
                    }
                case .macroLigatureLeaf(let ids, let contributors, let logical):
                    guard sharedMacro, expectedProducer == MacroCompilationContract.sharedV15CompilerProducer,
                          inherited != nil, (1...3).contains(ids.count), Set(ids).count == ids.count,
                          case .atom(let text, .text, .ordinary, .normal) = node.kind,
                          text.utf8.elementsEqual(logical.utf8), ["–", "—", "‘", "’", "“", "”"].contains(logical),
                          !contributors.isEmpty, contributors.count <= budgets.tokens, node.origin.spans == contributors else {
                        throw ContractError.invalid("Macro ligature lacks its selected contributors")
                    }
                    for span in contributors { try validateContributor(span) }
                case .macroTextGroup(_, _, let contributors):
                    guard sharedMacro, expectedProducer == MacroCompilationContract.sharedV15CompilerProducer,
                          inherited != nil, case .row = node.kind, !contributors.isEmpty,
                          contributors.count <= budgets.tokens, node.origin.spans == contributors else {
                        throw ContractError.invalid("Invalid authenticated text group")
                    }
                    for span in contributors { try validateContributor(span) }
                case .macroAccentPrimitive(_, _, let baseCommandID, let openingID, let closingID, let contributors, let effective):
                    guard sharedMacro, expectedProducer == MacroCompilationContract.sharedV15CompilerProducer,
                          inherited != nil, effective == inherited, case .row(let children) = node.kind, children.count == 1,
                          let child = nodes[children[0]], case .macroScope(_, let c, let o, let z, _, _) = child.textIntent,
                          c == baseCommandID, o == openingID, z == closingID, !contributors.isEmpty,
                          contributors.count <= budgets.tokens, node.origin.spans == contributors else {
                        throw ContractError.invalid("Invalid authenticated primitive text accent")
                    }
                    for span in contributors { try validateContributor(span) }
                case .macroAccentScope(_, _, _, _, let contributors, let effective):
                    guard sharedMacro, expectedProducer == MacroCompilationContract.sharedV15CompilerProducer,
                          inherited != nil, effective == inherited, case .row = node.kind,
                          !contributors.isEmpty, contributors.count <= budgets.tokens, node.origin.spans == contributors else {
                        throw ContractError.invalid("Invalid authenticated grouped text accent")
                    }
                    for span in contributors { try validateContributor(span) }
                case .macroAccentLeaf(let command, _, _, let contributors, let logical):
                    guard sharedMacro, expectedProducer == MacroCompilationContract.sharedV15CompilerProducer,
                          inherited != nil,
                          case .atom(let text, .text, .ordinary, .normal) = node.kind,
                          text.utf8.elementsEqual(logical.utf8), !contributors.isEmpty,
                          contributors.count <= budgets.tokens, node.origin.spans == contributors,
                          SharedTextUnicodeV15.accentCommand(for: logical) != nil,
                          logical.unicodeScalars.last?.value == command.logicalCombiningScalar else {
                        throw ContractError.invalid("Macro text accent lacks its selected contributors")
                    }
                    for span in contributors { try validateContributor(span) }
                case .accent(let command, let commandSpan, let argumentSpan):
                    guard (source.profile == .katex0191TextV3 || source.profile == .katex0191TextV4), inherited != nil,
                          case .group(let baseID) = node.kind, let base = nodes[baseID],
                          case .leaf(kind: .ordinary, authoredSpan: let baseSpan, logicalText: let text) = base.textIntent,
                          text.unicodeScalars.count == 1,
                          text.unicodeScalars.allSatisfy({ (65...90).contains($0.value) || (97...122).contains($0.value) }),
                          (try source.slice(commandSpan)).utf8.elementsEqual(command.rawValue.utf8),
                          commandSpan.end <= argumentSpan.start, argumentSpan.start <= baseSpan.start,
                          baseSpan.end <= argumentSpan.end else {
                        throw ContractError.invalid("Text accent lost its source command, base or owner")
                    }
                    try source.validate(argumentSpan)
                case .macroMathTransition(_, _, _, let contributors):
                    guard sharedMacro, expectedProducer == MacroCompilationContract.sharedV15CompilerProducer,
                          inherited != nil, case .row(let children) = node.kind, children.count == 1,
                          node.mathStyle == .text, !contributors.isEmpty, contributors.count <= budgets.tokens,
                          node.origin.spans == contributors else { throw ContractError.invalid("Invalid authenticated text math transition") }
                    for span in contributors { try validateContributor(span) }
                    childStyle = nil; childAlphabet = nil
                case .mathTransition(let delimiter, let opening, let closing):
                    guard inherited != nil, case .row(let children) = node.kind, children.count == 1,
                          node.mathStyle == .text else { throw ContractError.invalid("Text math transition has no actual math child") }
                    let expected = delimiter == .dollar ? ("$", "$") : ("\\(", "\\)")
                    guard try source.slice(opening) == expected.0, try source.slice(closing) == expected.1,
                          opening.end <= closing.start else { throw ContractError.invalid("Text math delimiters do not match the source") }
                    childStyle = nil; childAlphabet = nil
                }
            }
            guard node.kind.children.count <= budgets.nodes - work.count else { throw ContractError.limitExceeded("text validation work") }
            for child in node.kind.children.reversed() { work.append((child, childStyle, childAlphabet, depth + 1)) }
        }
    }
}
