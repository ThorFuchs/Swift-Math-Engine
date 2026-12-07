import RhoeMathModel
import RhoeMathCatalog

/// Request-owned building block for the existing TeX frontend. This is not a
/// public compiler, a second source archive, or an admitted registry selection.
/// The flat parser must eventually drive these operations at its actual scope
/// and token-consumption points; eager preprocessing would change semantics.
struct CallerDefinitionFailure: Error {
    let code: Diagnostic.Code
    let message: String
    let span: SourceSpan
}

final class TextMacroFrontendState {
    /// Parser-facing location identity. Generated tokens have no synthetic
    /// byte offset; their contributors refer only to actual authored spans.
    enum ParserLocation {
        case authored(SourceSpan)
        case generated(id: UInt32, eventIndex: Int, origin: TextMacroExpansionToken.Origin, contributors: [SourceSpan])
    }
    /// Inspection of the computation that actually happened. This value is
    /// neither Codable nor authority to submit notation to an output backend.
    struct TokenTrace: Equatable {
        /// Ordered events from the actual request; token IDs resolve only in
        /// this trace's arena. Nil scope denotes the request root.
        enum LifecycleEvent: Equatable {
            case enterScope(id: UInt32, parent: UInt32?, openingTokenID: UInt32?)
            case leaveScope(id: UInt32, closingTokenID: UInt32?)
            case definition(id: UInt32, primitiveTokenID: UInt32, scope: UInt32?, global: Bool)
            case ignoredProvide(primitiveTokenID: UInt32, nameID: UInt32, declaration: TextMacroScannedArgument, arityTokenIDs: [UInt32], body: TextMacroScannedArgument, scope: UInt32?)
            case aliasAssignment(commandID: UInt32, prefixID: UInt32?, targetID: UInt32, sourceID: UInt32, middleID: UInt32?, syntaxIDs: [UInt32], definitionID: UInt32, scope: UInt32?, global: Bool)
            case tokenAliasAssignment(commandID: UInt32, prefixID: UInt32?, targetID: UInt32, sourceID: UInt32, capturedID: UInt32, middleID: UInt32?, syntaxIDs: [UInt32], selectedBuiltin: Bool, scope: UInt32?, global: Bool)
            case tokenAliasExpansion(invocationID: UInt32, outputID: UInt32, sourceID: UInt32, contributors: [UInt32], selectedBuiltin: Bool, scope: UInt32?)
            case standaloneSuppression(node: NodeID, body: NodeID, controlIDs: [UInt32], scope: UInt32?)
            case currentColor(commandID: UInt32, argumentIDs: [UInt32], scope: UInt32?)
            case noExpand(primitiveTokenID: UInt32, targetTokenID: UInt32, scope: UInt32?)
            case builtinChoice(invocationID: UInt32, first: TextMacroScannedArgument, second: TextMacroScannedArgument, selected: Int, scope: UInt32?)
            case builtinChoiceText(invocationID: UInt32, first: TextMacroScannedArgument, second: TextMacroScannedArgument, selected: Int, scope: UInt32?)
            case expandAfter(invocationID: UInt32, deferredID: UInt32, targetID: UInt32, scope: UInt32?)
            case expansion(index: Int, invocationID: UInt32, scope: UInt32?)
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
        struct Original: Equatable {
            let id: UInt32
            let spelling: String
            let span: SourceSpan
            static func == (lhs: Self, rhs: Self) -> Bool {
                lhs.id == rhs.id && lhs.span == rhs.span && lhs.spelling.utf8.elementsEqual(rhs.spelling.utf8)
            }
        }
        struct Generated: Equatable {
            let id: UInt32
            let spelling: String
            let origin: TextMacroExpansionToken.Origin
            let eventIndex: Int
            static func == (lhs: Self, rhs: Self) -> Bool {
                lhs.id == rhs.id && lhs.eventIndex == rhs.eventIndex && lhs.origin == rhs.origin
                    && lhs.spelling.utf8.elementsEqual(rhs.spelling.utf8)
            }
        }
        struct Definition: Equatable {
            let primitiveTokenID: UInt32
            let scanned: TextMacroScannedDefinition
        }
        let originals: [Original]
        let generated: [Generated]
        let definitions: [Definition]
        let events: [TextMacroExpansionResult]
        let lifecycle: [LifecycleEvent]
        fileprivate let owner: TextMacroArenaIdentity
        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.owner === rhs.owner && lhs.originals == rhs.originals && lhs.generated == rhs.generated
                && lhs.definitions == rhs.definitions && lhs.events == rhs.events && lhs.lifecycle == rhs.lifecycle
        }
    }
    let source: SourceDocument
    private(set) var work: TextMacroWorkBudget
    let originalTokens: [TeXToken]
    let references: [TextMacroTokenReference]
    private let arenaIdentity: TextMacroArenaIdentity
    private var arena: [UInt32: TextMacroTokenReference]
    private(set) var generatedOrigins: [UInt32: TextMacroExpansionToken.Origin] = [:]
    private(set) var generatedEventIndices: [UInt32: Int] = [:]
    private(set) var expansionEvents: [TextMacroExpansionResult] = []
    private var aliasExpansionContributors: [Int: [UInt32]] = [:]
    // These are request-owned emitted tokens, not namespace lookups. A selected
    // builtin retains its captured expansion; all others bypass later lookup.
    private var capturedTokenModes: [UInt32: Bool] = [:]
    private var auxiliaryReferences: [TextMacroTokenReference] = []
    private var auxiliarySpans: [SourceSpan] = []
    private var totalOriginalCount: Int { originalTokens.count + auxiliaryReferences.count }
    private var nextTokenID: UInt32
    private var nextScopeID: UInt32 = 0
    private var scopeIDs: [UInt32] = []
    private var lifecycle: [TokenTrace.LifecycleEvent] = []
    private var namespace = TextMacroNamespace()
    private struct InstalledDefinition {
        let primitiveTokenID: UInt32
        let definition: TextMacroScannedDefinition
    }
    private var definitions: [InstalledDefinition] = []
    private var currentColorBindings: [PresentationIntent] = []

    func setCurrentColor(commandID: UInt32, argumentIDs: [UInt32], specification: String, color: DisplayColor) throws {
        guard arena[commandID]?.spelling == "\\color", !argumentIDs.isEmpty,
              argumentIDs.allSatisfy({ arena[$0] != nil }), DisplayColor.parse(specification) == color,
              currentColorBindings.count < Int(UInt32.max) else {
            throw ContractError.invalid("Invalid current-color assignment")
        }
        try work.charge(.tokens, amount: argumentIDs.count + 2)
        let id = UInt32(currentColorBindings.count)
        try namespace.assign("\\current@color", meaning: .currentColor(id), global: false, work: &work)
        currentColorBindings.append(.init(command: "\\color", specification: specification, color: color,
                                           commandTokenID: commandID, argumentTokenIDs: argumentIDs))
        lifecycle.append(.currentColor(commandID: commandID, argumentIDs: argumentIDs, scope: scopeIDs.last))
    }

    func currentColorForRightDelimiter() throws -> PresentationIntent? {
        switch namespace.lookup("\\current@color") {
        case nil: return nil
        case .currentColor(let id):
            guard Int(id) < currentColorBindings.count else { throw ContractError.invalid("Invalid current-color binding") }
            return currentColorBindings[Int(id)]
        default: throw ContractError.invalid("\\current@color is not a color string")
        }
    }
    private(set) var failedExpansionSpans: [SourceSpan] = []

    convenience init(source: SourceDocument, budgets: EngineBudgets) throws {
        try SourceArchive(primary: source).validate(budgets: budgets)
        let lexer = TeXLexer(bytes: Array(source.text.utf8), tokenBudget: budgets.tokens)
        var work = try TextMacroWorkBudget(limits: budgets)
        try work.charge(.sourceBytes, amount: source.text.utf8.count)
        let tape = try TeXParserTokenTape.scan(source: source, lexer: lexer, mode: .ordinary, maximumDepth: min(budgets.depth, 128)) {
            try work.charge(.tokens)
        }
        try self.init(source: source, budgets: budgets, parserTape: tape, precharged: work)
    }

    /// Share the production parser's already-scanned authored tape. The old
    /// parser has already bounded the retained lexer tokens; debit them before
    /// this state retains any references. Raw-data token windows are a distinct
    /// selection and cannot be silently interpreted as the ordinary macro tape.
    convenience init(source: SourceDocument, budgets: EngineBudgets, parserTape: TeXParserTokenTape) throws {
        try SourceArchive(primary: source).validate(budgets: budgets)
        guard parserTape.mode == .ordinary, parserTape.sourceKey.revision == source.key.revision,
              parserTape.sourceKey.documentID.utf8.elementsEqual(source.key.documentID.utf8),
              parserTape.sourceProfile == source.profile, parserTape.sourceBytes.elementsEqual(source.text.utf8) else {
            throw ContractError.invalid("Macro tape does not match the parser's ordinary source")
        }
        var work = try TextMacroWorkBudget(limits: budgets)
        try work.charge(.sourceBytes, amount: source.text.utf8.count)
        for (index, token) in parserTape.tokens.enumerated() {
            // Match the ordinary lexer's failure boundary and error range even
            // when this internal seam is given tighter limits than the parser.
            guard index < budgets.tokens else {
                throw TeXFailure(code: .resourceExhausted, message: "Token budget exhausted", range: token.range)
            }
            try work.charge(.tokens)
        }
        try self.init(source: source, budgets: budgets, parserTape: parserTape, precharged: work)
    }

    private init(source: SourceDocument, budgets: EngineBudgets, parserTape: TeXParserTokenTape,
                 precharged: TextMacroWorkBudget) throws {
        var work = precharged
        let original = parserTape.tokens
        guard UInt64(original.count) <= UInt64(UInt32.max), parserTape.spellings.count == original.count else {
            throw ContractError.limitExceeded("token IDs")
        }
        // References are retained once in the ordered stream and once in the
        // ID lookup. Charge both before materializing either collection.
        try work.charge(.tokens, amount: original.count)
        try work.charge(.tokens, amount: original.count)
        let identity = TextMacroArenaIdentity()
        let refs = original.indices.map { TextMacroTokenReference(id: UInt32($0), spelling: parserTape.spellings[$0], arenaIdentity: identity) }
        self.source = source; self.originalTokens = original; self.references = refs; self.arenaIdentity = identity
        var arena: [UInt32: TextMacroTokenReference] = [:]
        for reference in refs { arena[reference.id] = reference }
        self.arena = arena
        self.nextTokenID = UInt32(original.count)
        self.work = work
    }

    /// Install one real declaration per separately identified definition source.
    /// All original tokens enter the request arena before any expansion token.
    func installCallerDefinitions(_ sources: [SourceDocument], budgets: EngineBudgets) throws {
        guard generatedOrigins.isEmpty, definitions.isEmpty else { throw ContractError.invalid("Caller definitions must precede expansion") }
        var tapes: [(SourceDocument, [TextMacroTokenReference])] = []
        for document in sources {
            do {
                try work.charge(.sourceBytes, amount: document.text.utf8.count)
                let lexer = TeXLexer(bytes: Array(document.text.utf8), tokenBudget: budgets.tokens)
                let tape = try TeXParserTokenTape.scan(source: document, lexer: lexer, mode: .ordinary, maximumDepth: min(budgets.depth, 128)) {
                    try self.work.charge(.tokens)
                }
                guard UInt64(tape.tokens.count) <= UInt64(UInt32.max - nextTokenID) else { throw ContractError.limitExceeded("caller macro token IDs") }
                guard tape.tokens.count <= Int.max / 3 else { throw ContractError.limitExceeded("caller macro token work") }
                try work.charge(.tokens, amount: tape.tokens.count * 3)
                var refs: [TextMacroTokenReference] = []
                for (token, spelling) in zip(tape.tokens, tape.spellings) {
                    let reference = TextMacroTokenReference(id: nextTokenID, spelling: spelling, arenaIdentity: arenaIdentity)
                    nextTokenID += 1
                    arena[reference.id] = reference
                    auxiliaryReferences.append(reference)
                    auxiliarySpans.append(try document.span(token.spellingRange))
                    refs.append(reference)
                }
                tapes.append((document, refs))
            } catch let failure as TextMacroWorkBudget.Failure { throw failure }
              catch {
                let span = try document.span(0..<document.text.utf8.count)
                throw CallerDefinitionFailure(code: .invalidSyntax, message: "Invalid caller macro definition: \(error)", span: span)
            }
        }
        var names = Set<[UInt8]>()
        for (document, tokens) in tapes {
            do {
                guard tokens.count >= 2, tokens[0].spelling == "\\def", tokens[1].spelling.hasPrefix("\\"), tokens[1].spelling.count > 1 else {
                    throw ContractError.invalid("Expected one \\def declaration with a control-sequence name")
                }
                guard names.insert(Array(tokens[1].spelling.utf8)).inserted else { throw ContractError.invalid("Duplicate caller macro name") }
                var reader = TextMacroArrayInput(tokens: tokens, cursor: 1)
                try define(command: tokens[0], input: &reader, expandedControls: false, builtinControls: true)
                guard let installed = definitions.last else { throw ContractError.invalid("Definition was not installed") }
                let body = installed.definition.body.argumentIDs
                if installed.definition.parameterCount > 0 {
                    var index = 0
                    while index < body.count {
                        try work.charge(.tokens)
                        guard let token = arena[body[index]] else { throw ContractError.invalid("Missing definition token") }
                        if token.spelling == "#" {
                            guard index + 1 < body.count, let next = arena[body[index + 1]] else { throw ContractError.invalid("Incomplete macro parameter") }
                            if next.spelling != "#" {
                                let bytes = Array(next.spelling.utf8)
                                guard bytes.count == 1, (49...57).contains(bytes[0]), Int(bytes[0] - 48) <= installed.definition.parameterCount else {
                                    throw ContractError.invalid("Invalid macro parameter reference")
                                }
                            }
                            index += 2
                        } else { index += 1 }
                    }
                }
                while let next = reader.peek(), next.spelling == " " { _ = try reader.pop(work: &work) }
                guard reader.peek() == nil else { throw ContractError.invalid("A caller definition source must contain exactly one declaration") }
            } catch let failure as TextMacroWorkBudget.Failure { throw failure }
              catch {
                let span = try document.span(0..<document.text.utf8.count)
                throw CallerDefinitionFailure(code: .invalidSyntax, message: "Invalid caller macro definition: \(error)", span: span)
            }
        }
    }

    func enterScope(openingTokenID: UInt32? = nil, bracket: Bool = false) throws {
        if let id = openingTokenID {
            guard let token = arena[id], token.spelling.utf8.elementsEqual((bracket ? "[" : "{").utf8) else {
                throw ContractError.invalid("Macro scope opening is not an actual delimiter token")
            }
        }
        guard nextScopeID < UInt32.max else { throw ContractError.limitExceeded("macro scope IDs") }
        try work.charge(.tokens, amount: 2) // live scope ID and ordered event
        let id = nextScopeID, parent = scopeIDs.last
        try namespace.enterScope(work: &work)
        nextScopeID += 1
        scopeIDs.append(id)
        lifecycle.append(.enterScope(id: id, parent: parent, openingTokenID: openingTokenID))
    }
    func leaveScope(closingTokenID: UInt32? = nil, bracket: Bool = false) throws {
        if let id = closingTokenID {
            guard let token = arena[id], token.spelling.utf8.elementsEqual((bracket ? "]" : "}").utf8) else {
                throw ContractError.invalid("Macro scope closing is not an actual delimiter token")
            }
        }
        guard let id = scopeIDs.last else { throw ContractError.invalid("Macro scope underflow") }
        try work.charge(.tokens) // ordered event; live depth is released by namespace
        try namespace.leaveScope(work: &work)
        scopeIDs.removeLast()
        lifecycle.append(.leaveScope(id: id, closingTokenID: closingTokenID))
    }
    func push(_ tokens: [TextMacroTokenReference], onto stream: inout TextMacroTokenStream) throws {
        // Charge the arena checks before walking a caller-provided collection.
        try work.charge(.tokens, amount: tokens.count)
        for token in tokens {
            guard let known = arena[token.id], known == token else {
                throw TextMacroArgumentError.mismatchedArenaToken(token.id)
            }
        }
        try stream.push(tokens, work: &work)
    }
    func pop(from stream: inout TextMacroTokenStream) throws -> TextMacroTokenReference? {
        guard let token = try stream.pop(work: &work) else { return nil }
        guard let known = arena[token.id], known == token else {
            throw TextMacroArgumentError.mismatchedArenaToken(token.id)
        }
        return token
    }

    /// Scan the argument before expansion, then retain its exact request-owned
    /// references. The parser receives a boundary rather than a byte window.
    func scanParserArgument(from stream: inout TextMacroTokenStream) throws
        -> (scan: TextMacroScannedArgument, references: [TextMacroTokenReference]) {
        let scan = try TextMacroArgumentScanner.scan(&stream, delimiters: [], work: &work, validatedArena: arena)
        try work.charge(.tokens, amount: scan.argumentIDs.count)
        let references = try scan.argumentIDs.map { id in
            guard let reference = arena[id] else { throw ContractError.invalid("Missing scanned argument token") }
            return reference
        }
        return (scan, references)
    }
    /// Pinned optional arguments scan unexpanded tokens to the matching top-level ].
    func scanParserOptionalArgument(from stream: inout TextMacroTokenStream) throws
        -> (opening: UInt32, scan: TextMacroScannedArgument, references: [TextMacroTokenReference]) {
        guard let token = stream.peek(), token.spelling.utf8.elementsEqual("[".utf8),
              let opening = try pop(from: &stream), opening == token else {
            throw ContractError.invalid("Optional argument requires its actual opening bracket")
        }
        let scan = try TextMacroArgumentScanner.scan(&stream, delimiters: ["]"], work: &work, validatedArena: arena)
        guard scan.delimiterIDs.count == 1 else { throw ContractError.invalid("Optional argument lost its closing bracket") }
        try work.charge(.tokens, amount: scan.argumentIDs.count)
        let references = try scan.argumentIDs.map { id in
            guard let reference = arena[id] else { throw ContractError.invalid("Missing optional argument token") }
            return reference
        }
        return (opening.id, scan, references)
    }
    func recordStandaloneSuppression(node: NodeID, body: NodeID, controlIDs: [UInt32]) throws {
        guard scopeIDs.isEmpty, !controlIDs.isEmpty, Set(controlIDs).count == controlIDs.count,
              controlIDs.allSatisfy({ id in arena[id].map { ["\\notag", "\\nonumber"].contains($0.spelling) } ?? false }) else {
            throw ContractError.invalid("Invalid standalone suppression controls")
        }
        try work.charge(.tokens, amount: controlIDs.count + 1)
        lifecycle.append(.standaloneSuppression(node: node, body: body, controlIDs: controlIDs, scope: scopeIDs.last))
    }

    func recordConsumedSymbol(node: NodeID, token: TextMacroTokenReference) throws {
        guard let known = arena[token.id], known == token else {
            throw TextMacroArgumentError.mismatchedArenaToken(token.id)
        }
        try work.charge(.tokens) // ordered symbol emission event
        lifecycle.append(.symbol(node: node, tokenID: token.id, scope: scopeIDs.last))
    }
    func recordDirectOperator(node: NodeID, token: TextMacroTokenReference) throws {
        guard let known = arena[token.id], known == token else {
            throw TextMacroArgumentError.mismatchedArenaToken(token.id)
        }
        try work.charge(.tokens)
        lifecycle.append(.directOperator(node: node, tokenID: token.id, scope: scopeIDs.last))
    }
    func recordCompoundOperator(node: NodeID, token: TextMacroTokenReference) throws {
        guard let known = arena[token.id], known == token,
              OperatorBuiltinDefinition.names.contains(token.spelling) else {
            throw ContractError.invalid("Compound operator requires its actual builtin token")
        }
        try work.charge(.tokens)
        lifecycle.append(.compoundOperator(node: node, tokenID: token.id, scope: scopeIDs.last))
    }
    func recordStretchArrow(node: NodeID, commandID: UInt32) throws {
        guard let token = arena[commandID], StretchArrowCommand(rawValue: token.spelling) != nil else {
            throw ContractError.invalid("Stretch arrow needs its actual command")
        }
        try work.charge(.tokens)
        lifecycle.append(.stretchArrow(node: node, commandID: commandID, scope: scopeIDs.last))
    }
    func recordStackedAttachment(node: NodeID, commandID: UInt32) throws {
        guard let token = arena[commandID], StackedAttachmentCommand(rawValue: token.spelling) != nil else {
            throw ContractError.invalid("Stacked attachment needs its actual command")
        }
        try work.charge(.tokens)
        lifecycle.append(.stackedAttachment(node: node, commandID: commandID, scope: scopeIDs.last))
    }
    func recordNamedOperator(node: NodeID, commandID: UInt32, starID: UInt32?) throws {
        let spelling = arena[commandID]?.spelling
        guard ["\\operatorname", "\\operatornamewithlimits"].contains(spelling),
              starID.map({ spelling == "\\operatorname" && arena[$0]?.spelling == "*" }) ?? true else {
            throw ContractError.invalid("Named operator requires actual command and star tokens")
        }
        try work.charge(.tokens)
        lifecycle.append(.namedOperator(node: node, commandID: commandID, starID: starID, scope: scopeIDs.last))
    }
    func recordDirectSpace(node: NodeID, token: TextMacroTokenReference) throws {
        guard let known = arena[token.id], known == token else {
            throw TextMacroArgumentError.mismatchedArenaToken(token.id)
        }
        try work.charge(.tokens)
        lifecycle.append(.directSpace(node: node, tokenID: token.id, scope: scopeIDs.last))
    }
    func recordDirectRelation(node: NodeID, token: TextMacroTokenReference) throws {
        guard let known = arena[token.id], known == token else {
            throw TextMacroArgumentError.mismatchedArenaToken(token.id)
        }
        guard RelationBuiltinDefinition.names.contains(where: { $0.utf8.elementsEqual(token.spelling.utf8) }) else {
            throw ContractError.invalid("Relation binding requires an actual selected relation token")
        }
        try work.charge(.tokens)
        lifecycle.append(.directRelation(node: node, tokenID: token.id, scope: scopeIDs.last))
    }
    func recordLimitControl(node: NodeID, token: TextMacroTokenReference) throws {
        guard let known = arena[token.id], known == token, ["\\limits", "\\nolimits"].contains(token.spelling) else {
            throw ContractError.invalid("Limit control is not an actual selected token")
        }
        try work.charge(.tokens)
        lifecycle.append(.limitControl(node: node, tokenID: token.id, scope: scopeIDs.last))
    }
    func recordDelimiter(node: NodeID, commandID: UInt32, token: TextMacroTokenReference) throws {
        guard let command = arena[commandID], (["\\left", "\\middle", "\\right"].contains(command.spelling) || OperatorDelimiterContract.fixedCommand(command.spelling) != nil),
              let known = arena[token.id], known == token else {
            throw ContractError.invalid("Delimiter event requires the actual command and argument tokens")
        }
        try work.charge(.tokens)
        lifecycle.append(.delimiter(node: node, commandID: commandID, delimiterID: token.id, scope: scopeIDs.last))
    }
    func recordGroupedDelimiter(node: NodeID, commandID: UInt32, openingID: UInt32, delimiterID: UInt32, closingID: UInt32) throws {
        guard let command = arena[commandID], OperatorDelimiterContract.fixedCommand(command.spelling) != nil,
              arena[openingID]?.spelling == "{", arena[delimiterID] != nil, arena[closingID]?.spelling == "}" else {
            throw ContractError.invalid("Grouped delimiter requires actual fixed command and brace tokens")
        }
        try work.charge(.tokens)
        lifecycle.append(.groupedDelimiter(node: node, commandID: commandID, openingID: openingID,
                                           delimiterID: delimiterID, closingID: closingID, scope: scopeIDs.last))
    }
    func recordFence(node: NodeID, left: NodeID, right: NodeID) throws {
        try work.charge(.tokens)
        lifecycle.append(.fence(node: node, left: left, right: right, scope: scopeIDs.last))
    }
    func recordMatrix(node: NodeID, beginID: UInt32, endID: UInt32, beginNameIDs: [UInt32], endNameIDs: [UInt32], separatorIDs: [UInt32]) throws {
        guard arena[beginID]?.spelling == "\\begin", arena[endID]?.spelling == "\\end",
              (beginNameIDs + endNameIDs + separatorIDs).allSatisfy({ arena[$0] != nil }) else {
            throw ContractError.invalid("Matrix event requires actual arena tokens")
        }
        try work.charge(.tokens, amount: 1 + beginNameIDs.count + endNameIDs.count + separatorIDs.count)
        lifecycle.append(.matrix(node: node, beginID: beginID, endID: endID,
            beginNameIDs: beginNameIDs, endNameIDs: endNameIDs, separatorIDs: separatorIDs, scope: scopeIDs.last))
    }
    func recordSubstack(node: NodeID, commandID: UInt32, argumentIDs: [UInt32], separatorIDs: [UInt32]) throws {
        guard arena[commandID]?.spelling == "\\substack", (1...2).contains(argumentIDs.count),
              (argumentIDs + separatorIDs).allSatisfy({ arena[$0] != nil }) else {
            throw ContractError.invalid("Substack requires its actual command and argument tokens")
        }
        try work.charge(.tokens, amount: 1 + argumentIDs.count + separatorIDs.count)
        lifecycle.append(.substack(node: node, commandID: commandID, argumentIDs: argumentIDs, separatorIDs: separatorIDs, scope: scopeIDs.last))
    }
    func recordMatrixFence(node: NodeID, table: NodeID) throws {
        try work.charge(.tokens)
        lifecycle.append(.matrixFence(node: node, table: table, scope: scopeIDs.last))
    }
    func recordArrayPreamble(node: NodeID, tokenIDs: [UInt32]) throws {
        guard !tokenIDs.isEmpty, tokenIDs.allSatisfy({ arena[$0] != nil }) else {
            throw ContractError.invalid("Array preamble requires actual tokens")
        }
        try work.charge(.tokens, amount: tokenIDs.count + 1)
        lifecycle.append(.arrayPreamble(node: node, tokenIDs: tokenIDs, scope: scopeIDs.last))
    }
    func recordTableOptions(node: NodeID, tokenIDs: [UInt32]) throws {
        guard tokenIDs.allSatisfy({ arena[$0] != nil }) else { throw ContractError.invalid("Table options require actual tokens") }
        try work.charge(.tokens, amount: tokenIDs.count + 1)
        lifecycle.append(.tableOptions(node: node, tokenIDs: tokenIDs, scope: scopeIDs.last))
    }
    func recordTableRules(node: NodeID, tokenIDs: [UInt32], boundaries: [Int]) throws {
        guard !tokenIDs.isEmpty, tokenIDs.count == boundaries.count,
              tokenIDs.allSatisfy({ id in arena[id].map { ["\\hline", "\\hdashline"].contains($0.spelling) } ?? false }) else {
            throw ContractError.invalid("Table rules require actual tokens")
        }
        try work.charge(.tokens, amount: tokenIDs.count * 2 + 1)
        lifecycle.append(.tableRules(node: node, tokenIDs: tokenIDs, boundaries: boundaries, scope: scopeIDs.last))
    }
    struct StretchRead {
        let value: Double
        let tokenLocations: [ParserLocation]
    }
    func readTableStretch(beginID: UInt32) throws -> StretchRead? {
        guard arena[beginID]?.spelling == "\\begin" else { throw ContractError.invalid("Stretch requires its actual table owner") }
        guard let meaning = namespace.lookup("\\arraystretch") else { return nil }
        guard case .authored(let id) = meaning, Int(id) < definitions.count else {
            throw ContractError.invalid("Arraystretch binding is not an authored macro")
        }
        let installed = definitions[Int(id)], definition = installed.definition
        guard definition.parameterCount == 0 else { throw ContractError.invalid("Arraystretch must expand without arguments") }
        let body = try definition.body.argumentIDs.map { id -> TextMacroTokenReference in
            guard let token = arena[id] else { throw ContractError.invalid("Arraystretch body lost its token") }; return token
        }
        try work.charge(.expansionSteps)
        try work.charge(.referenceMaxExpand)
        let output = try expandKnownStream(body, selectedControls: true, builtinControls: true)
        let value = try ArrayStretchSyntax.parse(output.map(\.spelling).joined())
        let ids = [installed.primitiveTokenID, definition.nameID] + output.map(\.id)
        try work.charge(.tokens, amount: ids.count + 1)
        lifecycle.append(.tableStretch(beginID: beginID, definitionID: id, tokenIDs: ids, scope: scopeIDs.last))
        return .init(value: value, tokenLocations: try parserLocations(for: ids))
    }
    func installTableNamespace(beginID: UInt32) throws {
        guard ["\\begin", "\\substack"].contains(arena[beginID]?.spelling ?? ""), !scopeIDs.isEmpty else { throw ContractError.invalid("Table namespace needs an actual owner token and scope") }
        try work.charge(.tokens)
        try namespace.assign("\\cr", meaning: .primitive(.tableRowBreak), global: false, work: &work)
        lifecycle.append(.tableNamespace(beginID: beginID, scope: scopeIDs.last))
    }
    func recordTableDistance(node: NodeID, row: Int, tokenIDs: [UInt32]) throws {
        guard tokenIDs.count >= 3, arena[tokenIDs[0]]?.spelling == "\\\\", arena[tokenIDs[1]]?.spelling == "[",
              arena[tokenIDs[tokenIDs.count - 1]]?.spelling == "]", tokenIDs.allSatisfy({ arena[$0] != nil }) else {
            throw ContractError.invalid("Table row distance requires actual break and bracket tokens")
        }
        try work.charge(.tokens, amount: tokenIDs.count + 1)
        lifecycle.append(.tableDistance(node: node, row: row, tokenIDs: tokenIDs, scope: scopeIDs.last))
    }
    func recordScripts(node: NodeID, lower: UInt32?, upper: UInt32?) throws {
        guard lower != nil || upper != nil else { throw ContractError.invalid("Script node needs an actual marker") }
        for (id, expected) in [(lower, "_"), (upper, "^")] {
            if let id { guard let token = arena[id], token.spelling.utf8.elementsEqual(expected.utf8) else {
                throw ContractError.invalid("Script marker is not an actual token")
            } }
        }
        try work.charge(.tokens)
        lifecycle.append(.scripts(node: node, lowerMarkerID: lower, upperMarkerID: upper, scope: scopeIDs.last))
    }
    func recordStructure(node: NodeID, commandID: UInt32) throws {
        guard let token = arena[commandID] else { throw ContractError.invalid("Missing actual structure token") }
        let fraction = FeatureFractionCommand(rawValue: String(token.spelling.dropFirst()))
        let admittedFraction = token.spelling.hasPrefix("\\") && fraction != nil
        let admittedFont = FontStyleRegistry.fontCommands.contains { $0.spelling.utf8.elementsEqual(token.spelling.utf8) }
        guard ["\\frac", "\\sqrt", "\\color", "\\textcolor", "\\colorbox", "\\fcolorbox", "\\fbox"].contains(where: { token.spelling.utf8.elementsEqual($0.utf8) }) || EnclosureKind(rawValue: token.spelling) != nil || admittedFraction || admittedFont else {
            throw ContractError.invalid("Structure command is not an actual selected token")
        }
        try work.charge(.tokens)
        lifecycle.append(.structure(node: node, commandID: commandID, scope: scopeIDs.last))
    }
    func recordDecoration(node: NodeID, commandID: UInt32) throws {
        guard let token = arena[commandID], let kind = DecorationKind(rawValue: String(token.spelling.dropFirst())),
              kind.command == token.spelling else { throw ContractError.invalid("Decoration command is not an actual arena token") }
        try work.charge(.tokens)
        lifecycle.append(.decoration(node: node, commandID: commandID, scope: scopeIDs.last))
    }
    func recordCenteredDots(node: NodeID, invocationID: UInt32, futureID: UInt32?) throws {
        guard let token = arena[invocationID], token.spelling == "\\cdots",
              futureID.map({ arena[$0] != nil }) ?? true else {
            throw ContractError.invalid("Centered dots require their actual invocation and future token")
        }
        try work.charge(.tokens)
        lifecycle.append(.centeredDots(node: node, invocationID: invocationID, futureID: futureID, scope: scopeIDs.last))
    }
    func chargePinnedDefinitionBytes(_ bytes: Int) throws { try work.charge(.sourceBytes, amount: bytes) }
    func chargePinnedMacroExpansion() throws {
        try work.charge(.expansionSteps); try work.charge(.referenceMaxExpand)
    }
    func recordTextMathTransition(node: NodeID, openingID: UInt32, closingID: UInt32) throws {
        guard let opening = arena[openingID]?.spelling, let closing = arena[closingID]?.spelling,
              (opening == "$" && closing == "$") || (opening == "\\(" && closing == "\\)") else {
            throw ContractError.invalid("Text math transition requires its actual delimiters")
        }
        try work.charge(.tokens)
        lifecycle.append(.textMathTransition(node: node, openingID: openingID, closingID: closingID, scope: scopeIDs.last))
    }
    func recordTextLeaf(node: NodeID, token: TextMacroTokenReference) throws {
        guard arena[token.id] == token else { throw ContractError.invalid("Text leaf requires its actual arena token") }
        try work.charge(.tokens)
        lifecycle.append(.textLeaf(node: node, tokenID: token.id, scope: scopeIDs.last))
    }
    func recordTextScope(node: NodeID, commandID: UInt32, openingID: UInt32, closingID: UInt32, allowStyled: Bool = false, allowAccent: Bool = false, allowGroup: Bool = false, allowBox: Bool = false) throws {
        guard let spelling = arena[commandID]?.spelling,
              spelling == "\\text" || (allowStyled && TextStyleCommand(rawValue: spelling) != nil) || (allowAccent && TextAccentCommand(rawValue: spelling) != nil) || (allowGroup && commandID == openingID && spelling == "{") || (allowBox && ["\\colorbox", "\\fcolorbox", "\\fbox", "\\sout", "\\tag", "\\angl"].contains(spelling)),
              ((arena[openingID]?.spelling == "{" && arena[closingID]?.spelling == "}") ||
               (allowBox && openingID == closingID && arena[openingID] != nil)) else {
            throw ContractError.invalid("Text scope requires its actual command and argument delimiters")
        }
        try work.charge(.tokens)
        lifecycle.append(.textScope(node: node, commandID: commandID, openingID: openingID, closingID: closingID, scope: scopeIDs.last))
    }
    func chargeRetainedParserSpans(_ count: Int) throws {
        try work.charge(.tokens, amount: count)
    }
    func chargeFeatureWork() throws { try work.charge(.expansionSteps) }
    func inspectParserToken(id: UInt32) throws -> (spelling: String, location: ParserLocation) {
        guard let token = arena[id] else { throw ContractError.invalid("Unknown consumed macro token") }
        return (token.spelling, try parserLocation(for: token))
    }
    func parserLocations(for ids: [UInt32]) throws -> [ParserLocation] {
        try work.charge(.tokens, amount: ids.count)
        return try ids.map { id in
            guard let token = arena[id] else { throw ContractError.invalid("Missing scanned origin token") }
            return try parserLocation(for: token)
        }
    }
    func pushParserBoundary(onto stream: inout TextMacroTokenStream) throws {
        try stream.pushBoundary(work: &work)
    }
    func closeParserBoundary(in stream: inout TextMacroTokenStream) throws {
        try stream.closeBoundary(work: &work)
    }

    /// Expand only the head requested by a parser. Definitions, groups and
    /// unexpandable tokens are returned to the parser for execution at their
    /// real position; looking ahead must not execute a later assignment.
    func expandedHead(in stream: inout TextMacroTokenStream, builtinControls: Bool = false, textMode: Bool = false) throws -> TextMacroTokenReference? {
        while let token = stream.peek() {
            guard let known = arena[token.id], known == token else {
                throw TextMacroArgumentError.mismatchedArenaToken(token.id)
            }
            if capturedTokenModes[token.id] == false { return token }
            if capturedTokenModes[token.id] == true || (builtinControls && (isSelectedBuiltin(token.spelling) || isExpandableAlias(token.spelling))) {
                guard try expandSelectedOnce(in: &stream, textMode: textMode) else { throw ContractError.invalid("Selected expansion did not advance") }
                continue
            }
            guard isAuthored(token.spelling) else { return token }
            guard let invocation = try stream.pop(work: &work) else {
                throw ContractError.invalid("Missing macro stream head")
            }
            let expansion = try expand(invocation: invocation, input: &stream)
            try stream.push(expansion.tokens, work: &work)
        }
        return nil
    }

    /// Caller is positioned on the actual original primitive. The stream
    /// overload below is used when the primitive is reached through a chunk.
    func define(cursor: inout Int) throws {
        guard cursor >= 0, cursor < references.count else { throw TextMacroDefinitionError.missingDefinition }
        let command = references[cursor]
        var reader = TextMacroArrayInput(tokens: references, cursor: cursor + 1)
        defer { cursor = reader.cursor }
        try define(command: command, input: &reader)
    }

    func define<Input: TextMacroScanInput>(command: TextMacroTokenReference, input: inout Input, expandedControls: Bool = false, builtinControls: Bool = false, textMode: Bool = false, recordIgnored: Bool = false) throws {
        guard let known = arena[command.id], known == command else {
            throw TextMacroArgumentError.mismatchedArenaToken(command.id)
        }
        let global: Bool
        let expanded: Bool
        let isCommand = ["\\newcommand", "\\renewcommand", "\\providecommand"].contains(command.spelling)
        if command.spelling.utf8.elementsEqual("\\def".utf8) { global = false }
        else if command.spelling.utf8.elementsEqual("\\gdef".utf8) { global = true }
        else if command.spelling == "\\edef" { global = false }
        else if command.spelling == "\\xdef" { global = true }
        else if isCommand { global = false }
        else { throw ContractError.invalid("Expected a selected definition primitive") }
        expanded = command.spelling == "\\edef" || command.spelling == "\\xdef"
        try work.charge(.tokens)
        var definition = try isCommand
            ? TextMacroCommandScanner.scan(&input, work: &work, arena: arena, allowLargeArity: expandedControls)
            : TextMacroDefinitionScanner.scan(&input, work: &work, validatedArena: arena)
        guard UInt64(definitions.count) < UInt64(UInt32.max), let name = arena[definition.nameID] else {
            throw ContractError.limitExceeded("macro definitions")
        }
        if isCommand {
            let exists = namespace.lookup(name.spelling) != nil || KaTeX0191DefinedControls.contains(name.spelling)
            if command.spelling == "\\newcommand", exists { throw ContractError.invalid("Command already defined") }
            if command.spelling == "\\renewcommand", !exists { throw ContractError.invalid("Command is not defined") }
            if command.spelling == "\\providecommand", exists {
                if recordIgnored {
                    guard let declaration = definition.declarationName else { throw ContractError.invalid("Missing provide-command declaration") }
                    try work.charge(.tokens)
                    lifecycle.append(.ignoredProvide(primitiveTokenID: command.id, nameID: definition.nameID,
                        declaration: declaration, arityTokenIDs: definition.arityTokenIDs, body: definition.body, scope: scopeIDs.last))
                }
                return
            }
        }
        if expanded {
            guard expandedControls || definition.terminalInsertedBraceID == nil else {
                throw ContractError.invalid("Expanded definition with terminal hash is not selected")
            }
            // Selected finite slice: authored macros can expand, while remaining
            // control sequences are refused until their expansion semantics are ported.
            let original = definition.body
            var references = try original.argumentIDs.map { id -> TextMacroTokenReference in
                guard let token = arena[id] else { throw ContractError.invalid("Missing expanded-definition token") }
                return token
            }
            if expandedControls, let inserted = definition.terminalInsertedBraceID {
                guard let token = arena[inserted] else { throw ContractError.invalid("Missing inserted definition brace") }
                try work.charge(.tokens)
                references.append(token)
            }
            var result = try expandKnownStream(references, rejectUnexpandedControls: true, selectedControls: expandedControls, builtinControls: builtinControls, textMode: textMode)
            if expandedControls, let inserted = definition.terminalInsertedBraceID {
                guard result.last?.id == inserted else { throw ContractError.invalid("Expanded definition lost its inserted brace") }
                result.removeLast()
            }
            try work.charge(.tokens, amount: result.count)
            definition = .init(nameID: definition.nameID, parameterMarkerIDs: definition.parameterMarkerIDs,
                parameterNumberIDs: definition.parameterNumberIDs, delimiters: definition.delimiters,
                body: .init(skippedSpaceIDs: original.skippedSpaceIDs, argumentIDs: result.map(\.id),
                            removedOuterBraceIDs: original.removedOuterBraceIDs, delimiterIDs: original.delimiterIDs),
                terminalHashID: definition.terminalHashID, terminalInsertedBraceID: definition.terminalInsertedBraceID,
                unexpandedBody: original)
        }
        let id = UInt32(definitions.count)
        try work.charge(.tokens, amount: 2) // primitive contribution and ordered definition event
        try namespace.assign(name.spelling, meaning: .authored(id), global: global, work: &work)
        definitions.append(.init(primitiveTokenID: command.id, definition: definition))
        lifecycle.append(.definition(id: id, primitiveTokenID: command.id, scope: scopeIDs.last, global: global))
    }

    /// Snapshot an already-authored definition. The source and lookahead are
    /// read without expansion; futurelet reinserts both tokens in parser order.
    func assignAlias(command: TextMacroTokenReference, prefix: TextMacroTokenReference?, prefixSpaces: [UInt32], input: inout TextMacroTokenStream) throws {
        guard arena[command.id] == command, ["\\let", "\\futurelet"].contains(command.spelling),
              prefix == nil || (prefix?.spelling == "\\global" && arena[prefix!.id] == prefix!) else {
            throw ContractError.invalid("Invalid alias assignment primitive")
        }
        guard let target = try pop(from: &input), !["\\", "{", "}", "$", "&", "#", "^", "_", "EOF", " "].contains(target.spelling) else {
            throw ContractError.invalid("Expected an alias control sequence")
        }
        guard prefixSpaces.allSatisfy({ arena[$0]?.spelling == " " }) else { throw ContractError.invalid("Invalid global prefix spaces") }
        var syntax = prefixSpaces
        var middle: TextMacroTokenReference?
        let source: TextMacroTokenReference
        if command.spelling == "\\futurelet" {
            guard let m = try pop(from: &input), let s = try pop(from: &input) else {
                throw ContractError.invalid("Incomplete futurelet assignment")
            }
            middle = m; source = s
        } else {
            while let next = input.peek(), next.spelling == " " {
                guard let space = try pop(from: &input) else { throw ContractError.invalid("Missing assignment space") }
                syntax.append(space.id)
            }
            if input.peek()?.spelling == "=" {
                guard let equals = try pop(from: &input) else { throw ContractError.invalid("Missing assignment equals") }
                syntax.append(equals.id)
                if input.peek()?.spelling == " " {
                    guard let space = try pop(from: &input) else { throw ContractError.invalid("Missing assignment space") }
                    syntax.append(space.id)
                }
            }
            guard let s = try pop(from: &input) else { throw ContractError.invalid("Missing alias meaning") }
            source = s
        }
        let base = [prefix?.id, command.id, target.id, middle?.id, source.id].compactMap { $0 } + syntax
        switch namespace.lookup(source.spelling) {
        case .authored(let id), .alias(let id, _):
            let inherited: [UInt32]
            if case .alias(_, let ids) = namespace.lookup(source.spelling) { inherited = ids } else { inherited = [] }
            let contributors = base + inherited
            try work.charge(.tokens, amount: contributors.count + 1)
            try namespace.assign(target.spelling, meaning: .alias(definitionID: id, contributors: contributors), global: prefix != nil, work: &work)
            lifecycle.append(.aliasAssignment(commandID: command.id, prefixID: prefix?.id, targetID: target.id, sourceID: source.id,
                                              middleID: middle?.id, syntaxIDs: syntax, definitionID: id, scope: scopeIDs.last, global: prefix != nil))
        case .currentColor:
            let span = try authoredContributions(for: source.id).first ?? sourceSpan(for: command.id)
            throw CallerDefinitionFailure(code: .unsupportedFeature, message: "Current-color string alias is not supported", span: span)
        default:
            let capturedID: UInt32
            let builtin: Bool
            let inherited: [UInt32]
            if case .tokenAlias(let id, let selected, let ids) = namespace.lookup(source.spelling) {
                capturedID = id; builtin = selected; inherited = ids
            } else {
                capturedID = source.id; inherited = []
                builtin = namespace.lookup(source.spelling) == nil && isSelectedBuiltin(source.spelling)
            }
            let contributors = base + inherited
            try work.charge(.tokens, amount: contributors.count + 1)
            try namespace.assign(target.spelling, meaning: .tokenAlias(sourceID: capturedID, selectedBuiltin: builtin, contributors: contributors), global: prefix != nil, work: &work)
            lifecycle.append(.tokenAliasAssignment(commandID: command.id, prefixID: prefix?.id, targetID: target.id, sourceID: source.id, capturedID: capturedID, middleID: middle?.id, syntaxIDs: syntax, selectedBuiltin: builtin, scope: scopeIDs.last, global: prefix != nil))
        }
        if let middle { try push([middle, source], onto: &input) }
    }

    /// Deliver the captured token as a distinct generated token, with the
    /// actual assignment and invocation as its authenticated contributors.
    private func expandTokenAlias(invocation: TextMacroTokenReference, input: inout TextMacroTokenStream) throws {
        guard case .tokenAlias(let sourceID, let builtin, let contributors) = namespace.lookup(invocation.spelling),
              let source = arena[sourceID], nextTokenID < UInt32.max else { throw ContractError.invalid("Invalid captured token meaning") }
        // A captured builtin macro is the original macro meaning, not a
        // wrapper expansion. Its builtin implementation charges its own step.
        if !builtin && !KaTeX0191BuiltinMacros.contains(source.spelling) {
            try work.charge(.expansionSteps); try work.charge(.referenceMaxExpand)
        }
        try work.charge(.tokens, amount: contributors.count + 5)
        let id = nextTokenID; nextTokenID += 1
        let token = TextMacroTokenReference(id: id, spelling: source.spelling, arenaIdentity: arenaIdentity)
        let index = lifecycle.count
        arena[id] = token
        generatedOrigins[id] = .capturedToken(invocationID: invocation.id, sourceID: sourceID, contributors: contributors)
        generatedEventIndices[id] = index
        capturedTokenModes[id] = builtin
        lifecycle.append(.tokenAliasExpansion(invocationID: invocation.id, outputID: id, sourceID: sourceID, contributors: contributors, selectedBuiltin: builtin, scope: scopeIDs.last))
        try input.push([token], work: &work)
    }

    /// Caller is positioned on an original authored invocation. Generated
    /// references use the overload below, driven by the same frontend state.
    func expand(cursor: inout Int) throws -> TextMacroExpansionResult {
        guard cursor >= 0, cursor < references.count else { throw ContractError.invalid("Missing macro invocation") }
        let invocation = references[cursor]
        var next = cursor + 1
        let result = try expand(invocation: invocation, input: references, cursor: &next)
        cursor = next
        return result.event
    }

    struct MaterializedExpansion {
        let event: TextMacroExpansionResult
        let tokens: [TextMacroTokenReference]
    }

    /// Generated IDs retain earlier token links and have no invented source span.
    func expand(invocation: TextMacroTokenReference, input: [TextMacroTokenReference],
                cursor: inout Int) throws -> MaterializedExpansion {
        guard cursor >= 0, cursor <= input.count else { throw TextMacroArgumentError.invalidCursor }
        var reader = TextMacroArrayInput(tokens: input, cursor: cursor)
        defer { cursor = reader.cursor }
        return try expand(invocation: invocation, input: &reader)
    }

    func expand<Input: TextMacroScanInput>(invocation: TextMacroTokenReference,
                input: inout Input) throws -> MaterializedExpansion {
        guard let known = arena[invocation.id], known == invocation,
              let meaning = namespace.lookup(invocation.spelling) else { throw ContractError.invalid("Undefined authored macro") }
        let id: UInt32
        let aliasContributors: [UInt32]
        switch meaning {
        case .authored(let value): id = value; aliasContributors = []
        case .alias(let value, let contributors): id = value; aliasContributors = contributors
        default: throw ContractError.invalid("Undefined authored macro")
        }
        guard Int(id) < definitions.count else { throw ContractError.invalid("Undefined authored macro") }
        try work.charge(.tokens, amount: 1 + aliasContributors.count)
        let event: TextMacroExpansionResult
        do {
            event = try TextMacroExpansion.expand(definitionID: id, definition: definitions[Int(id)].definition,
                invocationID: invocation.id, arena: arena, input: &input, work: &work)
        } catch {
            var actual = invocation.id
            while Int(actual) >= totalOriginalCount, let index = generatedEventIndices[actual],
                  expansionEvents.indices.contains(index), expansionEvents[index].invocationID < actual {
                actual = expansionEvents[index].invocationID
            }
            failedExpansionSpans = (try? sourceSpan(for: actual)).map { [$0] } ?? []
            let installed = definitions[Int(id)]
            if let start = try? sourceSpan(for: installed.primitiveTokenID),
               let endID = installed.definition.body.removedOuterBraceIDs.last,
               let end = try? sourceSpan(for: endID), start.source == end.source, start.start <= end.end {
                failedExpansionSpans.append(.init(source: start.source, start: start.start, end: end.end))
            }
            throw error
        }
        guard UInt64(event.output.count) <= UInt64(UInt32.max - nextTokenID),
              event.output.count <= Int.max / 4 else { throw ContractError.limitExceeded("generated token IDs") }
        // Charge retained arena, origin, event-link and returned-stream references.
        try work.charge(.tokens, amount: event.output.count * 4)
        let eventIndex = expansionEvents.count
        if !aliasContributors.isEmpty { aliasExpansionContributors[eventIndex] = aliasContributors }
        try work.charge(.tokens) // ordered expansion event
        var generated: [TextMacroTokenReference] = []
        for item in event.output {
            let id = nextTokenID
            nextTokenID += 1
            let reference = TextMacroTokenReference(id: id, spelling: item.spelling, arenaIdentity: arenaIdentity)
            arena[id] = reference
            // KaTeX keeps noexpand on copied argument/template tokens. Carry
            // that captured meaning through later authored macro expansions.
            let copiedID: UInt32?
            switch item.origin {
            case .template(let id): copiedID = id
            case .argument(let id, _, _, _): copiedID = id
            default: copiedID = nil
            }
            if let copiedID, capturedTokenModes[copiedID] == false { capturedTokenModes[id] = false }
            generatedOrigins[id] = item.origin
            generatedEventIndices[id] = eventIndex
            generated.append(reference)
        }
        expansionEvents.append(event)
        lifecycle.append(.expansion(index: eventIndex, invocationID: invocation.id, scope: scopeIDs.last))
        return .init(event: event, tokens: generated)
    }

    /// Expand known authored macro tokens from a bounded stack of immutable
    /// chunks. It does not execute definition primitives or build notation;
    /// the real parser must drive those boundaries at its own scope points.
    func expandKnownStream(_ input: [TextMacroTokenReference], rejectUnexpandedControls: Bool = false, selectedControls: Bool = false, builtinControls: Bool = false, textMode: Bool = false) throws -> [TextMacroTokenReference] {
        var stream = TextMacroTokenStream()
        try stream.push(input, work: &work)
        var output: [TextMacroTokenReference] = []
        while let next = stream.peek() {
            // expandTokens (used by edef/xdef) keeps an unexpandable alias
            // token itself, so a later reassignment remains visible.
            if capturedTokenModes[next.id] == false ||
                (capturedTokenModes[next.id] == nil && isUnexpandableTokenAlias(next.spelling)) {
                guard let token = try stream.pop(work: &work), arena[token.id] == token else { throw ContractError.invalid("Missing unexpandable token") }
                try work.charge(.tokens); if selectedControls { try work.charge(.referenceMaxExpand) }
                output.append(token); continue
            }
            if capturedTokenModes[next.id] != false && (capturedTokenModes[next.id] == true || (builtinControls && (isSelectedBuiltin(next.spelling) && !isAuthored(next.spelling) || isTokenAlias(next.spelling)))) {
                guard try expandSelectedOnce(in: &stream, textMode: textMode) else { throw ContractError.invalid("Selected expansion did not advance") }
                continue
            }
            guard let token = try stream.pop(work: &work) else { throw ContractError.invalid("Missing macro token") }
            guard let known = arena[token.id], known == token else {
                throw TextMacroArgumentError.mismatchedArenaToken(token.id)
            }
            if capturedTokenModes[token.id] != false && isAuthored(token.spelling) {
                let expansion = try expand(invocation: token, input: &stream)
                try stream.push(expansion.tokens, work: &work)
            } else if selectedControls && token.spelling == "\\noexpand" {
                try work.charge(.expansionSteps)
                try work.charge(.referenceMaxExpand)
                guard let target = try stream.pop(work: &work), let known = arena[target.id], known == target else {
                    throw ContractError.invalid("Missing noexpand target")
                }
                if target.spelling.hasPrefix("\\"), namespace.lookup(target.spelling) == nil,
                   !KaTeX0191DefinedControls.contains(target.spelling) {
                    throw ContractError.invalid("Undefined noexpand target")
                }
                try work.charge(.tokens, amount: 2)
                try work.charge(.referenceMaxExpand)
                lifecycle.append(.noExpand(primitiveTokenID: token.id, targetTokenID: target.id, scope: scopeIDs.last))
                output.append(target)
            } else {
                let selectedInert = selectedControls && KaTeX0191DefinedControls.contains(token.spelling)
                    && !KaTeX0191BuiltinMacros.contains(token.spelling)
                if rejectUnexpandedControls && ((token.spelling.hasPrefix("\\") && !selectedInert)
                    || (selectedControls && KaTeX0191BuiltinMacros.contains(token.spelling))) {
                    throw ContractError.invalid("Expanded definition contains an unselected control sequence")
                }
                try work.charge(.tokens)
                if selectedControls { try work.charge(.referenceMaxExpand) }
                output.append(token)
            }
        }
        return output
    }

    private func isAuthored(_ spelling: String) -> Bool {
        switch namespace.lookup(spelling) {
        case .authored, .alias: return true
        default: return false
        }
    }
    private func isTokenAlias(_ spelling: String) -> Bool {
        if case .tokenAlias = namespace.lookup(spelling) { return true }; return false
    }
    private func isUnexpandableTokenAlias(_ spelling: String) -> Bool {
        guard case .tokenAlias(let sourceID, let builtin, _) = namespace.lookup(spelling), let source = arena[sourceID] else { return false }
        return !builtin && !KaTeX0191BuiltinMacros.contains(source.spelling) && !KaTeX0191NonPrimitiveFunctions.contains(source.spelling)
    }
    private func isExpandableAlias(_ spelling: String) -> Bool { isAuthored(spelling) || isTokenAlias(spelling) }
    func hasAuthoredDefinition(_ spelling: String) -> Bool { isAuthored(spelling) }
    private func isSelectedBuiltin(_ spelling: String) -> Bool {
        ["\\TextOrMath", "\\@firstoftwo", "\\@secondoftwo", "\\expandafter"].contains(spelling)
    }

    /// Expand exactly one head. Nested expandafter operations use bounded
    /// explicit frames; the deferred tokens and arguments remain real arena IDs.
    private func expandSelectedOnce(in stream: inout TextMacroTokenStream, textMode: Bool = false) throws -> Bool {
        struct Deferred { let invocation: UInt32; let token: TextMacroTokenReference; let target: UInt32 }
        var frames: [Deferred] = [], expanded = false
        while let head = stream.peek() {
            guard let known = arena[head.id], known == head else { throw TextMacroArgumentError.mismatchedArenaToken(head.id) }
            if capturedTokenModes[head.id] == false { break }
            if capturedTokenModes[head.id] == nil && isTokenAlias(head.spelling) {
                guard let invocation = try stream.pop(work: &work) else { throw ContractError.invalid("Missing token alias invocation") }
                try expandTokenAlias(invocation: invocation, input: &stream); expanded = true; break
            }
            if capturedTokenModes[head.id] == nil && isAuthored(head.spelling) {
                guard let invocation = try stream.pop(work: &work) else { throw ContractError.invalid("Missing authored invocation") }
                let result = try expand(invocation: invocation, input: &stream)
                try stream.push(result.tokens, work: &work); expanded = true; break
            }
            if head.spelling == "\\expandafter" {
                guard let invocation = try stream.pop(work: &work), let deferred = try stream.pop(work: &work),
                      let target = stream.peek(), arena[deferred.id] == deferred, arena[target.id] == target else {
                    throw ContractError.invalid("Incomplete expandafter")
                }
                try work.charge(.tokens, amount: 3); try work.charge(.depth)
                frames.append(.init(invocation: invocation.id, token: deferred, target: target.id))
                continue
            }
            if ["\\TextOrMath", "\\@firstoftwo", "\\@secondoftwo"].contains(head.spelling) {
                guard let invocation = try stream.pop(work: &work) else { throw ContractError.invalid("Missing builtin invocation") }
                try work.charge(.expansionSteps); try work.charge(.referenceMaxExpand)
                let first = try TextMacroArgumentScanner.scan(&stream, delimiters: [], work: &work, validatedArena: arena)
                let second = try TextMacroArgumentScanner.scan(&stream, delimiters: [], work: &work, validatedArena: arena)
                let selected = head.spelling == "\\@firstoftwo" || (head.spelling == "\\TextOrMath" && textMode) ? 1 : 2
                let ids = selected == 1 ? first.argumentIDs : second.argumentIDs
                for argument in [first, second] {
                    for count in [argument.skippedSpaceIDs.count, argument.argumentIDs.count, argument.removedOuterBraceIDs.count, argument.delimiterIDs.count] { try work.charge(.tokens, amount: count) }
                }
                try work.charge(.tokens, amount: ids.count); try work.charge(.tokens)
                let references = try ids.map { id -> TextMacroTokenReference in
                    guard let token = arena[id] else { throw ContractError.invalid("Missing builtin argument token") }; return token
                }
                if textMode {
                    lifecycle.append(.builtinChoiceText(invocationID: invocation.id, first: first, second: second, selected: selected, scope: scopeIDs.last))
                } else {
                    lifecycle.append(.builtinChoice(invocationID: invocation.id, first: first, second: second, selected: selected, scope: scopeIDs.last))
                }
                try stream.push(references, work: &work); expanded = true; break
            }
            if !frames.isEmpty {
                if KaTeX0191BuiltinMacros.contains(head.spelling) || (head.spelling.hasPrefix("\\") && !KaTeX0191DefinedControls.contains(head.spelling)) {
                    throw ContractError.invalid("Expandafter target is undefined or an unselected builtin")
                }
            }
            break
        }
        while let frame = frames.popLast() {
            try work.charge(.expansionSteps); try work.charge(.referenceMaxExpand); try work.charge(.tokens)
            try stream.push([frame.token], work: &work)
            lifecycle.append(.expandAfter(invocationID: frame.invocation, deferredID: frame.token.id, targetID: frame.target, scope: scopeIDs.last))
            try work.leaveFrames(); expanded = true
        }
        return expanded
    }

    func expandZeroArgumentStream(invocation: TextMacroTokenReference) throws -> [TextMacroTokenReference] {
        try expandKnownStream([invocation])
    }

    func sourceSpan(for tokenID: UInt32) throws -> SourceSpan {
        let index = Int(tokenID)
        if index < originalTokens.count { return try source.span(originalTokens[index].spellingRange) }
        let auxiliary = index - originalTokens.count
        guard auxiliarySpans.indices.contains(auxiliary) else { throw ContractError.invalid("Unknown original token") }
        return auxiliarySpans[auxiliary]
    }

    /// Resolve only an exact arena token from this request. This is an internal
    /// location value, not a Codable notation or a backend admission authority.
    func parserLocation(for token: TextMacroTokenReference) throws -> ParserLocation {
        guard let known = arena[token.id], known == token else {
            throw TextMacroArgumentError.mismatchedArenaToken(token.id)
        }
        if Int(token.id) < totalOriginalCount { return .authored(try sourceSpan(for: token.id)) }
        guard let origin = generatedOrigins[token.id], let eventIndex = generatedEventIndices[token.id] else {
            throw ContractError.invalid("Missing or invalid generated parser location")
        }
        switch origin {
        case .capturedToken(let invocation, _, _):
            guard lifecycle.indices.contains(eventIndex), invocation < token.id,
                  case .tokenAliasExpansion(let actual, let output, _, _, _, _) = lifecycle[eventIndex], actual == invocation, output == token.id else { throw ContractError.invalid("Invalid captured parser location") }
        default:
            guard expansionEvents.indices.contains(eventIndex), expansionEvents[eventIndex].invocationID < token.id else { throw ContractError.invalid("Invalid expansion parser location") }
        }
        return .generated(id: token.id, eventIndex: eventIndex, origin: origin,
                          contributors: try authoredContributions(for: token.id))
    }

    /// Retain links from the actual single expansion state for the parser's
    /// eventual provenance binding. No generated token gets an authored span.
    /// This is structural inspection only, not a validated logical document.
    func tokenTrace() throws -> TokenTrace {
        let generatedCount = generatedOrigins.count
        guard generatedCount == generatedEventIndices.count,
              generatedCount <= Int.max / 2,
              totalOriginalCount <= Int.max - 2 * generatedCount,
              totalOriginalCount + 2 * generatedCount <= Int.max - definitions.count,
              totalOriginalCount + 2 * generatedCount + definitions.count <= Int.max - expansionEvents.count,
              totalOriginalCount + 2 * generatedCount + definitions.count + expansionEvents.count <= Int.max - lifecycle.count else {
            throw ContractError.limitExceeded("macro trace records")
        }
        // The sort materializes IDs as well as the generated result records.
        try work.charge(.tokens, amount: totalOriginalCount + 2 * generatedCount + definitions.count + expansionEvents.count + lifecycle.count)
        var originals: [TokenTrace.Original] = []
        for reference in references + auxiliaryReferences {
            originals.append(.init(id: reference.id, spelling: reference.spelling, span: try sourceSpan(for: reference.id)))
        }
        var generated: [TokenTrace.Generated] = []
        for id in generatedOrigins.keys.sorted() {
            guard let token = arena[id], let origin = generatedOrigins[id], let eventIndex = generatedEventIndices[id] else {
                throw ContractError.invalid("Invalid generated macro trace link")
            }
            switch origin {
            case .capturedToken(let invocation, _, _):
                guard lifecycle.indices.contains(eventIndex), invocation < id,
                      case .tokenAliasExpansion(let actual, let output, _, _, _, _) = lifecycle[eventIndex], actual == invocation, output == id else { throw ContractError.invalid("Invalid captured trace link") }
            default:
                guard expansionEvents.indices.contains(eventIndex), expansionEvents[eventIndex].invocationID < id else { throw ContractError.invalid("Invalid expansion trace link") }
            }
            generated.append(.init(id: id, spelling: token.spelling, origin: origin, eventIndex: eventIndex))
        }
        return .init(originals: originals, generated: generated,
                     definitions: definitions.map { .init(primitiveTokenID: $0.primitiveTokenID, scanned: $0.definition) },
                     events: expansionEvents, lifecycle: lifecycle, owner: arenaIdentity)
    }

    /// Inspect real authored contributors without inventing a range for a
    /// generated spelling. This is an internal trace, not document authority.
    /// The iterative walk retains repeated contributions and is charged before
    /// each pending reference or result is retained.
    func authoredContributions(for tokenID: UInt32) throws -> [SourceSpan] {
        guard arena[tokenID] != nil else { throw ContractError.invalid("Unknown macro token") }
        try work.charge(.tokens)
        var pending = [tokenID]
        var result: [SourceSpan] = []
        while let id = pending.popLast() {
            if Int(id) < totalOriginalCount {
                try work.charge(.tokens)
                result.append(try sourceSpan(for: id))
                continue
            }
            guard let origin = generatedOrigins[id], let eventIndex = generatedEventIndices[id] else {
                throw ContractError.invalid("Missing generated macro provenance")
            }
            let allLinks: [UInt32]
            switch origin {
            case .capturedToken(let invocation, let source, let contributors):
                allLinks = [invocation, source] + contributors
            default:
                guard expansionEvents.indices.contains(eventIndex) else { throw ContractError.invalid("Missing expansion provenance") }
                let event = expansionEvents[eventIndex]
                let links: [UInt32]
                switch origin {
                case .template(let template): links = [event.invocationID, template]
                case .escapedHash(let first, let second): links = [event.invocationID, first, second]
                case .argument(let argument, let marker, let number, _): links = [event.invocationID, marker, number, argument]
                case .capturedToken: throw ContractError.invalid("Invalid captured provenance")
                }
                allLinks = links + (aliasExpansionContributors[eventIndex] ?? [])
            }
            guard allLinks.allSatisfy({ $0 < id && arena[$0] != nil }) else {
                throw ContractError.invalid("Cyclic or unknown macro provenance")
            }
            try work.charge(.tokens, amount: allLinks.count)
            pending.append(contentsOf: allLinks.reversed())
        }
        return result
    }
}
