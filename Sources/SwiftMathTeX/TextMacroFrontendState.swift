import SwiftMathModel

/// Request-owned building block for the existing TeX frontend. This is not a
/// public compiler, a second source archive, or an admitted registry selection.
/// The flat parser must eventually drive these operations at its actual scope
/// and token-consumption points; eager preprocessing would change semantics.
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
            case noExpand(primitiveTokenID: UInt32, targetTokenID: UInt32, scope: UInt32?)
            case builtinChoice(invocationID: UInt32, first: TextMacroScannedArgument, second: TextMacroScannedArgument, selected: Int, scope: UInt32?)
            case expandAfter(invocationID: UInt32, deferredID: UInt32, targetID: UInt32, scope: UInt32?)
            case expansion(index: Int, invocationID: UInt32, scope: UInt32?)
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

    convenience init(source: SourceDocument, budgets: EngineBudgets) throws {
        try SourceArchive(primary: source).validate(budgets: budgets)
        let lexer = TeXLexer(bytes: Array(source.text.utf8), tokenBudget: budgets.tokens)
        var work = try TextMacroWorkBudget(limits: budgets)
        try work.charge(.sourceBytes, amount: source.text.utf8.count)
        let tape = try TeXParserTokenTape.scan(source: source, lexer: lexer) {
            try work.charge(.tokens)
        }
        try self.init(source: source, budgets: budgets, parserTape: tape, precharged: work)
    }

    /// Share the production parser's already-scanned authored tape. The old
    /// parser has already bounded the retained lexer tokens; debit them before
    /// this state retains any references. Raw-data token windows are a distinct
    /// selection and cannot be silently interpreted as the ordinary macro tape.
    convenience init(source: SourceDocument, budgets: EngineBudgets, parserTape: TeXParserTokenTape,
                     maxExpand: Int? = TextMacroWorkBudget.pinnedReferenceMaxExpand, globalGroup: Bool = false) throws {
        try SourceArchive(primary: source).validate(budgets: budgets)
        guard parserTape.sourceKey.revision == source.key.revision,
              parserTape.sourceKey.documentID.utf8.elementsEqual(source.key.documentID.utf8),
              parserTape.sourceProfile == source.profile, parserTape.sourceBytes.elementsEqual(source.text.utf8) else {
            throw ContractError.invalid("Macro tape does not match the parser's ordinary source")
        }
        var work = try TextMacroWorkBudget(limits: budgets, maxExpand: maxExpand)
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
        namespace.globalGroup = globalGroup
    }

    private init(source: SourceDocument, budgets: EngineBudgets, parserTape: TeXParserTokenTape,
                 precharged: TextMacroWorkBudget) throws {
        var work = precharged
        let original = parserTape.tokens
        guard original.count <= Int(UInt32.max), parserTape.spellings.count == original.count else {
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
        guard let token = arena[commandID], ["\\frac", "\\sqrt"].contains(where: { token.spelling.utf8.elementsEqual($0.utf8) }) else {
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
    func recordTextLeaf(node: NodeID, token: TextMacroTokenReference) throws {
        guard arena[token.id] == token else { throw ContractError.invalid("Text leaf requires its actual arena token") }
        try work.charge(.tokens)
        lifecycle.append(.textLeaf(node: node, tokenID: token.id, scope: scopeIDs.last))
    }
    func recordTextScope(node: NodeID, commandID: UInt32, openingID: UInt32, closingID: UInt32, allowStyled: Bool = false) throws {
        guard let spelling = arena[commandID]?.spelling,
              spelling == "\\text" || (allowStyled && TextStyleCommand(rawValue: spelling) != nil),
              arena[openingID]?.spelling == "{", arena[closingID]?.spelling == "}" else {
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
    /// Set while the head is read in text mode, where KaTeX's \TextOrMath
    /// keeps its text branch.
    private var textMode = false

    func expandedHead(in stream: inout TextMacroTokenStream, builtinControls: Bool = false,
                      textMode: Bool = false) throws -> TextMacroTokenReference? {
        self.textMode = textMode
        defer { self.textMode = false }
        while let token = stream.peek() {
            guard let known = arena[token.id], known == token else {
                throw TextMacroArgumentError.mismatchedArenaToken(token.id)
            }
            if (builtinControls && (isSelectedBuiltin(token.spelling) || isAuthored(token.spelling)))
                || (textMode && token.spelling == "\\TextOrMath") {
                guard try expandSelectedOnce(in: &stream, atInputEnd: true) else { throw ContractError.invalid("Selected expansion did not advance") }
                continue
            }
            guard case .authored = namespace.lookup(token.spelling) else { return token }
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

    /// KaTeX's \let and \futurelet: the name takes the value token's current
    /// meaning, an authored definition or else the token itself. A missing
    /// value (the end of the input) leaves the name as it is.
    func letAssign(name: TextMacroTokenReference, value: TextMacroTokenReference?, global: Bool) throws {
        guard arena[name.id] == name else { throw TextMacroArgumentError.mismatchedArenaToken(name.id) }
        guard !["\\", "{", "}", "$", "&", "#", "^", "_", " "].contains(name.spelling) else {
            throw ContractError.invalid("Expected a control sequence")
        }
        guard let value else { return }
        guard arena[value.id] == value else { throw TextMacroArgumentError.mismatchedArenaToken(value.id) }
        try namespace.assign(name.spelling, meaning: namespace.lookup(value.spelling) ?? .frozenToken(value.id),
                             global: global, work: &work)
    }

    /// The global definitions as KaTeX's macros option spells them: a
    /// replacement text with `#1` to `#9`. A definition that text cannot
    /// carry, one with delimited parameters or with a parameter its body
    /// does not use, is left out.
    func globalMacros() -> [String: String] {
        var macros: [String: String] = [:]
        for (name, meaning) in namespace.globals {
            switch meaning {
            case .primitive(.relax): macros[name] = "\\relax"
            case .frozenToken(let id): if let token = arena[id] { macros[name] = token.spelling }
            case .authored(let id):
                guard Int(id) < definitions.count else { continue }
                let definition = definitions[Int(id)].definition
                guard definition.delimiters.allSatisfy(\.isEmpty) else { continue }
                let spellings = definition.body.argumentIDs.compactMap { arena[$0]?.spelling }
                guard spellings.count == definition.body.argumentIDs.count else { continue }
                var arity = 0, index = 0
                while index + 1 < spellings.count {
                    guard spellings[index] == "#" else { index += 1; continue }
                    if let digit = Int(spellings[index + 1]), (1...9).contains(digit) { arity = max(arity, digit) }
                    index += 2
                }
                guard arity == definition.parameterCount else { continue }
                macros[name] = Self.text(spellings)
            }
        }
        return macros
    }

    /// The replacement text of a parameterless authored definition in scope:
    /// what KaTeX's expandMacroAsText reads for a name like \arraystretch.
    func authoredText(of name: String) -> String? {
        guard case .authored(let id) = namespace.lookup(name), Int(id) < definitions.count else { return nil }
        let definition = definitions[Int(id)].definition
        guard definition.parameterCount == 0, definition.delimiters.allSatisfy(\.isEmpty) else { return nil }
        let spellings = definition.body.argumentIDs.compactMap { arena[$0]?.spelling }
        guard spellings.count == definition.body.argumentIDs.count else { return nil }
        return Self.text(spellings)
    }

    /// Token spellings as source text: a control word is followed by a space
    /// before a letter, so that it reads back as the same tokens.
    static func text(_ spellings: [String]) -> String {
        var text = "", controlWord = false
        for spelling in spellings {
            if controlWord, spelling.first.map({ $0.isLetter || $0 == "@" }) == true { text += " " }
            text += spelling
            controlWord = spelling.count > 1 && spelling.hasPrefix("\\")
                && spelling.dropFirst().allSatisfy { $0.isLetter || $0 == "@" }
        }
        return text
    }

    /// The token a name was let to, when it was not let to a definition.
    func letBinding(of spelling: String) -> TextMacroTokenReference? {
        guard case .frozenToken(let id) = namespace.lookup(spelling) else { return nil }
        return arena[id]
    }

    func define<Input: TextMacroScanInput>(command: TextMacroTokenReference, input: inout Input, expandedControls: Bool = false, builtinControls: Bool = false, forceGlobal: Bool = false) throws {
        guard let known = arena[command.id], known == command else {
            throw TextMacroArgumentError.mismatchedArenaToken(command.id)
        }
        var global: Bool
        let expanded: Bool
        let isCommand = ["\\newcommand", "\\renewcommand", "\\providecommand"].contains(command.spelling)
        if command.spelling.utf8.elementsEqual("\\def".utf8) { global = false }
        else if command.spelling.utf8.elementsEqual("\\gdef".utf8) { global = true }
        else if command.spelling == "\\edef" { global = false }
        else if command.spelling == "\\xdef" { global = true }
        else if isCommand { global = false }
        else { throw ContractError.invalid("Expected a selected definition primitive") }
        global = global || forceGlobal
        expanded = command.spelling == "\\edef" || command.spelling == "\\xdef"
        try work.charge(.tokens)
        var definition = try isCommand
            ? TextMacroCommandScanner.scan(&input, work: &work, arena: arena, allowLargeArity: expandedControls)
            : TextMacroDefinitionScanner.scan(&input, work: &work, validatedArena: arena)
        guard definitions.count < Int(UInt32.max), let name = arena[definition.nameID] else {
            throw ContractError.limitExceeded("macro definitions")
        }
        if isCommand {
            // KaTeX names a command by any single token; a character is
            // already defined as a symbol.
            let exists = namespace.lookup(name.spelling) != nil || KaTeX0191DefinedControls.contains(name.spelling)
                || !name.spelling.hasPrefix("\\")
            if command.spelling == "\\newcommand", exists { throw ContractError.invalid("Command already defined") }
            if command.spelling == "\\renewcommand", !exists { throw ContractError.invalid("Command is not defined") }
            if command.spelling == "\\providecommand", exists { return }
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
            var result = try expandKnownStream(references, rejectUnexpandedControls: true, selectedControls: expandedControls, builtinControls: builtinControls)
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
              case .authored(let id) = namespace.lookup(invocation.spelling),
              Int(id) < definitions.count else { throw ContractError.invalid("Undefined authored macro") }
        try work.charge(.tokens)
        let event = try TextMacroExpansion.expand(definitionID: id, definition: definitions[Int(id)].definition,
            invocationID: invocation.id, arena: arena, input: &input, work: &work)
        guard event.output.count <= Int(UInt32.max - nextTokenID),
              event.output.count <= Int.max / 4 else { throw ContractError.limitExceeded("generated token IDs") }
        // Charge retained arena, origin, event-link and returned-stream references.
        try work.charge(.tokens, amount: event.output.count * 4)
        let eventIndex = expansionEvents.count
        try work.charge(.tokens) // ordered expansion event
        var generated: [TextMacroTokenReference] = []
        for item in event.output {
            let id = nextTokenID
            nextTokenID += 1
            let reference = TextMacroTokenReference(id: id, spelling: item.spelling, arenaIdentity: arenaIdentity)
            arena[id] = reference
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
    func expandKnownStream(_ input: [TextMacroTokenReference], rejectUnexpandedControls: Bool = false, selectedControls: Bool = false, builtinControls: Bool = false) throws -> [TextMacroTokenReference] {
        var stream = TextMacroTokenStream()
        try stream.push(input, work: &work)
        var output: [TextMacroTokenReference] = []
        while let next = stream.peek() {
            if builtinControls && isSelectedBuiltin(next.spelling) && !isAuthored(next.spelling) {
                guard try expandSelectedOnce(in: &stream) else { throw ContractError.invalid("Selected expansion did not advance") }
                continue
            }
            guard let token = try stream.pop(work: &work) else { throw ContractError.invalid("Missing macro token") }
            guard let known = arena[token.id], known == token else {
                throw TextMacroArgumentError.mismatchedArenaToken(token.id)
            }
            if case .authored = namespace.lookup(token.spelling) {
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
        if case .authored = namespace.lookup(spelling) { return true }; return false
    }
    func hasAuthoredDefinition(_ spelling: String) -> Bool { isAuthored(spelling) }
    private func isSelectedBuiltin(_ spelling: String) -> Bool {
        ["\\TextOrMath", "\\@firstoftwo", "\\@secondoftwo", "\\expandafter"].contains(spelling)
    }

    /// Expand exactly one head. Nested expandafter operations use bounded
    /// explicit frames; the deferred tokens and arguments remain real arena IDs.
    /// `atInputEnd`: the stream ends where the input ends, so an incomplete
    /// \expandafter reads the end of the input, as in KaTeX. Inside a
    /// definition body it would read past the body, and is refused.
    private func expandSelectedOnce(in stream: inout TextMacroTokenStream, atInputEnd: Bool = false) throws -> Bool {
        struct Deferred { let invocation: UInt32; let token: TextMacroTokenReference; let target: UInt32 }
        var frames: [Deferred] = [], expanded = false
        while let head = stream.peek() {
            guard let known = arena[head.id], known == head else { throw TextMacroArgumentError.mismatchedArenaToken(head.id) }
            if isAuthored(head.spelling) {
                guard let invocation = try stream.pop(work: &work) else { throw ContractError.invalid("Missing authored invocation") }
                let result = try expand(invocation: invocation, input: &stream)
                try stream.push(result.tokens, work: &work); expanded = true; break
            }
            if head.spelling == "\\expandafter" {
                guard let invocation = try stream.pop(work: &work) else { throw ContractError.invalid("Incomplete expandafter") }
                // As in KaTeX, \expandafter at the end of the input defers
                // nothing, and expands nothing after its deferred token.
                guard let deferred = try stream.pop(work: &work) else {
                    guard atInputEnd else { throw ContractError.invalid("Incomplete expandafter") }
                    expanded = true; break
                }
                guard arena[deferred.id] == deferred else { throw TextMacroArgumentError.mismatchedArenaToken(deferred.id) }
                guard let target = stream.peek() else {
                    guard atInputEnd else { throw ContractError.invalid("Incomplete expandafter") }
                    try stream.push([deferred], work: &work); expanded = true; break
                }
                guard arena[target.id] == target else { throw TextMacroArgumentError.mismatchedArenaToken(target.id) }
                try work.charge(.tokens, amount: 3); try work.charge(.depth)
                frames.append(.init(invocation: invocation.id, token: deferred, target: target.id))
                continue
            }
            if ["\\TextOrMath", "\\@firstoftwo", "\\@secondoftwo"].contains(head.spelling) {
                guard let invocation = try stream.pop(work: &work) else { throw ContractError.invalid("Missing builtin invocation") }
                try work.charge(.expansionSteps); try work.charge(.referenceMaxExpand)
                let first = try TextMacroArgumentScanner.scan(&stream, delimiters: [], work: &work, validatedArena: arena)
                let second = try TextMacroArgumentScanner.scan(&stream, delimiters: [], work: &work, validatedArena: arena)
                let selected = head.spelling == "\\@firstoftwo" || (textMode && head.spelling == "\\TextOrMath") ? 1 : 2
                let ids = selected == 1 ? first.argumentIDs : second.argumentIDs
                for argument in [first, second] {
                    for count in [argument.skippedSpaceIDs.count, argument.argumentIDs.count, argument.removedOuterBraceIDs.count, argument.delimiterIDs.count] { try work.charge(.tokens, amount: count) }
                }
                try work.charge(.tokens, amount: ids.count); try work.charge(.tokens)
                let references = try ids.map { id -> TextMacroTokenReference in
                    guard let token = arena[id] else { throw ContractError.invalid("Missing builtin argument token") }; return token
                }
                lifecycle.append(.builtinChoice(invocationID: invocation.id, first: first, second: second, selected: selected, scope: scopeIDs.last))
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
        guard Int(tokenID) < originalTokens.count else { throw ContractError.invalid("Unknown original token") }
        return try source.span(originalTokens[Int(tokenID)].spellingRange)
    }

    /// Resolve only an exact arena token from this request. This is an internal
    /// location value, not a Codable notation or a backend admission authority.
    func parserLocation(for token: TextMacroTokenReference) throws -> ParserLocation {
        guard let known = arena[token.id], known == token else {
            throw TextMacroArgumentError.mismatchedArenaToken(token.id)
        }
        if Int(token.id) < originalTokens.count { return .authored(try sourceSpan(for: token.id)) }
        guard let origin = generatedOrigins[token.id], let eventIndex = generatedEventIndices[token.id],
              expansionEvents.indices.contains(eventIndex), expansionEvents[eventIndex].invocationID < token.id else {
            throw ContractError.invalid("Missing or invalid generated parser location")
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
              originalTokens.count <= Int.max - 2 * generatedCount,
              originalTokens.count + 2 * generatedCount <= Int.max - definitions.count,
              originalTokens.count + 2 * generatedCount + definitions.count <= Int.max - expansionEvents.count,
              originalTokens.count + 2 * generatedCount + definitions.count + expansionEvents.count <= Int.max - lifecycle.count else {
            throw ContractError.limitExceeded("macro trace records")
        }
        // The sort materializes IDs as well as the generated result records.
        try work.charge(.tokens, amount: originalTokens.count + 2 * generatedCount + definitions.count + expansionEvents.count + lifecycle.count)
        var originals: [TokenTrace.Original] = []
        for reference in references {
            originals.append(.init(id: reference.id, spelling: reference.spelling, span: try sourceSpan(for: reference.id)))
        }
        var generated: [TokenTrace.Generated] = []
        for id in generatedOrigins.keys.sorted() {
            guard let token = arena[id], let origin = generatedOrigins[id],
                  let eventIndex = generatedEventIndices[id], expansionEvents.indices.contains(eventIndex),
                  expansionEvents[eventIndex].invocationID < id else {
                throw ContractError.invalid("Invalid generated macro trace link")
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
            if Int(id) < originalTokens.count {
                try work.charge(.tokens)
                result.append(try sourceSpan(for: id))
                continue
            }
            guard let origin = generatedOrigins[id], let eventIndex = generatedEventIndices[id],
                  expansionEvents.indices.contains(eventIndex) else {
                throw ContractError.invalid("Missing generated macro provenance")
            }
            let event = expansionEvents[eventIndex]
            let links: [UInt32]
            switch origin {
            case .template(let template): links = [event.invocationID, template]
            case .escapedHash(let first, let second): links = [event.invocationID, first, second]
            case .argument(let argument, let marker, let number, _):
                links = [event.invocationID, marker, number, argument]
            }
            guard links.allSatisfy({ $0 < id && arena[$0] != nil }) else {
                throw ContractError.invalid("Cyclic or unknown macro provenance")
            }
            try work.charge(.tokens, amount: links.count)
            pending.append(contentsOf: links.reversed())
        }
        return result
    }
}
