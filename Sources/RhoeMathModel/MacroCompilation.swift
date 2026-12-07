/// Explicit, bounded macro source selection. Other source routes remain frozen.
public enum MacroSelection: String, Codable, Hashable, Sendable {
    case symbolsV1 = "RC1.S2.macro.symbols.v1"
    /// Additive script-capable source selection; symbol-only behavior remains frozen.
    case symbolsAndScriptsV1 = "RC1.S2.macro.symbols-scripts.v1"
    /// Explicit fraction and unindexed radical source subset.
    case structuresV1 = "RC1.S2.macro.structures.v1"
    case structuresV2 = "RC1.S2.macro.structures.v2"
    /// Literal-arity command declarations and bounded expanded definitions.
    case definitionsV1 = "RC1.S2.macro.definitions.v1"
    /// Expanded-definition controls and bounded larger declaration arities.
    case definitionsV2 = "RC1.S2.macro.definitions.v2"
    /// Selected argument-choosing builtins and iterative expandafter.
    case builtinsV1 = "RC1.S2.macro.builtins.v1"
    /// Bounded combined source route; native and MathML capabilities remain separate.
    case sharedV1 = "RC1.S2.macro.shared.v1"
    /// New structural cursor selection; the v1 source and layout remain frozen.
    case sharedV2 = "RC1.S2.macro.shared.v2"
    /// Additive successor; earlier shared profiles remain frozen.
    case sharedV3 = "RC1.S2.macro.shared.v3"
    /// Grouped fixed-delimiter arguments with authenticated brace provenance.
    case sharedV4 = "RC1.S2.macro.shared.v4"
    /// Authenticated generated text leaves in authored text scopes.
    case sharedV5 = "RC1.S2.macro.shared.v5"
    case sharedV6 = "RC1.S2.macro.shared.v6"
    case sharedV7 = "RC1.S2.macro.shared.v7"
    case sharedV8 = "RC1.S2.macro.shared.v8"
    case sharedV9 = "RC1.S2.macro.shared.v9"
    case sharedV10 = "RC1.S2.macro.shared.v10"
    case sharedV11 = "RC1.S2.macro.shared.v11"
    case sharedV12 = "RC1.S2.macro.shared.v12"
    case sharedV13 = "RC1.S2.macro.shared.v13"
    case sharedV15 = "RC1.S2.macro.shared.v15"
    case sharedV14 = "RC1.S2.macro.shared.v14"
    public var compilerProducer: String {
        switch self { case .symbolsV1: MacroCompilationContract.compilerProducer
        case .symbolsAndScriptsV1: MacroCompilationContract.scriptsCompilerProducer
        case .structuresV1: MacroCompilationContract.structuresCompilerProducer
        case .structuresV2: MacroCompilationContract.structuresV2CompilerProducer
        case .definitionsV1: MacroCompilationContract.definitionsCompilerProducer
        case .definitionsV2: MacroCompilationContract.definitionsV2CompilerProducer
        case .builtinsV1: MacroCompilationContract.builtinsCompilerProducer
        case .sharedV1: MacroCompilationContract.sharedCompilerProducer
        case .sharedV2: MacroCompilationContract.sharedV2CompilerProducer
        case .sharedV3: MacroCompilationContract.sharedV3CompilerProducer
        case .sharedV4: MacroCompilationContract.sharedV4CompilerProducer
        case .sharedV5: MacroCompilationContract.sharedV5CompilerProducer
        case .sharedV6: MacroCompilationContract.sharedV6CompilerProducer
        case .sharedV7: MacroCompilationContract.sharedV7CompilerProducer
        case .sharedV8: MacroCompilationContract.sharedV8CompilerProducer
        case .sharedV9: MacroCompilationContract.sharedV9CompilerProducer
        case .sharedV10: MacroCompilationContract.sharedV10CompilerProducer
        case .sharedV15: MacroCompilationContract.sharedV15CompilerProducer; case .sharedV14: MacroCompilationContract.sharedV14CompilerProducer; case .sharedV13: MacroCompilationContract.sharedV13CompilerProducer; case .sharedV12: MacroCompilationContract.sharedV12CompilerProducer; case .sharedV11: MacroCompilationContract.sharedV11CompilerProducer }
    }
    public var notationSchemaVersion: Int {
        switch self { case .symbolsV1: MacroCompilationContract.notationSchemaVersion
        case .symbolsAndScriptsV1: MacroCompilationContract.scriptsNotationSchemaVersion
        case .structuresV1: MacroCompilationContract.structuresNotationSchemaVersion
        case .structuresV2: MacroCompilationContract.structuresV2NotationSchemaVersion
        case .definitionsV1: MacroCompilationContract.definitionsNotationSchemaVersion
        case .definitionsV2: MacroCompilationContract.definitionsV2NotationSchemaVersion
        case .builtinsV1: MacroCompilationContract.builtinsNotationSchemaVersion
        case .sharedV1: MacroCompilationContract.sharedNotationSchemaVersion
        case .sharedV2: MacroCompilationContract.sharedV2NotationSchemaVersion
        case .sharedV3: MacroCompilationContract.sharedV3NotationSchemaVersion
        case .sharedV4: MacroCompilationContract.sharedV4NotationSchemaVersion
        case .sharedV5: MacroCompilationContract.sharedV5NotationSchemaVersion
        case .sharedV6: MacroCompilationContract.sharedV6NotationSchemaVersion
        case .sharedV7: MacroCompilationContract.sharedV7NotationSchemaVersion
        case .sharedV8: MacroCompilationContract.sharedV8NotationSchemaVersion
        case .sharedV9: MacroCompilationContract.sharedV9NotationSchemaVersion
        case .sharedV10: MacroCompilationContract.sharedV10NotationSchemaVersion
        case .sharedV15: MacroCompilationContract.sharedV15NotationSchemaVersion; case .sharedV14: MacroCompilationContract.sharedV14NotationSchemaVersion; case .sharedV13: MacroCompilationContract.sharedV13NotationSchemaVersion; case .sharedV12: MacroCompilationContract.sharedV12NotationSchemaVersion; case .sharedV11: MacroCompilationContract.sharedV11NotationSchemaVersion }
    }
    public var kaTeXProfile: LayoutProfile {
        switch self { case .symbolsV1: .rhoeTeXMacroSymbolsV1; case .symbolsAndScriptsV1: .rhoeTeXMacroScriptsV1; case .structuresV1: .rhoeTeXMacroStructuresV1; case .structuresV2: .rhoeTeXMacroStructuresV2; case .definitionsV1: .rhoeTeXMacroDefinitionsV1; case .definitionsV2: .rhoeTeXMacroDefinitionsV2; case .builtinsV1: .rhoeTeXMacroBuiltinsV1; case .sharedV1: .rhoeTeXMacroSharedV1; case .sharedV2: .rhoeTeXMacroSharedV2; case .sharedV3: .rhoeTeXMacroSharedV3; case .sharedV4: .rhoeTeXMacroSharedV4; case .sharedV5: .rhoeTeXMacroSharedV5; case .sharedV6: .rhoeTeXMacroSharedV6; case .sharedV7: .rhoeTeXMacroSharedV7; case .sharedV8: .rhoeTeXMacroSharedV8; case .sharedV9: .rhoeTeXMacroSharedV9; case .sharedV10: .rhoeTeXMacroSharedV10; case .sharedV15: .rhoeTeXMacroSharedV15; case .sharedV14: .rhoeTeXMacroSharedV14; case .sharedV13: .rhoeTeXMacroSharedV13; case .sharedV12: .rhoeTeXMacroSharedV12; case .sharedV11: .rhoeTeXMacroSharedV11 }
    }
    public var openTypeProfile: LayoutProfile {
        switch self { case .symbolsV1: .openTypeMacroSymbolsV1; case .symbolsAndScriptsV1: .openTypeMacroScriptsV1; case .structuresV1: .openTypeMacroStructuresV1; case .structuresV2: .openTypeMacroStructuresV2; case .definitionsV1: .openTypeMacroDefinitionsV1; case .definitionsV2: .openTypeMacroDefinitionsV2; case .builtinsV1: .openTypeMacroBuiltinsV1; case .sharedV1: .openTypeMacroSharedV1; case .sharedV2: .openTypeMacroSharedV2; case .sharedV3: .openTypeMacroSharedV3; case .sharedV4: .openTypeMacroSharedV4; case .sharedV5: .openTypeMacroSharedV5; case .sharedV6: .openTypeMacroSharedV6; case .sharedV7: .openTypeMacroSharedV7; case .sharedV8: .openTypeMacroSharedV8; case .sharedV9: .openTypeMacroSharedV9; case .sharedV10: .openTypeMacroSharedV10; case .sharedV15: .openTypeMacroSharedV15; case .sharedV14: .openTypeMacroSharedV14; case .sharedV13: .openTypeMacroSharedV13; case .sharedV12: .openTypeMacroSharedV12; case .sharedV11: .openTypeMacroSharedV11 }
    }
}

public enum MacroCompilationContract {
    public static let compilerProducer = "RC1.S2.TeX.macro.symbols.v1"
    public static let notationSchemaVersion = 14
    public static let scriptsNotationSchemaVersion = 15
    public static let scriptsCompilerProducer = "RC1.S2.TeX.macro.symbols-scripts.v1"
    public static let structuresNotationSchemaVersion = 16
    public static let structuresCompilerProducer = "RC1.S2.TeX.macro.structures.v1"
    public static let structuresV2NotationSchemaVersion = 17
    public static let structuresV2CompilerProducer = "RC1.S2.TeX.macro.structures.v2"
    public static let definitionsNotationSchemaVersion = 18
    public static let definitionsCompilerProducer = "RC1.S2.TeX.macro.definitions.v1"
    public static let definitionsV2NotationSchemaVersion = 19
    public static let definitionsV2CompilerProducer = "RC1.S2.TeX.macro.definitions.v2"
    public static let builtinsNotationSchemaVersion = 20
    public static let builtinsCompilerProducer = "RC1.S2.TeX.macro.builtins.v1"
    public static let sharedNotationSchemaVersion = 21
    public static let sharedCompilerProducer = "RC1.S2.TeX.macro.shared.v1"
    public static let sharedV2NotationSchemaVersion = 22
    public static let sharedV2CompilerProducer = "RC1.S2.TeX.macro.shared.v2"
    public static let sharedV3NotationSchemaVersion = 23
    public static let sharedV3CompilerProducer = "RC1.S2.TeX.macro.shared.v3"
    public static let sharedV4NotationSchemaVersion = 24
    public static let sharedV4CompilerProducer = "RC1.S2.TeX.macro.shared.v4"
    public static let sharedV5NotationSchemaVersion = 25
    public static let sharedV5CompilerProducer = "RC1.S2.TeX.macro.shared.v5"
    public static let sharedV6NotationSchemaVersion = 26
    public static let sharedV6CompilerProducer = "RC1.S2.TeX.macro.shared.v6"
    public static let sharedV7NotationSchemaVersion = 27
    public static let sharedV7CompilerProducer = "RC1.S2.TeX.macro.shared.v7"
    public static let sharedV8NotationSchemaVersion = 28
    public static let sharedV8CompilerProducer = "RC1.S2.TeX.macro.shared.v8"
    public static let sharedV9NotationSchemaVersion = 29
    public static let sharedV9CompilerProducer = "RC1.S2.TeX.macro.shared.v9"
    public static let sharedV10NotationSchemaVersion = 30
    public static let sharedV10CompilerProducer = "RC1.S2.TeX.macro.shared.v10"
    public static let sharedV11NotationSchemaVersion = 31
    public static let sharedV12NotationSchemaVersion = 32
    public static let sharedV13NotationSchemaVersion = 33
    public static let sharedV15NotationSchemaVersion = 35
    public static let sharedV14NotationSchemaVersion = 34
    public static let sharedV11CompilerProducer = "RC1.S2.TeX.macro.shared.v11"
    public static let sharedV12CompilerProducer = "RC1.S2.TeX.macro.shared.v12"
    public static let sharedV13CompilerProducer = "RC1.S2.TeX.macro.shared.v13"
    public static let sharedV15CompilerProducer = "RC1.S2.TeX.macro.shared.v15"
    public static let sharedV14CompilerProducer = "RC1.S2.TeX.macro.shared.v14"
    public static let pin = "8000fbd4e29cca2c0cb1e88b745af3ed2f436b66"
}

public struct MacroCompileRequest: Codable, Hashable, Sendable {
    public let compile: CompileRequest
    public let selection: MacroSelection
    public init(compile: CompileRequest, selection: MacroSelection) throws {
        guard compile.sources.primary.profile == W24Contract.sourceProfile,
              (compile.sources.definitions.isEmpty || selection == .sharedV15),
              compile.registry == (try W24Contract.sourceRegistry) else {
            throw ContractError.invalid("Macro request requires the exact W24 base source and registry")
        }
        self.compile = compile; self.selection = selection
    }
    private enum CodingKeys: String, CodingKey { case compile, selection }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(compile: c.decode(CompileRequest.self, forKey: .compile),
                      selection: c.decode(MacroSelection.self, forKey: .selection))
    }
}

/// Saved provenance is inspection data; decoding it never creates authority.
public struct MacroTraceInspection: Codable, Hashable, Sendable {
    public struct Original: Codable, Hashable, Sendable {
        public let id: UInt32; public let spelling: String; public let span: SourceSpan
        package init(id: UInt32, spelling: String, span: SourceSpan) { self.id = id; self.spelling = spelling; self.span = span }
    }
    public enum GeneratedOrigin: Codable, Hashable, Sendable {
        case capturedToken(invocationID: UInt32, sourceID: UInt32, contributors: [UInt32])
        case template(tokenID: UInt32)
        case escapedHash(firstID: UInt32, secondID: UInt32)
        case argument(tokenID: UInt32, markerID: UInt32, numberID: UInt32, parameter: Int)
    }
    public struct Generated: Codable, Hashable, Sendable {
        public let id: UInt32; public let spelling: String; public let eventIndex: Int; public let origin: GeneratedOrigin
        package init(id: UInt32, spelling: String, eventIndex: Int, origin: GeneratedOrigin) { self.id = id; self.spelling = spelling; self.eventIndex = eventIndex; self.origin = origin }
    }
    public struct Argument: Codable, Hashable, Sendable {
        public let skippedSpaceIDs: [UInt32]; public let tokenIDs: [UInt32]; public let braceIDs: [UInt32]; public let delimiterIDs: [UInt32]
        package init(skippedSpaceIDs: [UInt32], tokenIDs: [UInt32], braceIDs: [UInt32], delimiterIDs: [UInt32]) { self.skippedSpaceIDs = skippedSpaceIDs; self.tokenIDs = tokenIDs; self.braceIDs = braceIDs; self.delimiterIDs = delimiterIDs }
    }
    public struct Definition: Codable, Hashable, Sendable {
        public let primitiveID: UInt32; public let nameID: UInt32; public let markerIDs: [UInt32]; public let numberIDs: [UInt32]; public let delimiters: [[UInt32]]; public let body: Argument; public let terminalHashID: UInt32?; public let insertedBraceID: UInt32?
        public let declaredArity: Int?; public let declarationName: Argument?; public let arityTokenIDs: [UInt32]?; public let unexpandedBody: Argument?
        package init(primitiveID: UInt32, nameID: UInt32, markerIDs: [UInt32], numberIDs: [UInt32], delimiters: [[UInt32]], body: Argument, terminalHashID: UInt32?, insertedBraceID: UInt32?, declaredArity: Int? = nil, declarationName: Argument? = nil, arityTokenIDs: [UInt32]? = nil, unexpandedBody: Argument? = nil) { self.primitiveID = primitiveID; self.nameID = nameID; self.markerIDs = markerIDs; self.numberIDs = numberIDs; self.delimiters = delimiters; self.body = body; self.terminalHashID = terminalHashID; self.insertedBraceID = insertedBraceID; self.declaredArity = declaredArity; self.declarationName = declarationName; self.arityTokenIDs = arityTokenIDs; self.unexpandedBody = unexpandedBody }
    }
    public struct Expansion: Codable, Hashable, Sendable {
        public let invocationID: UInt32; public let definitionID: UInt32; public let prefixIDs: [UInt32]; public let arguments: [Argument]; public let outputIDs: [UInt32]
        package init(invocationID: UInt32, definitionID: UInt32, prefixIDs: [UInt32], arguments: [Argument], outputIDs: [UInt32]) { self.invocationID = invocationID; self.definitionID = definitionID; self.prefixIDs = prefixIDs; self.arguments = arguments; self.outputIDs = outputIDs }
    }
    public enum Event: Codable, Hashable, Sendable {
        case enterScope(id: UInt32, parent: UInt32?, openingID: UInt32?)
        case leaveScope(id: UInt32, closingID: UInt32?)
        case definition(id: UInt32, primitiveID: UInt32, scope: UInt32?, global: Bool)
        case ignoredProvide(primitiveID: UInt32, nameID: UInt32, declaration: Argument, arityTokenIDs: [UInt32], body: Argument, scope: UInt32?)
        case aliasAssignment(commandID: UInt32, prefixID: UInt32?, targetID: UInt32, sourceID: UInt32, middleID: UInt32?, syntaxIDs: [UInt32], definitionID: UInt32, scope: UInt32?, global: Bool)
        case tokenAliasAssignment(commandID: UInt32, prefixID: UInt32?, targetID: UInt32, sourceID: UInt32, capturedID: UInt32, middleID: UInt32?, syntaxIDs: [UInt32], selectedBuiltin: Bool, scope: UInt32?, global: Bool)
        case tokenAliasExpansion(invocationID: UInt32, outputID: UInt32, sourceID: UInt32, contributors: [UInt32], selectedBuiltin: Bool, scope: UInt32?)
        case standaloneSuppression(node: NodeID, body: NodeID, controlIDs: [UInt32], scope: UInt32?)
        case currentColor(commandID: UInt32, argumentIDs: [UInt32], scope: UInt32?)
        case expansion(index: Int, invocationID: UInt32, scope: UInt32?)
        case noExpand(primitiveID: UInt32, targetID: UInt32, scope: UInt32?)
        case builtinChoice(invocationID: UInt32, first: Argument, second: Argument, selected: Int, scope: UInt32?)
        case builtinChoiceText(invocationID: UInt32, first: Argument, second: Argument, selected: Int, scope: UInt32?)
        case expandAfter(invocationID: UInt32, deferredID: UInt32, targetID: UInt32, scope: UInt32?)
        case symbol(node: NodeID, tokenID: UInt32, scope: UInt32?)
        case directOperator(node: NodeID, tokenID: UInt32, scope: UInt32?)
        case namedOperator(node: NodeID, commandID: UInt32, starID: UInt32?, scope: UInt32?)
        case compoundOperator(node: NodeID, tokenID: UInt32, scope: UInt32?)
        case stackedAttachment(node: NodeID, commandID: UInt32, scope: UInt32?)
        case stretchArrow(node: NodeID, commandID: UInt32, scope: UInt32?)
        case directSpace(node: NodeID, tokenID: UInt32, scope: UInt32?)
        case directRelation(node: NodeID, tokenID: UInt32, scope: UInt32?)
        case limitControl(node: NodeID, tokenID: UInt32, scope: UInt32?)
        case delimiter(node: NodeID, commandID: UInt32, delimiterID: UInt32, scope: UInt32?)
        case groupedDelimiter(node: NodeID, commandID: UInt32, openingID: UInt32, delimiterID: UInt32, closingID: UInt32, scope: UInt32?)
        case fence(node: NodeID, left: NodeID, right: NodeID, scope: UInt32?)
        case matrix(node: NodeID, beginID: UInt32, endID: UInt32, beginNameIDs: [UInt32], endNameIDs: [UInt32], separatorIDs: [UInt32], scope: UInt32?)
        case substack(node: NodeID, commandID: UInt32, argumentIDs: [UInt32], separatorIDs: [UInt32], scope: UInt32?)
        case matrixFence(node: NodeID, table: NodeID, scope: UInt32?)
        case arrayPreamble(node: NodeID, tokenIDs: [UInt32], scope: UInt32?)
        case tableOptions(node: NodeID, tokenIDs: [UInt32], scope: UInt32?)
        case tableRules(node: NodeID, tokenIDs: [UInt32], boundaries: [Int], scope: UInt32?)
        case tableDistance(node: NodeID, row: Int, tokenIDs: [UInt32], scope: UInt32?)
        case tableNamespace(beginID: UInt32, scope: UInt32?)
        case tableStretch(beginID: UInt32, definitionID: UInt32, tokenIDs: [UInt32], scope: UInt32?)
        case scripts(node: NodeID, lowerMarkerID: UInt32?, upperMarkerID: UInt32?, scope: UInt32?)
        case structure(node: NodeID, commandID: UInt32, scope: UInt32?)
        case decoration(node: NodeID, commandID: UInt32, scope: UInt32?)
        case centeredDots(node: NodeID, invocationID: UInt32, futureID: UInt32?, scope: UInt32?)
        case textMathTransition(node: NodeID, openingID: UInt32, closingID: UInt32, scope: UInt32?)
        case textLeaf(node: NodeID, tokenID: UInt32, scope: UInt32?)
        case textScope(node: NodeID, commandID: UInt32, openingID: UInt32, closingID: UInt32, scope: UInt32?)
    }
    public let originals: [Original]; public let generated: [Generated]; public let definitions: [Definition]; public let expansions: [Expansion]; public let events: [Event]
    public struct TransientArgument: Codable, Hashable, Sendable {
        public let owner: NodeID
        public let root: NodeID
        public let role: FractionArgumentRole
        package init(owner: NodeID, root: NodeID, role: FractionArgumentRole) { self.owner = owner; self.root = root; self.role = role }
    }
    /// Roots and owners bind the inspected temporary trees to their fraction.
    public let transientArguments: [TransientArgument]?
    /// Nodes parsed solely for non-rendered arguments, retained so lifecycle
    /// event node identities remain inspectable after normal validation.
    public let transientNodes: [NotationNode]?
    package init(originals: [Original], generated: [Generated], definitions: [Definition], expansions: [Expansion], events: [Event], transientNodes: [NotationNode]? = nil, transientArguments: [TransientArgument]? = nil) { self.originals = originals; self.generated = generated; self.definitions = definitions; self.expansions = expansions; self.events = events; self.transientNodes = transientNodes; self.transientArguments = transientArguments }
}
public struct MacroCompilationInspection: Codable, Hashable, Sendable {
    public let request: MacroCompileRequest; public let draft: NotationDraft; public let trace: MacroTraceInspection
    package init(request: MacroCompileRequest, draft: NotationDraft, trace: MacroTraceInspection) { self.request = request; self.draft = draft; self.trace = trace }
}
/// A live result is issued only by package code after the actual parse; it cannot be decoded or constructed by clients.
public struct AuthenticatedMacroCompilation: Sendable {
    public let request: MacroCompileRequest
    package let notation: ValidatedNotationDocument
    private let trace: MacroTraceInspection
    public var inspection: MacroCompilationInspection { .init(request: request, draft: notation.draft, trace: trace) }
    package init(request: MacroCompileRequest, draft: NotationDraft, trace: MacroTraceInspection) throws {
        guard draft.sources == request.compile.sources, draft.registry == request.compile.registry, draft.mode == request.compile.mode,
              draft.producer == .compatibilityCompiler(revision: request.selection.compilerProducer) else {
            throw ContractError.invalid("Macro result does not match request and producer")
        }
        self.request = request; self.trace = trace
        self.notation = try ValidatedNotationDocument(draft, budgets: request.compile.budgets,
            authenticatedText: request.selection == .sharedV1 || request.selection == .sharedV2 || request.selection == .sharedV3 || request.selection == .sharedV4 || request.selection == .sharedV5 || request.selection == .sharedV6 || request.selection == .sharedV7 || request.selection == .sharedV8 || (request.selection == .sharedV9 || (request.selection == .sharedV10 || (request.selection == .sharedV11 || (request.selection == .sharedV12 || (request.selection == .sharedV13 || (request.selection == .sharedV14 || request.selection == .sharedV15)))))), authenticatedMacro: true)
    }
}
public enum MacroCompileOutcome: Sendable { case compiled(AuthenticatedMacroCompilation); case rejected([Diagnostic]) }
public protocol MacroCompiling { func compileMacro(_ request: MacroCompileRequest) throws -> MacroCompileOutcome }
