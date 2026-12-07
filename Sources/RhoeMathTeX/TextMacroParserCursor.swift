import RhoeMathModel

/// Request-local, lazy input for the existing parser. This cursor is not an
/// admitted compiler selection: parser frames still have to adopt its locations
/// before it can construct notation or confer backend authority.
final class TextMacroParserCursor {
    struct Token {
        fileprivate let reference: TextMacroTokenReference
        let location: TextMacroFrontendState.ParserLocation
        var spelling: String { reference.spelling }
        var id: UInt32 { reference.id }
    }

    private let state: TextMacroFrontendState
    var failedExpansionSpans: [SourceSpan] { state.failedExpansionSpans }
    private let builtinControls: Bool
    private let textBuiltinControls: Bool
    private var stream = TextMacroTokenStream()
    private var cached: Token?
    private var lastConsumed: TextMacroTokenReference?
    private var delimiterCommand: UInt32?
    private var groupedDelimiterOpening: UInt32?
    private var groupedDelimiterToken: UInt32?
    private var argumentOrigins: [ArgumentOrigin] = []
    private var captureScannedArgument = false
    private var capturedArgumentIDs: [UInt32]?
    private var capturedArgumentLocations: [TextMacroFrontendState.ParserLocation]?
    private var failed = false

    init(state: TextMacroFrontendState, builtinControls: Bool = false, textBuiltinControls: Bool = false) throws {
        self.state = state; self.builtinControls = builtinControls; self.textBuiltinControls = textBuiltinControls
        try state.push(state.references, onto: &stream)
    }

    /// Expand only the head the parser actually asks for. Cache its resolved
    /// origin so repeated lookahead neither expands nor charges it again.
    func peek() throws -> Token? {
        try requireUsable()
        if let cached { return cached }
        do {
            guard let reference = try state.expandedHead(in: &stream, builtinControls: builtinControls) else { return nil }
            let token = Token(reference: reference, location: try state.parserLocation(for: reference))
            cached = token
            return token
        } catch { failed = true; throw error }
    }
    /// The current selection also expands shared builtins with text-mode
    /// semantics; earlier selections retain their original text boundary.
    func peekText() throws -> Token? {
        try requireUsable()
        if let cached { return cached }
        do {
            guard let reference = try state.expandedHead(in: &stream, builtinControls: textBuiltinControls, textMode: textBuiltinControls) else { return nil }
            let token = Token(reference: reference, location: try state.parserLocation(for: reference))
            cached = token
            return token
        } catch { failed = true; throw error }
    }

    /// Only the exact previously observed arena token may be delivered.
    func consume() throws -> Token? {
        try requireUsable()
        guard let token = try peek() else { return nil }
        do {
            guard let consumed = try state.pop(from: &stream), consumed == token.reference else {
                throw ContractError.invalid("Macro parser cursor changed after lookahead")
            }
            cached = nil
            lastConsumed = consumed
            return token
        } catch { failed = true; throw error }
    }

    /// The parser calls this only when the actual current token is a definition
    /// primitive. Definitions in future input must not run during lookahead.
    func executeDefinition(expandedControls: Bool = false, textMode: Bool = false) throws {
        try requireUsable()
        do {
            guard let current = try peek(), ["\\def", "\\gdef", "\\edef", "\\xdef", "\\newcommand", "\\renewcommand", "\\providecommand"].contains(current.spelling) else {
                throw ContractError.invalid("Macro parser cursor expected a definition primitive")
            }
            guard let consumed = try consume() else { throw ContractError.invalid("Missing definition primitive") }
            try state.define(command: consumed.reference, input: &stream, expandedControls: expandedControls, builtinControls: builtinControls, textMode: textMode, recordIgnored: textBuiltinControls)
            lastConsumed = nil
        } catch { failed = true; throw error }
    }

    func executeAliasAssignment() throws {
        try requireUsable()
        do {
            guard textBuiltinControls, let first = try consume() else { throw ContractError.invalid("Alias assignment is not selected") }
            let prefix: Token?
            let command: Token
            var prefixSpaces: [UInt32] = []
            if first.spelling == "\\global" {
                prefix = first
                while stream.peek()?.spelling == " " {
                    guard let space = try state.pop(from: &stream) else { throw ContractError.invalid("Missing global prefix space") }
                    prefixSpaces.append(space.id)
                }
                guard let actual = try state.pop(from: &stream) else { throw ContractError.invalid("Missing global assignment") }
                command = Token(reference: actual, location: try state.parserLocation(for: actual))
            } else { prefix = nil; command = first }
            try state.assignAlias(command: command.reference, prefix: prefix?.reference, prefixSpaces: prefixSpaces, input: &stream)
            lastConsumed = nil
        } catch { failed = true; throw error }
    }

    struct ArgumentOrigin {
        let skippedSpaces: [TextMacroFrontendState.ParserLocation]
        let outerBraces: [TextMacroFrontendState.ParserLocation]
        let braceTokenIDs: [UInt32]
        let bracketTokenIDs: [UInt32]
        let bracketLocations: [TextMacroFrontendState.ParserLocation]
        let singleLocation: TextMacroFrontendState.ParserLocation?
        let singleTokenID: UInt32?
        let tokenCount: Int
    }

    /// Scan without expanding and bound subsequent lazy input to this argument.
    /// Its braces are actual locations, never a synthetic byte range.
    func openArgument() throws -> ArgumentOrigin {
        try requireUsable()
        do {
            guard cached == nil else { throw ContractError.invalid("Macro argument scan after expanded lookahead") }
            lastConsumed = nil
            let argument = try state.scanParserArgument(from: &stream)
            if captureScannedArgument {
                let braces = argument.scan.removedOuterBraceIDs
                let ids = (braces.count == 2 ? [braces[0]] : []) + argument.scan.argumentIDs + (braces.count == 2 ? [braces[1]] : [])
                try state.chargeRetainedParserSpans(ids.count)
                capturedArgumentIDs = ids
                capturedArgumentLocations = try state.parserLocations(for: ids)
            }
            try state.chargeRetainedParserSpans(argument.scan.removedOuterBraceIDs.count)
            let single = argument.scan.removedOuterBraceIDs.isEmpty ? Array(argument.scan.argumentIDs.prefix(1)) : []
            let origin = ArgumentOrigin(skippedSpaces: try state.parserLocations(for: argument.scan.skippedSpaceIDs),
                                        outerBraces: try state.parserLocations(for: argument.scan.removedOuterBraceIDs),
                                        braceTokenIDs: argument.scan.removedOuterBraceIDs,
                                        bracketTokenIDs: [], bracketLocations: [],
                                        singleLocation: try state.parserLocations(for: single).first, singleTokenID: single.first, tokenCount: argument.references.count)
            try state.chargeRetainedParserSpans(1) // retained argument-origin record
            try state.pushParserBoundary(onto: &stream)
            try state.push(argument.references, onto: &stream)
            argumentOrigins.append(origin)
            return origin
        } catch { failed = true; throw error }
    }

    /// Captures original argument tokens without expanding them; a row tag is
    /// evaluated only after its cell group has closed, as in the pinned parser.
    final class DeferredArgument {
        fileprivate let origin: ArgumentOrigin
        fileprivate let references: [TextMacroTokenReference]
        fileprivate var opened = false
        fileprivate init(origin: ArgumentOrigin, references: [TextMacroTokenReference]) {
            self.origin = origin; self.references = references
        }
    }
    func scanDeferredArgument() throws -> DeferredArgument {
        try requireUsable()
        do {
            guard cached == nil else { throw ContractError.invalid("Deferred scan after lookahead") }
            lastConsumed = nil
            let argument = try state.scanParserArgument(from: &stream)
            try state.chargeRetainedParserSpans(argument.scan.removedOuterBraceIDs.count + 1)
            let single = argument.scan.removedOuterBraceIDs.isEmpty ? Array(argument.scan.argumentIDs.prefix(1)) : []
            let origin = ArgumentOrigin(skippedSpaces: try state.parserLocations(for: argument.scan.skippedSpaceIDs),
                outerBraces: try state.parserLocations(for: argument.scan.removedOuterBraceIDs),
                braceTokenIDs: argument.scan.removedOuterBraceIDs, bracketTokenIDs: [], bracketLocations: [],
                singleLocation: try state.parserLocations(for: single).first, singleTokenID: single.first,
                tokenCount: argument.references.count)
            return DeferredArgument(origin: origin, references: argument.references)
        } catch { failed = true; throw error }
    }
    func openDeferredArgument(_ deferred: DeferredArgument) throws -> ArgumentOrigin {
        try requireUsable()
        do {
            guard cached == nil, !deferred.opened else { throw ContractError.invalid("Invalid deferred argument ownership") }
            deferred.opened = true
            try state.pushParserBoundary(onto: &stream)
            try state.push(deferred.references, onto: &stream)
            argumentOrigins.append(deferred.origin)
            return deferred.origin
        } catch { failed = true; throw error }
    }

    /// Inspect the raw stream without expanding a macro argument first.
    func peekRaw() throws -> Token? {
        try requireUsable()
        do {
            guard cached == nil else { throw ContractError.invalid("Raw inspection after expanded lookahead") }
            guard let reference = stream.peek() else { return nil }
            return Token(reference: reference, location: try state.parserLocation(for: reference))
        } catch { failed = true; throw error }
    }
    func consumeRawSpace() throws {
        try requireUsable()
        do {
            guard cached == nil, let reference = stream.peek(), reference.spelling == " ",
                  let consumed = try state.pop(from: &stream), consumed == reference else {
                throw ContractError.invalid("Expected raw space")
            }
            lastConsumed = nil
        } catch { failed = true; throw error }
    }
    /// Existing observed brace lookahead and raw scanned arguments share one path.
    func openScannedArgument() throws -> ArgumentOrigin {
        if let token = cached {
            if token.spelling == "{" { return try openPeekedGroup() }
            // The cached expanded token is still the actual stream head.
            // Scanning it as one argument must not expand it a second time.
            cached = nil
        }
        return try openArgument()
    }
    /// Capture the exact raw tokens of one argument while its original live
    /// stream is opened. Expansion remains owned by the normal parser.
    func openTrackedMathArgument() throws -> (ArgumentOrigin, [UInt32], [TextMacroFrontendState.ParserLocation]) {
        guard !captureScannedArgument else { throw ContractError.invalid("Nested argument capture") }
        captureScannedArgument = true; capturedArgumentIDs = nil; capturedArgumentLocations = nil
        defer { captureScannedArgument = false; capturedArgumentIDs = nil; capturedArgumentLocations = nil }
        let origin = try openScannedArgument()
        guard let ids = capturedArgumentIDs, let locations = capturedArgumentLocations,
              !ids.isEmpty, ids.count == locations.count else { throw ContractError.invalid("Missing scanned math argument") }
        return (origin, ids, locations)
    }
    var hasCachedLookahead: Bool { cached != nil }
    /// A table may inspect its first already-expanded token before entering its cell scope.
    /// Preserve the same stream token while dropping only its cached location.
    func releaseLookaheadForScope() throws {
        try requireUsable()
        guard let token = cached, stream.peek() == token.reference else { throw ContractError.invalid("Missing table lookahead") }
        cached = nil
    }
    func openOptionalArgument() throws -> ArgumentOrigin {
        try requireUsable()
        do {
            guard cached == nil else { throw ContractError.invalid("Optional scan after expanded lookahead") }
            lastConsumed = nil
            let argument = try state.scanParserOptionalArgument(from: &stream)
            let bracketIDs = [argument.opening, argument.scan.delimiterIDs[0]]
            let origin = ArgumentOrigin(skippedSpaces: [],
                outerBraces: try state.parserLocations(for: argument.scan.removedOuterBraceIDs),
                braceTokenIDs: argument.scan.removedOuterBraceIDs,
                bracketTokenIDs: bracketIDs, bracketLocations: try state.parserLocations(for: bracketIDs),
                singleLocation: nil, singleTokenID: nil, tokenCount: argument.references.count)
            try state.chargeRetainedParserSpans(1)
            try state.pushParserBoundary(onto: &stream)
            try state.push(argument.references, onto: &stream)
            argumentOrigins.append(origin)
            return origin
        } catch { failed = true; throw error }
    }
    /// A parser group has already inspected its opening brace. The cached
    /// reference is still the stream head, so scan that same actual token.
    func openPeekedGroup() throws -> ArgumentOrigin {
        try requireUsable()
        do {
            guard let token = cached, token.spelling.utf8.elementsEqual("{".utf8) else {
                throw ContractError.invalid("Macro group requires its observed opening brace")
            }
            cached = nil
            return try openArgument()
        } catch { failed = true; throw error }
    }
    var currentArgumentOrigin: ArgumentOrigin? { argumentOrigins.last }
    var argumentDepth: Int { argumentOrigins.count }

    /// An argument end is distinct from end-of-source. Closing early is an
    /// error; an expansion cannot scan through the boundary into its tail.
    var isAtArgumentEnd: Bool { stream.isAtBoundary && cached == nil }
    func closeArgument() throws {
        try requireUsable()
        do {
            guard cached == nil, stream.isAtBoundary else {
                throw ContractError.invalid("Macro argument still has unread input")
            }
            guard !argumentOrigins.isEmpty else { throw ContractError.invalid("Missing macro argument origin") }
            try state.closeParserBoundary(in: &stream)
            argumentOrigins.removeLast()
        } catch { failed = true; throw error }
    }

    /// Internal pilot inspection only; this is not a document or backend authority.
    func completedTrace() throws -> TextMacroFrontendState.TokenTrace {
        try requireUsable()
        do {
            guard cached == nil, stream.isEmpty, argumentOrigins.isEmpty, state.work.liveDepth == 0 else {
                throw ContractError.invalid("Macro input or scope did not finish")
            }
            return try state.tokenTrace()
        } catch { failed = true; throw error }
    }
    /// Compare a non-Codable trace to this completed request's actual arena
    /// and computation. A decoded or foreign trace cannot become authority.
    func verifyCompletedTrace(_ trace: TextMacroFrontendState.TokenTrace) throws {
        try requireUsable()
        do {
            guard cached == nil, stream.isEmpty, argumentOrigins.isEmpty, state.work.liveDepth == 0 else {
                throw ContractError.invalid("Cannot verify an unfinished macro cursor")
            }
            guard try state.tokenTrace() == trace else { throw ContractError.invalid("Macro trace does not match its request") }
        } catch { failed = true; throw error }
    }
    /// Bind only the most recently delivered token, from this cursor, to a
    /// node produced immediately by the parser's shared symbol lowering.
    func bindConsumedSymbol(node: NodeID, tokenID: UInt32) throws {
        try requireUsable()
        do {
            guard let token = lastConsumed, token.id == tokenID else {
                throw ContractError.invalid("Macro node does not match the most recently consumed token")
            }
            try state.recordConsumedSymbol(node: node, token: token)
            lastConsumed = nil
        } catch { failed = true; throw error }
    }
    func bindStandaloneSuppression(node: NodeID, body: NodeID, controlIDs: [UInt32]) throws {
        try requireUsable()
        do { try state.recordStandaloneSuppression(node: node, body: body, controlIDs: controlIDs) }
        catch { failed = true; throw error }
    }
    func bindDirectOperator(node: NodeID, tokenID: UInt32) throws {
        try requireUsable()
        do {
            guard let token = lastConsumed, token.id == tokenID else {
                throw ContractError.invalid("Macro operator does not match the most recently consumed token")
            }
            try state.recordDirectOperator(node: node, token: token)
            lastConsumed = nil
        } catch { failed = true; throw error }
    }
    func bindCompoundOperator(node: NodeID, tokenID: UInt32) throws {
        try requireUsable()
        do {
            guard let token = lastConsumed, token.id == tokenID else {
                throw ContractError.invalid("Compound operator is not the consumed token")
            }
            try state.recordCompoundOperator(node: node, token: token)
            lastConsumed = nil
        } catch { failed = true; throw error }
    }
    func bindStretchArrow(node: NodeID, commandID: UInt32) throws {
        try requireUsable()
        do { try state.recordStretchArrow(node: node, commandID: commandID) }
        catch { failed = true; throw error }
    }
    func bindStackedAttachment(node: NodeID, commandID: UInt32) throws {
        try requireUsable()
        do { try state.recordStackedAttachment(node: node, commandID: commandID) }
        catch { failed = true; throw error }
    }
    func bindNamedOperator(node: NodeID, commandID: UInt32, starID: UInt32?) throws {
        try requireUsable()
        do { try state.recordNamedOperator(node: node, commandID: commandID, starID: starID) }
        catch { failed = true; throw error }
    }
    func bindDirectSpace(node: NodeID, tokenID: UInt32) throws {
        try requireUsable()
        do {
            guard let token = lastConsumed, token.id == tokenID else {
                throw ContractError.invalid("Macro spacing does not match the most recently consumed token")
            }
            try state.recordDirectSpace(node: node, token: token)
            lastConsumed = nil
        } catch { failed = true; throw error }
    }
    func bindDirectRelation(node: NodeID, tokenID: UInt32) throws {
        try requireUsable()
        do {
            guard let token = lastConsumed, token.id == tokenID else {
                throw ContractError.invalid("Macro relation does not match the most recently consumed token")
            }
            try state.recordDirectRelation(node: node, token: token)
            lastConsumed = nil
        } catch { failed = true; throw error }
    }
    func bindLimitControl(node: NodeID, tokenID: UInt32) throws {
        try requireUsable()
        do {
            guard let token = lastConsumed, token.id == tokenID else { throw ContractError.invalid("Limit control was not consumed") }
            try state.recordLimitControl(node: node, token: token); lastConsumed = nil
        } catch { failed = true; throw error }
    }
    func beginDelimiter(commandID: UInt32) throws {
        try requireUsable()
        guard delimiterCommand == nil, let token = lastConsumed, token.id == commandID,
              (["\\left", "\\middle", "\\right"].contains(token.spelling) || OperatorDelimiterContract.fixedCommand(token.spelling) != nil) else {
            throw ContractError.invalid("Delimiter command was not the most recently consumed token")
        }
        delimiterCommand = commandID
    }
    func bindDelimiter(node: NodeID, tokenID: UInt32) throws {
        try requireUsable()
        do {
            guard let commandID = delimiterCommand, let token = lastConsumed, token.id == tokenID else {
                throw ContractError.invalid("Delimiter argument was not the most recently consumed token")
            }
            try state.recordDelimiter(node: node, commandID: commandID, token: token)
            delimiterCommand = nil; lastConsumed = nil
        } catch { failed = true; throw error }
    }
    func bindGroupedDelimiter(node: NodeID, openingID: UInt32, delimiterID: UInt32, closingID: UInt32) throws {
        try requireUsable()
        do {
            guard let commandID = delimiterCommand, groupedDelimiterOpening == openingID,
                  groupedDelimiterToken == delimiterID, lastConsumed?.id == closingID else {
                throw ContractError.invalid("Grouped delimiter closer was not consumed")
            }
            try state.recordGroupedDelimiter(node: node, commandID: commandID, openingID: openingID,
                                             delimiterID: delimiterID, closingID: closingID)
            delimiterCommand = nil; groupedDelimiterOpening = nil; groupedDelimiterToken = nil; lastConsumed = nil
        } catch { failed = true; throw error }
    }
    func beginGroupedDelimiter(openingID: UInt32) throws {
        try requireUsable()
        guard delimiterCommand != nil, groupedDelimiterOpening == nil,
              lastConsumed?.id == openingID, lastConsumed?.spelling == "{" else {
            throw ContractError.invalid("Grouped delimiter opening was not consumed")
        }
        groupedDelimiterOpening = openingID
    }
    func noteGroupedDelimiter(tokenID: UInt32) throws {
        try requireUsable()
        guard groupedDelimiterOpening != nil, groupedDelimiterToken == nil, lastConsumed?.id == tokenID else {
            throw ContractError.invalid("Grouped delimiter argument was not consumed")
        }
        groupedDelimiterToken = tokenID
    }
    func bindFence(node: NodeID, left: NodeID, right: NodeID) throws {
        try requireUsable()
        do { try state.recordFence(node: node, left: left, right: right) }
        catch { failed = true; throw error }
    }
    func bindMatrix(node: NodeID, beginID: UInt32, endID: UInt32, beginNameIDs: [UInt32], endNameIDs: [UInt32], separatorIDs: [UInt32]) throws {
        try requireUsable()
        do { try state.recordMatrix(node: node, beginID: beginID, endID: endID, beginNameIDs: beginNameIDs, endNameIDs: endNameIDs, separatorIDs: separatorIDs) }
        catch { failed = true; throw error }
    }
    func readTableStretch(beginID: UInt32) throws -> TextMacroFrontendState.StretchRead? {
        try requireUsable()
        do { return try state.readTableStretch(beginID: beginID) }
        catch { failed = true; throw error }
    }
    func bindSubstack(node: NodeID, commandID: UInt32, argumentIDs: [UInt32], separatorIDs: [UInt32]) throws {
        try requireUsable()
        do { try state.recordSubstack(node: node, commandID: commandID, argumentIDs: argumentIDs, separatorIDs: separatorIDs) }
        catch { failed = true; throw error }
    }
    func bindMatrixFence(node: NodeID, table: NodeID) throws {
        try requireUsable()
        do { try state.recordMatrixFence(node: node, table: table) }
        catch { failed = true; throw error }
    }
    func bindArrayPreamble(node: NodeID, tokenIDs: [UInt32]) throws {
        try requireUsable()
        do { try state.recordArrayPreamble(node: node, tokenIDs: tokenIDs) }
        catch { failed = true; throw error }
    }
    func setCurrentColor(commandID: UInt32, argumentIDs: [UInt32], specification: String, color: DisplayColor) throws {
        try requireUsable()
        do { try state.setCurrentColor(commandID: commandID, argumentIDs: argumentIDs, specification: specification, color: color) }
        catch { failed = true; throw error }
    }
    func currentColorForRightDelimiter() throws -> PresentationIntent? {
        try requireUsable()
        do { return try state.currentColorForRightDelimiter() }
        catch { failed = true; throw error }
    }
    func installTableNamespace(beginID: UInt32) throws {
        try requireUsable()
        do { try state.installTableNamespace(beginID: beginID) }
        catch { failed = true; throw error }
    }
    func bindTableDistance(node: NodeID, row: Int, tokenIDs: [UInt32]) throws {
        try requireUsable()
        do { try state.recordTableDistance(node: node, row: row, tokenIDs: tokenIDs) }
        catch { failed = true; throw error }
    }
    func bindTableRules(node: NodeID, tokenIDs: [UInt32], boundaries: [Int]) throws {
        try requireUsable()
        do { try state.recordTableRules(node: node, tokenIDs: tokenIDs, boundaries: boundaries) }
        catch { failed = true; throw error }
    }
    func bindTableOptions(node: NodeID, tokenIDs: [UInt32]) throws {
        try requireUsable()
        do { try state.recordTableOptions(node: node, tokenIDs: tokenIDs) }
        catch { failed = true; throw error }
    }
    func bindStructure(node: NodeID, commandID: UInt32) throws {
        try requireUsable()
        do { try state.recordStructure(node: node, commandID: commandID) }
        catch { failed = true; throw error }
    }
    func bindDecoration(node: NodeID, commandID: UInt32) throws {
        try requireUsable()
        do { try state.recordDecoration(node: node, commandID: commandID) }
        catch { failed = true; throw error }
    }
    func bindCenteredDots(node: NodeID, invocationID: UInt32, futureID: UInt32?) throws {
        try requireUsable()
        do {
            guard let invocation = lastConsumed, invocation.id == invocationID,
                  stream.peek()?.id == futureID else {
                throw ContractError.invalid("Dots do not match the consumed invocation and actual future token")
            }
            try state.recordCenteredDots(node: node, invocationID: invocationID, futureID: futureID)
            lastConsumed = nil
        }
        catch { failed = true; throw error }
    }
    func chargePinnedDefinitionBytes(_ bytes: Int) throws {
        try requireUsable()
        do { try state.chargePinnedDefinitionBytes(bytes) } catch { failed = true; throw error }
    }
    func hasAuthoredDefinition(_ spelling: String) throws -> Bool {
        try requireUsable()
        return state.hasAuthoredDefinition(spelling)
    }
    func chargePinnedMacroExpansion() throws {
        try requireUsable()
        do { try state.chargePinnedMacroExpansion() }
        catch { failed = true; throw error }
    }
    func bindTextLeaf(node: NodeID, tokenID: UInt32) throws {
        try requireUsable()
        do {
            guard let token = lastConsumed, token.id == tokenID else { throw ContractError.invalid("Text leaf must bind its most recently consumed token") }
            try state.recordTextLeaf(node: node, token: token); lastConsumed = nil
        } catch { failed = true; throw error }
    }
    func bindTextMathTransition(node: NodeID, openingID: UInt32, closingID: UInt32) throws {
        try requireUsable()
        do { try state.recordTextMathTransition(node: node, openingID: openingID, closingID: closingID) }
        catch { failed = true; throw error }
    }
    func bindTextScope(node: NodeID, commandID: UInt32, openingID: UInt32, closingID: UInt32, allowStyled: Bool = false, allowAccent: Bool = false, allowGroup: Bool = false, allowBox: Bool = false) throws {
        try requireUsable()
        do { try state.recordTextScope(node: node, commandID: commandID, openingID: openingID, closingID: closingID, allowStyled: allowStyled, allowAccent: allowAccent, allowGroup: allowGroup, allowBox: allowBox) }
        catch { failed = true; throw error }
    }
    func bindScripts(node: NodeID, lower: UInt32?, upper: UInt32?) throws {
        try requireUsable()
        do { try state.recordScripts(node: node, lower: lower, upper: upper) }
        catch { failed = true; throw error }
    }
    func inspectConsumedToken(id: UInt32) throws -> (spelling: String, location: TextMacroFrontendState.ParserLocation) {
        try requireUsable()
        do {
            guard cached == nil, stream.isEmpty, argumentOrigins.isEmpty, state.work.liveDepth == 0 else {
                throw ContractError.invalid("Cannot inspect an unfinished macro cursor")
            }
            return try state.inspectParserToken(id: id)
        } catch { failed = true; throw error }
    }
    func chargeRetainedSpans(_ count: Int) throws {
        try requireUsable()
        do { try state.chargeRetainedParserSpans(count) }
        catch { failed = true; throw error }
    }
    func chargeFeatureWork() throws {
        try requireUsable()
        do { try state.chargeFeatureWork() }
        catch { failed = true; throw error }
    }

    /// Scope transitions belong to parser frames, after the group delimiter was
    /// consumed. A cached lookahead must never cross a namespace change.
    func enterScope(openingTokenID: UInt32? = nil, bracket: Bool = false) throws { try transitionScope(entering: true, tokenID: openingTokenID, bracket: bracket) }
    func leaveScope(closingTokenID: UInt32? = nil, bracket: Bool = false) throws { try transitionScope(entering: false, tokenID: closingTokenID, bracket: bracket) }
    private func transitionScope(entering: Bool, tokenID: UInt32?, bracket: Bool) throws {
        try requireUsable()
        do {
            guard cached == nil else { throw ContractError.invalid("Macro lookahead crosses a scope transition") }
            lastConsumed = nil
            if entering { try state.enterScope(openingTokenID: tokenID, bracket: bracket) }
            else { try state.leaveScope(closingTokenID: tokenID, bracket: bracket) }
        } catch { failed = true; throw error }
    }
    /// Terminally discard request-local lookahead after a failed external check.
    func invalidate() {
        failed = true
        cached = nil
        lastConsumed = nil
    }

    private func requireUsable() throws {
        guard !failed else { throw ContractError.invalid("Macro parser cursor cannot resume after failure") }
    }
}
