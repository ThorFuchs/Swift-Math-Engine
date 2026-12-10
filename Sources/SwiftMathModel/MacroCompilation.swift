/// Explicit, bounded macro source selection. Other source routes remain frozen.
package enum MacroSelection: String, Codable, Hashable, Sendable {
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
    /// The one evolving grammar (F2). It accepts what sharedV15 accepts and
    /// grows from release to release; the versions above stay frozen as
    /// regression oracles. Every check that admits sharedV15 also admits it,
    /// through `isSharedV15`; checks for new surfaces name it alone.
    case latest = "SM.macro.latest"
    /// sharedV15 or the evolving grammar that extends it.
    package var isSharedV15: Bool { self == .sharedV15 || self == .latest }
    package var compilerProducer: String {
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
        case .latest: MacroCompilationContract.latestCompilerProducer
        case .sharedV15: MacroCompilationContract.sharedV15CompilerProducer; case .sharedV14: MacroCompilationContract.sharedV14CompilerProducer; case .sharedV13: MacroCompilationContract.sharedV13CompilerProducer; case .sharedV12: MacroCompilationContract.sharedV12CompilerProducer; case .sharedV11: MacroCompilationContract.sharedV11CompilerProducer }
    }
    package var notationSchemaVersion: Int {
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
        case .latest: MacroCompilationContract.latestNotationSchemaVersion
        case .sharedV15: MacroCompilationContract.sharedV15NotationSchemaVersion; case .sharedV14: MacroCompilationContract.sharedV14NotationSchemaVersion; case .sharedV13: MacroCompilationContract.sharedV13NotationSchemaVersion; case .sharedV12: MacroCompilationContract.sharedV12NotationSchemaVersion; case .sharedV11: MacroCompilationContract.sharedV11NotationSchemaVersion }
    }
    package var kaTeXProfile: LayoutProfile {
        switch self { case .symbolsV1: .rhoeTeXMacroSymbolsV1; case .symbolsAndScriptsV1: .rhoeTeXMacroScriptsV1; case .structuresV1: .rhoeTeXMacroStructuresV1; case .structuresV2: .rhoeTeXMacroStructuresV2; case .definitionsV1: .rhoeTeXMacroDefinitionsV1; case .definitionsV2: .rhoeTeXMacroDefinitionsV2; case .builtinsV1: .rhoeTeXMacroBuiltinsV1; case .sharedV1: .rhoeTeXMacroSharedV1; case .sharedV2: .rhoeTeXMacroSharedV2; case .sharedV3: .rhoeTeXMacroSharedV3; case .sharedV4: .rhoeTeXMacroSharedV4; case .sharedV5: .rhoeTeXMacroSharedV5; case .sharedV6: .rhoeTeXMacroSharedV6; case .sharedV7: .rhoeTeXMacroSharedV7; case .sharedV8: .rhoeTeXMacroSharedV8; case .sharedV9: .rhoeTeXMacroSharedV9; case .sharedV10: .rhoeTeXMacroSharedV10; case .sharedV15, .latest: .rhoeTeXMacroSharedV15; case .sharedV14: .rhoeTeXMacroSharedV14; case .sharedV13: .rhoeTeXMacroSharedV13; case .sharedV12: .rhoeTeXMacroSharedV12; case .sharedV11: .rhoeTeXMacroSharedV11 }
    }
    package var openTypeProfile: LayoutProfile {
        switch self { case .symbolsV1: .openTypeMacroSymbolsV1; case .symbolsAndScriptsV1: .openTypeMacroScriptsV1; case .structuresV1: .openTypeMacroStructuresV1; case .structuresV2: .openTypeMacroStructuresV2; case .definitionsV1: .openTypeMacroDefinitionsV1; case .definitionsV2: .openTypeMacroDefinitionsV2; case .builtinsV1: .openTypeMacroBuiltinsV1; case .sharedV1: .openTypeMacroSharedV1; case .sharedV2: .openTypeMacroSharedV2; case .sharedV3: .openTypeMacroSharedV3; case .sharedV4: .openTypeMacroSharedV4; case .sharedV5: .openTypeMacroSharedV5; case .sharedV6: .openTypeMacroSharedV6; case .sharedV7: .openTypeMacroSharedV7; case .sharedV8: .openTypeMacroSharedV8; case .sharedV9: .openTypeMacroSharedV9; case .sharedV10: .openTypeMacroSharedV10; case .sharedV15, .latest: .openTypeMacroSharedV15; case .sharedV14: .openTypeMacroSharedV14; case .sharedV13: .openTypeMacroSharedV13; case .sharedV12: .openTypeMacroSharedV12; case .sharedV11: .openTypeMacroSharedV11 }
    }
}

package enum MacroCompilationContract {
    package static let compilerProducer = "RC1.S2.TeX.macro.symbols.v1"
    package static let notationSchemaVersion = 14
    package static let scriptsNotationSchemaVersion = 15
    package static let scriptsCompilerProducer = "RC1.S2.TeX.macro.symbols-scripts.v1"
    package static let structuresNotationSchemaVersion = 16
    package static let structuresCompilerProducer = "RC1.S2.TeX.macro.structures.v1"
    package static let structuresV2NotationSchemaVersion = 17
    package static let structuresV2CompilerProducer = "RC1.S2.TeX.macro.structures.v2"
    package static let definitionsNotationSchemaVersion = 18
    package static let definitionsCompilerProducer = "RC1.S2.TeX.macro.definitions.v1"
    package static let definitionsV2NotationSchemaVersion = 19
    package static let definitionsV2CompilerProducer = "RC1.S2.TeX.macro.definitions.v2"
    package static let builtinsNotationSchemaVersion = 20
    package static let builtinsCompilerProducer = "RC1.S2.TeX.macro.builtins.v1"
    package static let sharedNotationSchemaVersion = 21
    package static let sharedCompilerProducer = "RC1.S2.TeX.macro.shared.v1"
    package static let sharedV2NotationSchemaVersion = 22
    package static let sharedV2CompilerProducer = "RC1.S2.TeX.macro.shared.v2"
    package static let sharedV3NotationSchemaVersion = 23
    package static let sharedV3CompilerProducer = "RC1.S2.TeX.macro.shared.v3"
    package static let sharedV4NotationSchemaVersion = 24
    package static let sharedV4CompilerProducer = "RC1.S2.TeX.macro.shared.v4"
    package static let sharedV5NotationSchemaVersion = 25
    package static let sharedV5CompilerProducer = "RC1.S2.TeX.macro.shared.v5"
    package static let sharedV6NotationSchemaVersion = 26
    package static let sharedV6CompilerProducer = "RC1.S2.TeX.macro.shared.v6"
    package static let sharedV7NotationSchemaVersion = 27
    package static let sharedV7CompilerProducer = "RC1.S2.TeX.macro.shared.v7"
    package static let sharedV8NotationSchemaVersion = 28
    package static let sharedV8CompilerProducer = "RC1.S2.TeX.macro.shared.v8"
    package static let sharedV9NotationSchemaVersion = 29
    package static let sharedV9CompilerProducer = "RC1.S2.TeX.macro.shared.v9"
    package static let sharedV10NotationSchemaVersion = 30
    package static let sharedV10CompilerProducer = "RC1.S2.TeX.macro.shared.v10"
    package static let sharedV11NotationSchemaVersion = 31
    package static let sharedV12NotationSchemaVersion = 32
    package static let sharedV13NotationSchemaVersion = 33
    package static let sharedV15NotationSchemaVersion = 35
    package static let sharedV14NotationSchemaVersion = 34
    package static let sharedV11CompilerProducer = "RC1.S2.TeX.macro.shared.v11"
    package static let sharedV12CompilerProducer = "RC1.S2.TeX.macro.shared.v12"
    package static let sharedV13CompilerProducer = "RC1.S2.TeX.macro.shared.v13"
    package static let sharedV15CompilerProducer = "RC1.S2.TeX.macro.shared.v15"
    package static let sharedV14CompilerProducer = "RC1.S2.TeX.macro.shared.v14"
    package static let pin = "8000fbd4e29cca2c0cb1e88b745af3ed2f436b66"
    /// The evolving grammar. Its producer and schema stay stable across
    /// releases; the registry digest pins what a release accepts.
    package static let latestCompilerProducer = "SM.TeX.macro.latest"
    package static let latestNotationSchemaVersion = 36
    /// sharedV15 or the evolving grammar, by compiler producer.
    package static func isSharedV15(_ producer: String) -> Bool {
        producer == sharedV15CompilerProducer || producer == latestCompilerProducer
    }
    package static func isSharedV15(_ producer: NotationProducer) -> Bool {
        if case .compatibilityCompiler(let revision) = producer { return isSharedV15(revision) }
        return false
    }
    /// The value a sharedV15-or-later check compares: the evolving grammar's
    /// schema and producer read as sharedV15's, everything else unchanged.
    /// A latest notation therefore matches exactly where sharedV15 would.
    package static func v15Normalized(schema version: Int) -> Int {
        version == latestNotationSchemaVersion ? sharedV15NotationSchemaVersion : version
    }
    package static func v15Normalized(_ producer: NotationProducer) -> NotationProducer {
        producer == .compatibilityCompiler(revision: latestCompilerProducer) ? .compatibilityCompiler(revision: sharedV15CompilerProducer) : producer
    }
    /// sharedV15 or the evolving grammar, by notation schema version.
    package static func isSharedV15Schema(_ version: Int) -> Bool {
        version == sharedV15NotationSchemaVersion || version == latestNotationSchemaVersion
    }
}

package struct MacroCompileRequest: Codable, Hashable, Sendable {
    package let compile: CompileRequest
    package let selection: MacroSelection
    package init(compile: CompileRequest, selection: MacroSelection) throws {
        guard compile.sources.primary.profile == W24Contract.sourceProfile,
              compile.sources.definitions.isEmpty,
              compile.registry == (try W24Contract.sourceRegistry) else {
            throw ContractError.invalid("Macro request requires the exact W24 base source and registry")
        }
        self.compile = compile; self.selection = selection
    }
    private enum CodingKeys: String, CodingKey { case compile, selection }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(compile: c.decode(CompileRequest.self, forKey: .compile),
                      selection: c.decode(MacroSelection.self, forKey: .selection))
    }
}

/// Saved provenance is inspection data; decoding it never creates authority.
package struct MacroTraceInspection: Codable, Hashable, Sendable {
    package struct Original: Codable, Hashable, Sendable {
        package let id: UInt32; package let spelling: String; package let span: SourceSpan
        package init(id: UInt32, spelling: String, span: SourceSpan) { self.id = id; self.spelling = spelling; self.span = span }
    }
    package enum GeneratedOrigin: Codable, Hashable, Sendable {
        case template(tokenID: UInt32)
        case escapedHash(firstID: UInt32, secondID: UInt32)
        case argument(tokenID: UInt32, markerID: UInt32, numberID: UInt32, parameter: Int)
    }
    package struct Generated: Codable, Hashable, Sendable {
        package let id: UInt32; package let spelling: String; package let eventIndex: Int; package let origin: GeneratedOrigin
        package init(id: UInt32, spelling: String, eventIndex: Int, origin: GeneratedOrigin) { self.id = id; self.spelling = spelling; self.eventIndex = eventIndex; self.origin = origin }
    }
    package struct Argument: Codable, Hashable, Sendable {
        package let skippedSpaceIDs: [UInt32]; package let tokenIDs: [UInt32]; package let braceIDs: [UInt32]; package let delimiterIDs: [UInt32]
        package init(skippedSpaceIDs: [UInt32], tokenIDs: [UInt32], braceIDs: [UInt32], delimiterIDs: [UInt32]) { self.skippedSpaceIDs = skippedSpaceIDs; self.tokenIDs = tokenIDs; self.braceIDs = braceIDs; self.delimiterIDs = delimiterIDs }
    }
    package struct Definition: Codable, Hashable, Sendable {
        package let primitiveID: UInt32; package let nameID: UInt32; package let markerIDs: [UInt32]; package let numberIDs: [UInt32]; package let delimiters: [[UInt32]]; package let body: Argument; package let terminalHashID: UInt32?; package let insertedBraceID: UInt32?
        package let declaredArity: Int?; package let declarationName: Argument?; package let arityTokenIDs: [UInt32]?; package let unexpandedBody: Argument?
        package init(primitiveID: UInt32, nameID: UInt32, markerIDs: [UInt32], numberIDs: [UInt32], delimiters: [[UInt32]], body: Argument, terminalHashID: UInt32?, insertedBraceID: UInt32?, declaredArity: Int? = nil, declarationName: Argument? = nil, arityTokenIDs: [UInt32]? = nil, unexpandedBody: Argument? = nil) { self.primitiveID = primitiveID; self.nameID = nameID; self.markerIDs = markerIDs; self.numberIDs = numberIDs; self.delimiters = delimiters; self.body = body; self.terminalHashID = terminalHashID; self.insertedBraceID = insertedBraceID; self.declaredArity = declaredArity; self.declarationName = declarationName; self.arityTokenIDs = arityTokenIDs; self.unexpandedBody = unexpandedBody }
    }
    package struct Expansion: Codable, Hashable, Sendable {
        package let invocationID: UInt32; package let definitionID: UInt32; package let prefixIDs: [UInt32]; package let arguments: [Argument]; package let outputIDs: [UInt32]
        package init(invocationID: UInt32, definitionID: UInt32, prefixIDs: [UInt32], arguments: [Argument], outputIDs: [UInt32]) { self.invocationID = invocationID; self.definitionID = definitionID; self.prefixIDs = prefixIDs; self.arguments = arguments; self.outputIDs = outputIDs }
    }
    package enum Event: Codable, Hashable, Sendable {
        case enterScope(id: UInt32, parent: UInt32?, openingID: UInt32?)
        case leaveScope(id: UInt32, closingID: UInt32?)
        case definition(id: UInt32, primitiveID: UInt32, scope: UInt32?, global: Bool)
        case expansion(index: Int, invocationID: UInt32, scope: UInt32?)
        case noExpand(primitiveID: UInt32, targetID: UInt32, scope: UInt32?)
        case builtinChoice(invocationID: UInt32, first: Argument, second: Argument, selected: Int, scope: UInt32?)
        case expandAfter(invocationID: UInt32, deferredID: UInt32, targetID: UInt32, scope: UInt32?)
        case symbol(node: NodeID, tokenID: UInt32, scope: UInt32?)
        case directOperator(node: NodeID, tokenID: UInt32, scope: UInt32?)
        case directSpace(node: NodeID, tokenID: UInt32, scope: UInt32?)
        case directRelation(node: NodeID, tokenID: UInt32, scope: UInt32?)
        case limitControl(node: NodeID, tokenID: UInt32, scope: UInt32?)
        case delimiter(node: NodeID, commandID: UInt32, delimiterID: UInt32, scope: UInt32?)
        case groupedDelimiter(node: NodeID, commandID: UInt32, openingID: UInt32, delimiterID: UInt32, closingID: UInt32, scope: UInt32?)
        case fence(node: NodeID, left: NodeID, right: NodeID, scope: UInt32?)
        case matrix(node: NodeID, beginID: UInt32, endID: UInt32, beginNameIDs: [UInt32], endNameIDs: [UInt32], separatorIDs: [UInt32], scope: UInt32?)
        case matrixFence(node: NodeID, table: NodeID, scope: UInt32?)
        case arrayPreamble(node: NodeID, tokenIDs: [UInt32], scope: UInt32?)
        case scripts(node: NodeID, lowerMarkerID: UInt32?, upperMarkerID: UInt32?, scope: UInt32?)
        case structure(node: NodeID, commandID: UInt32, scope: UInt32?)
        case decoration(node: NodeID, commandID: UInt32, scope: UInt32?)
        case centeredDots(node: NodeID, invocationID: UInt32, futureID: UInt32?, scope: UInt32?)
        case textLeaf(node: NodeID, tokenID: UInt32, scope: UInt32?)
        case textScope(node: NodeID, commandID: UInt32, openingID: UInt32, closingID: UInt32, scope: UInt32?)
    }
    package let originals: [Original]; package let generated: [Generated]; package let definitions: [Definition]; package let expansions: [Expansion]; package let events: [Event]
    package init(originals: [Original], generated: [Generated], definitions: [Definition], expansions: [Expansion], events: [Event]) { self.originals = originals; self.generated = generated; self.definitions = definitions; self.expansions = expansions; self.events = events }
}
package struct MacroCompilationInspection: Codable, Hashable, Sendable {
    package let request: MacroCompileRequest; package let draft: NotationDraft; package let trace: MacroTraceInspection
    package init(request: MacroCompileRequest, draft: NotationDraft, trace: MacroTraceInspection) { self.request = request; self.draft = draft; self.trace = trace }
}
/// A live result is issued only by package code after the actual parse; it cannot be decoded or constructed by clients.
package struct AuthenticatedMacroCompilation: Sendable {
    package let request: MacroCompileRequest
    package let notation: ValidatedNotationDocument
    private let trace: MacroTraceInspection
    package var inspection: MacroCompilationInspection { .init(request: request, draft: notation.draft, trace: trace) }
    package init(request: MacroCompileRequest, draft: NotationDraft, trace: MacroTraceInspection) throws {
        guard draft.sources == request.compile.sources, draft.registry == request.compile.registry, draft.mode == request.compile.mode,
              draft.producer == .compatibilityCompiler(revision: request.selection.compilerProducer) else {
            throw ContractError.invalid("Macro result does not match request and producer")
        }
        self.request = request; self.trace = trace
        self.notation = try ValidatedNotationDocument(draft, budgets: request.compile.budgets,
            authenticatedText: request.selection == .sharedV1 || request.selection == .sharedV2 || request.selection == .sharedV3 || request.selection == .sharedV4 || request.selection == .sharedV5 || request.selection == .sharedV6 || request.selection == .sharedV7 || request.selection == .sharedV8 || (request.selection == .sharedV9 || (request.selection == .sharedV10 || (request.selection == .sharedV11 || (request.selection == .sharedV12 || (request.selection == .sharedV13 || (request.selection == .sharedV14 || request.selection.isSharedV15)))))), authenticatedMacro: true)
    }
}
package enum MacroCompileOutcome: Sendable { case compiled(AuthenticatedMacroCompilation); case rejected([Diagnostic]) }
package protocol MacroCompiling { func compileMacro(_ request: MacroCompileRequest) throws -> MacroCompileOutcome }
