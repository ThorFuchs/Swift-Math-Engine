import RhoeMathModel
import RhoeMathCatalog

extension TeXCompiler: MacroCompiling {
    /// A single real parse with request-local expansion; unsupported syntax rejects.
    public func compileMacro(_ request: MacroCompileRequest) throws -> MacroCompileOutcome {
        let compile = request.compile, source = compile.sources.primary
        func reject(_ code: Diagnostic.Code, _ message: String) -> MacroCompileOutcome {
            .rejected([.init(code: code, severity: .error, backend: .source, sourceProfile: source.profile,
                             spans: [], message: message)])
        }
        guard registry.isW24EverydaySource, registry.identity == compile.registry else {
            return reject(.resourceMismatch, "Macro compiler requires the exact W24 base registry")
        }
        var capturedParser: CompatibilityParser?
        do {
            let parser = try CompatibilityParser(request: compile, registry: registry,
                lexer: .init(bytes: Array(source.text.utf8), tokenBudget: compile.budgets.tokens),
                compilerRevision: request.selection.compilerProducer, fontRecipes: fontRecipes)
            capturedParser = parser
            let structural = request.selection == .sharedV2 || request.selection == .sharedV3 || request.selection == .sharedV4 || request.selection == .sharedV5 || request.selection == .sharedV6 || request.selection == .sharedV7 || request.selection == .sharedV8 || (request.selection == .sharedV9 || (request.selection == .sharedV10 || (request.selection == .sharedV11 || (request.selection == .sharedV12 || (request.selection == .sharedV13 || (request.selection == .sharedV14 || request.selection == .sharedV15))))))
            let shared = request.selection == .sharedV1 || structural
            let builtins = request.selection == .builtinsV1 || shared
            let expandedDefinitions = request.selection == .definitionsV2 || builtins
            let definitions = request.selection == .definitionsV1 || expandedDefinitions
            let result = try parser.runMacroPilot(scriptsEnabled: request.selection != .symbolsV1, structuresEnabled: request.selection == .structuresV1 || request.selection == .structuresV2 || definitions, extendedStructuresEnabled: request.selection == .structuresV2 || definitions, definitionsEnabled: definitions, expandedDefinitionsEnabled: expandedDefinitions, builtinControlsEnabled: builtins, bracePilotEnabled: shared, accentPilotEnabled: structural, operatorPilotEnabled: structural, fencePilotEnabled: structural, matrixPilotEnabled: structural, limitControlsEnabled: request.selection == .sharedV3 || request.selection == .sharedV4 || request.selection == .sharedV5 || request.selection == .sharedV6 || request.selection == .sharedV7 || request.selection == .sharedV8 || (request.selection == .sharedV9 || (request.selection == .sharedV10 || (request.selection == .sharedV11 || (request.selection == .sharedV12 || (request.selection == .sharedV13 || (request.selection == .sharedV14 || request.selection == .sharedV15)))))), expandedStructuralEnabled: request.selection == .sharedV3 || request.selection == .sharedV4 || request.selection == .sharedV5 || request.selection == .sharedV6 || request.selection == .sharedV7 || request.selection == .sharedV8 || (request.selection == .sharedV9 || (request.selection == .sharedV10 || (request.selection == .sharedV11 || (request.selection == .sharedV12 || (request.selection == .sharedV13 || (request.selection == .sharedV14 || request.selection == .sharedV15)))))), centeredDotsPilotEnabled: shared, authoredTextPilotEnabled: shared)
            let input = try parser.macroResultCursor()
            let trace = try parser.inspectMacroResult(result, input: input)
            let old = result.draft
            let draft = NotationDraft(sources: old.sources, registry: old.registry, mode: old.mode,
                producer: .compatibilityCompiler(revision: request.selection.compilerProducer),
                root: old.root, nodes: old.nodes, atomContractRevision: old.atomContractRevision)
            return .compiled(try AuthenticatedMacroCompilation(request: request, draft: draft, trace: trace))
        } catch let failure as CallerDefinitionFailure {
            return .rejected([.init(code: failure.code, severity: .error, backend: .source, sourceProfile: source.profile,
                spans: [failure.span], message: failure.message)])
        } catch let failure as TeXFailure {
            return .rejected([.init(code: failure.code, severity: .error, backend: .source,
                sourceProfile: source.profile, spans: [.init(source: source.key, start: failure.range.lowerBound, end: failure.range.upperBound)], message: failure.message)])
        } catch let failure as TextMacroWorkBudget.Failure {
            let spans = capturedParser?.activeMacroCursor?.failedExpansionSpans ?? []
            return .rejected([.init(code: .resourceExhausted, severity: .error, backend: .source, sourceProfile: source.profile,
                spans: spans, message: "Macro work budget exhausted: " + failure.dimension.rawValue)])
        } catch ContractError.limitExceeded(let budget) {
            let spans = capturedParser?.activeMacroCursor?.failedExpansionSpans ?? []
            return .rejected([.init(code: .resourceExhausted, severity: .error, backend: .source, sourceProfile: source.profile,
                spans: spans, message: "Macro/source budget exhausted: " + budget)])
        } catch ContractError.invalid(let message) {
            let spans = capturedParser?.activeMacroCursor?.failedExpansionSpans ?? []
            return .rejected([.init(code: .invalidNotation, severity: .error, backend: .source, sourceProfile: source.profile,
                spans: spans, message: message)])
        } catch {
            let spans = capturedParser?.activeMacroCursor?.failedExpansionSpans ?? []
            return .rejected([.init(code: .unsupportedFeature, severity: .error, backend: .source, sourceProfile: source.profile,
                spans: spans, message: "Macro source rejected: \(error)")])
        }
    }
}

extension CompatibilityParser {
    func macroResultCursor() throws -> TextMacroParserCursor {
        guard let input = activeMacroCursor else { throw ContractError.invalid("No live macro parse") }
        return input
    }
    /// Copy only actual records from the completed owned trace. Copies are data, not authority.
    func inspectMacroResult(_ result: MacroPilotInspection, input: TextMacroParserCursor) throws -> MacroTraceInspection {
        guard activeMacroCursor === input else { throw ContractError.invalid("Foreign macro result") }
        try input.verifyCompletedTrace(result.trace)
        let t = result.trace
        for count in [t.originals.count, t.generated.count, t.definitions.count, t.events.count, t.lifecycle.count] {
            try input.chargeRetainedSpans(count)
        }
        func argument(_ a: TextMacroScannedArgument) -> MacroTraceInspection.Argument {
            .init(skippedSpaceIDs: a.skippedSpaceIDs, tokenIDs: a.argumentIDs, braceIDs: a.removedOuterBraceIDs, delimiterIDs: a.delimiterIDs)
        }
        let originals = t.originals.map { MacroTraceInspection.Original(id: $0.id, spelling: $0.spelling, span: $0.span) }
        let generated = t.generated.map { token -> MacroTraceInspection.Generated in
            let origin: MacroTraceInspection.GeneratedOrigin
            switch token.origin {
            case .capturedToken(let invocation, let source, let contributors): origin = .capturedToken(invocationID: invocation, sourceID: source, contributors: contributors)
            case .template(let id): origin = .template(tokenID: id)
            case .escapedHash(let first, let second): origin = .escapedHash(firstID: first, secondID: second)
            case .argument(let id, let marker, let number, let parameter): origin = .argument(tokenID: id, markerID: marker, numberID: number, parameter: parameter)
            }
            return .init(id: token.id, spelling: token.spelling, eventIndex: token.eventIndex, origin: origin)
        }
        let definitions = t.definitions.map { item -> MacroTraceInspection.Definition in
            let d = item.scanned
            return .init(primitiveID: item.primitiveTokenID, nameID: d.nameID, markerIDs: d.parameterMarkerIDs,
                numberIDs: d.parameterNumberIDs, delimiters: d.delimiters, body: argument(d.body),
                terminalHashID: d.terminalHashID, insertedBraceID: d.terminalInsertedBraceID,
                declaredArity: d.declaredArity, declarationName: d.declarationName.map(argument),
                arityTokenIDs: d.declaredArity == nil ? nil : d.arityTokenIDs,
                unexpandedBody: d.unexpandedBody.map(argument))
        }
        let macroGenerated = generated.filter { if case .capturedToken = $0.origin { false } else { true } }
        var index = 0
        var expansions: [MacroTraceInspection.Expansion] = []
        for event in t.events {
            let end = index + event.output.count
            guard end <= macroGenerated.count else { throw ContractError.invalid("Missing macro expansion products") }
            try input.chargeRetainedSpans(event.arguments.count + event.output.count)
            expansions.append(.init(invocationID: event.invocationID, definitionID: event.definitionID,
                prefixIDs: event.prefixDelimiterIDs, arguments: event.arguments.map(argument), outputIDs: macroGenerated[index..<end].map(\.id)))
            index = end
        }
        guard index == macroGenerated.count else { throw ContractError.invalid("Unowned macro expansion products") }
        let events = t.lifecycle.map { event -> MacroTraceInspection.Event in
            switch event {
            case .enterScope(let id, let parent, let opening): .enterScope(id: id, parent: parent, openingID: opening)
            case .leaveScope(let id, let closing): .leaveScope(id: id, closingID: closing)
            case .definition(let id, let primitive, let scope, let global): .definition(id: id, primitiveID: primitive, scope: scope, global: global)
            case .ignoredProvide(let primitive, let nameID, let declaration, let arity, let body, let scope):
                .ignoredProvide(primitiveID: primitive, nameID: nameID,
                    declaration: argument(declaration), arityTokenIDs: arity, body: argument(body), scope: scope)
            case .aliasAssignment(let command, let prefix, let target, let source, let middle, let syntax, let definition, let scope, let global):
                .aliasAssignment(commandID: command, prefixID: prefix, targetID: target, sourceID: source, middleID: middle, syntaxIDs: syntax, definitionID: definition, scope: scope, global: global)
            case .tokenAliasAssignment(let command, let prefix, let target, let source, let captured, let middle, let syntax, let builtin, let scope, let global):
                .tokenAliasAssignment(commandID: command, prefixID: prefix, targetID: target, sourceID: source, capturedID: captured, middleID: middle, syntaxIDs: syntax, selectedBuiltin: builtin, scope: scope, global: global)
            case .tokenAliasExpansion(let invocation, let output, let source, let contributors, let builtin, let scope):
                .tokenAliasExpansion(invocationID: invocation, outputID: output, sourceID: source, contributors: contributors, selectedBuiltin: builtin, scope: scope)
            case .standaloneSuppression(let node, let body, let controls, let scope):
                .standaloneSuppression(node: node, body: body, controlIDs: controls, scope: scope)
            case .currentColor(let command, let arguments, let scope): .currentColor(commandID: command, argumentIDs: arguments, scope: scope)
            case .expansion(let index, let invocation, let scope): .expansion(index: index, invocationID: invocation, scope: scope)
            case .noExpand(let primitive, let target, let scope): .noExpand(primitiveID: primitive, targetID: target, scope: scope)
            case .builtinChoice(let invocation, let first, let second, let selected, let scope): .builtinChoice(invocationID: invocation, first: argument(first), second: argument(second), selected: selected, scope: scope)
            case .builtinChoiceText(let invocation, let first, let second, let selected, let scope): .builtinChoiceText(invocationID: invocation, first: argument(first), second: argument(second), selected: selected, scope: scope)
            case .expandAfter(let invocation, let deferred, let target, let scope): .expandAfter(invocationID: invocation, deferredID: deferred, targetID: target, scope: scope)
            case .symbol(let node, let token, let scope): .symbol(node: node, tokenID: token, scope: scope)
            case .directOperator(let node, let token, let scope): .directOperator(node: node, tokenID: token, scope: scope)
            case .namedOperator(let node, let command, let star, let scope): .namedOperator(node: node, commandID: command, starID: star, scope: scope)
            case .compoundOperator(let node, let token, let scope): .compoundOperator(node: node, tokenID: token, scope: scope)
            case .stackedAttachment(let node, let command, let scope): .stackedAttachment(node: node, commandID: command, scope: scope)
            case .stretchArrow(let node, let command, let scope): .stretchArrow(node: node, commandID: command, scope: scope)
            case .directSpace(let node, let token, let scope): .directSpace(node: node, tokenID: token, scope: scope)
            case .directRelation(let node, let token, let scope): .directRelation(node: node, tokenID: token, scope: scope)
            case .limitControl(let node, let token, let scope): .limitControl(node: node, tokenID: token, scope: scope)
            case .delimiter(let node, let command, let delimiter, let scope): .delimiter(node: node, commandID: command, delimiterID: delimiter, scope: scope)
            case .groupedDelimiter(let node, let command, let opening, let delimiter, let closing, let scope): .groupedDelimiter(node: node, commandID: command, openingID: opening, delimiterID: delimiter, closingID: closing, scope: scope)
            case .fence(let node, let left, let right, let scope): .fence(node: node, left: left, right: right, scope: scope)
            case .matrix(let node, let begin, let end, let beginName, let endName, let separators, let scope): .matrix(node: node, beginID: begin, endID: end, beginNameIDs: beginName, endNameIDs: endName, separatorIDs: separators, scope: scope)
            case .substack(let node, let command, let arguments, let separators, let scope): .substack(node: node, commandID: command, argumentIDs: arguments, separatorIDs: separators, scope: scope)
            case .matrixFence(let node, let table, let scope): .matrixFence(node: node, table: table, scope: scope)
            case .arrayPreamble(let node, let tokens, let scope): .arrayPreamble(node: node, tokenIDs: tokens, scope: scope)
            case .tableOptions(let node, let tokens, let scope): .tableOptions(node: node, tokenIDs: tokens, scope: scope)
            case .tableRules(let node, let tokens, let boundaries, let scope): .tableRules(node: node, tokenIDs: tokens, boundaries: boundaries, scope: scope)
            case .tableDistance(let node, let row, let tokens, let scope): .tableDistance(node: node, row: row, tokenIDs: tokens, scope: scope)
            case .tableNamespace(let begin, let scope): .tableNamespace(beginID: begin, scope: scope)
            case .tableStretch(let begin, let definition, let tokens, let scope): .tableStretch(beginID: begin, definitionID: definition, tokenIDs: tokens, scope: scope)
            case .scripts(let node, let lower, let upper, let scope): .scripts(node: node, lowerMarkerID: lower, upperMarkerID: upper, scope: scope)
            case .structure(let node, let command, let scope): .structure(node: node, commandID: command, scope: scope)
            case .decoration(let node, let command, let scope): .decoration(node: node, commandID: command, scope: scope)
            case .centeredDots(let node, let invocation, let future, let scope): .centeredDots(node: node, invocationID: invocation, futureID: future, scope: scope)
            case .textMathTransition(let node, let opening, let closing, let scope): .textMathTransition(node: node, openingID: opening, closingID: closing, scope: scope)
            case .textLeaf(let node, let token, let scope): .textLeaf(node: node, tokenID: token, scope: scope)
            case .textScope(let node, let command, let opening, let closing, let scope): .textScope(node: node, commandID: command, openingID: opening, closingID: closing, scope: scope)
            }
        }
        let transient = builder.nodes.filter { macroTransientNodes.contains($0.id) }
        let arguments = macroFractionDelimiterRoots.keys.sorted { $0.rawValue < $1.rawValue }.flatMap { owner in
            zip(macroFractionDelimiterRoots[owner] ?? [], [FractionArgumentRole.leftDelimiter, .rightDelimiter]).map {
                MacroTraceInspection.TransientArgument(owner: owner, root: $0.0, role: $0.1)
            }
        }
        try input.chargeRetainedSpans(transient.count + arguments.count)
        return .init(originals: originals, generated: generated, definitions: definitions, expansions: expansions, events: events,
                     transientNodes: transient.isEmpty ? nil : transient, transientArguments: arguments.isEmpty ? nil : arguments)
    }
}
