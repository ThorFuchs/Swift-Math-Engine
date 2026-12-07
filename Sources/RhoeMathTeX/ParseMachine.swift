// Explicit request-owned parse continuations. Pinned MIT attribution: TeXLexer.swift.
import RhoeMathModel

/// A frame never owns a parent frame or nested continuation closure. The flat
/// worklist owns suspended frames; discarding it cannot recurse through parents.
protocol TeXParseFrame: AnyObject {
    func step(_ machine: TeXParseMachine) throws
    func unwind(_ machine: TeXParseMachine, error: inout any Error)
}

extension TeXParseFrame {
    func unwind(_ machine: TeXParseMachine, error: inout any Error) {}
}

/// Synchronous trampoline on the original caller. No recursive parse invocation,
/// executor change, source rewrite, rollback/replay or second parser is involved.
final class TeXParseMachine {
    let parser: CompatibilityParser
    private var frames: [any TeXParseFrame] = []
    // Separate heap slots avoid passing the largest metadata payload through
    // every scalar node return (an enum would size all returns for that case).
    private var returnedNode: NodeID?
    private var returnedBody: (body: NodeID, range: Range<Int>)?
    private var returnedMetadata: (node: NotationNode, origin: NotationOrigin)?
    let frameLimit: Int
    private(set) var maximumLiveFrames = 0
    private(set) var transitions = 0

    init(_ parser: CompatibilityParser) {
        self.parser = parser
        // At most eight suspended operation frames per original semantic level,
        // plus fixed root/handler slack. Semantic checks remain at original sites.
        frameLimit = 8 * (min(parser.request.budgets.depth, 128) + 1) + 32
    }

    func push(_ make: @autoclosure () -> any TeXParseFrame) throws {
        guard frames.count < frameLimit else {
            throw parser.failure(.resourceExhausted, "Parser continuation frame bound exhausted")
        }
        frames.append(make())
        maximumLiveFrames = max(maximumLiveFrames, frames.count)
    }

    func descend(_ parent: any TeXParseFrame, _ child: @autoclosure () -> any TeXParseFrame) throws {
        guard frames.count <= frameLimit - 2 else {
            throw parser.failure(.resourceExhausted, "Parser continuation frame bound exhausted")
        }
        try push(parent)
        try push(child())
    }

    func finishNode(_ id: NodeID) { returnedNode = id }
    func finishBody(_ id: NodeID, range: Range<Int>) { returnedBody = (id, range) }
    func finishMetadata(_ node: NotationNode, origin: NotationOrigin) { returnedMetadata = (node, origin) }

    func takeNode() throws -> NodeID {
        guard let id = returnedNode else { throw ContractError.invalid("Missing parse continuation node") }
        returnedNode = nil
        return id
    }

    func takeBody() throws -> (body: NodeID, range: Range<Int>) {
        guard let value = returnedBody else { throw ContractError.invalid("Missing parse continuation body") }
        returnedBody = nil
        return value
    }

    func takeMetadata() throws -> (node: NotationNode, origin: NotationOrigin) {
        guard let value = returnedMetadata else { throw ContractError.invalid("Missing parse continuation metadata") }
        returnedMetadata = nil
        return value
    }

    func run() throws -> NodeID {
        if parser.activeMacroCursor != nil, parser.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer {
            try push(TeXMacroDisplayRootFrame())
        } else { try push(TeXSequenceFrame(depth: 1)) }
        while let frame = frames.popLast() {
            do {
                let (next, overflow) = transitions.addingReportingOverflow(1)
                guard !overflow else { throw parser.failure(.resourceExhausted, "Parser transition counter overflow") }
                transitions = next
                try frame.step(self)
            }
            catch {
                var failure: any Error = error
                frame.unwind(self, error: &failure)
                while let parent = frames.popLast() { parent.unwind(self, error: &failure) }
                throw failure
            }
        }
        return try takeNode()
    }
}

/// A standalone tag is attached to the original root, without fabricating
/// environment command spans or recompiling the expression.
final class TeXMacroDisplayRootFrame: TeXParseFrame {
    private let context = MacroEquationContext(numbered: false)
    private var phase = 0
    private var body: NodeID?
    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        guard let input = p.activeMacroCursor else { throw ContractError.invalid("Missing display macro cursor") }
        if phase == 0 {
            phase = 1; p.macroEquationContexts.append(context)
            try m.descend(self, TeXSequenceFrame(depth: 1)); return
        }
        if phase == 1 {
            body = try m.takeNode()
            guard let manual = context.current.manual else {
                guard let body else { throw ContractError.invalid("Missing standalone display body") }
                let controls = context.current.suppressions
                if controls.isEmpty {
                    p.macroEquationContexts.removeLast(); m.finishNode(body); return
                }
                let controlSpans = controls.flatMap { p.macroPilotSpans($0.location) }
                let spans = p.builder.nodes[Int(body.rawValue)].origin.spans + controlSpans
                guard !controlSpans.isEmpty, spans.count <= p.request.budgets.tokens else { throw ContractError.limitExceeded("Standalone suppression provenance") }
                try input.chargeRetainedSpans(spans.count + controls.count)
                let node = try p.builder.append(.row([body]), origin: .init(spans: spans, recipeID: "macro-standalone-suppression"))
                try input.bindStandaloneSuppression(node: node, body: body, controlIDs: controls.map(\.id))
                p.macroEquationContexts.removeLast(); m.finishNode(node); return
            }
            context.finishRow(); context.parsingTag = true
            try input.enterScope()
            let origin = try input.openDeferredArgument(manual.argument)
            if origin.braceTokenIDs.count == 2 { try input.enterScope(openingTokenID: origin.braceTokenIDs[0]) }
            else { try input.enterScope() }
            phase = 2
            try m.descend(self, TeXMacroAuthoredTextFrame(box: manual.command, depth: 2, outerStyle: .init(), origin: origin)); return
        }
        let text = try m.takeNode()
        guard let body, var manual = context.rows[0].manual else { throw ContractError.invalid("Missing standalone tag owner") }
        manual.node = text; context.rows[0].manual = manual; context.parsingTag = false
        try input.leaveScope()
        var children: [NodeID] = [], generated: [NodeID] = []
        if manual.star == nil { let id = try p.appendEquationAtom("(", from: manual.command, input: input); children.append(id); generated.append(id) }
        children.append(text)
        if manual.star == nil { let id = try p.appendEquationAtom(")", from: manual.command, input: input); children.append(id); generated.append(id) }
        let labelSpans = children.flatMap { p.builder.nodes[Int($0.rawValue)].origin.spans }
        guard !labelSpans.isEmpty, labelSpans.count <= p.request.budgets.tokens else { throw ContractError.limitExceeded("Standalone label provenance") }
        try input.chargeRetainedSpans(labelSpans.count + children.count)
        let label = try p.builder.append(.row(children), origin: .init(spans: labelSpans, recipeID: "macro-equation-label"),
            mathStyle: .text, textIntent: .equationTagScope(contributors: labelSpans, effectiveStyle: .init()))
        let tagSpans = p.macroPilotSpans(manual.command.location) + (manual.star.map { p.macroPilotSpans($0.location) } ?? [])
        let tag = TableRowTag(row: 0, label: label, kind: .explicit(commandID: manual.command.id, starID: manual.starID),
                              generatedAtoms: generated, origin: .init(spans: tagSpans, recipeID: "macro-equation-tag"))
        let controls = context.rows[0].suppressions
        let controlSpans = controls.flatMap { p.macroPilotSpans($0.location) }
        let suppressions: [TableRowSuppression] = controls.isEmpty ? [] : [.init(row: 0, tokenIDs: controls.map { $0.id },
            origin: .init(spans: controlSpans, recipeID: "macro-equation-suppression"))]
        let origin = p.builder.nodes[Int(body.rawValue)].origin.spans + tagSpans + labelSpans + controlSpans
        guard !origin.isEmpty, origin.count <= p.request.budgets.tokens else { throw ContractError.limitExceeded("Standalone display provenance") }
        try input.chargeRetainedSpans(origin.count)
        let intent = TableIntent(environment: .equationStar, columnAlignments: [.center], rowTags: [tag],
                                 rowSuppressions: suppressions, standaloneTag: true, tagsOnLeft: p.request.equationTagsOnLeft == true ? true : nil)
        try TableContract.validate(rows: [[body]], intent: intent, budgets: p.request.budgets)
        let node = try p.builder.append(.table(rows: [[body]], intent: intent), origin: .init(spans: origin, recipeID: "macro-standalone-tag"))
        p.recordEquationBinding(node: node, beginID: manual.command.id, name: "standalone", context: context)
        p.macroEquationContexts.removeLast(); m.finishNode(node)
    }
}

final class TeXSequenceFrame: TeXParseFrame {
    let depth: Int
    let breakOnInfix: Bool
    let macroTerminator: String?
    private var start: Int?
    private var children: [NodeID] = []
    private var infix: FeatureInfixScan?
    private var macroInfix: (token: TextMacroParserCursor.Token, command: FeatureFractionCommand, pivot: Int, size: (MacroFractionArgument, FeatureLength)?)?
    private var awaitingAtom = false

    init(depth: Int, breakOnInfix: Bool = false, macroTerminator: String? = nil) {
        self.depth = depth; self.breakOnInfix = breakOnInfix; self.macroTerminator = macroTerminator
    }

    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if start == nil { try p.checkDepth(depth); start = p.currentRange.lowerBound }
        if awaitingAtom {
            let child = try m.takeNode()
            // Check before growing the accumulator. Each returned atom already
            // consumed unique node work, so this cannot lower old acceptance.
            guard children.count < p.request.budgets.nodes else { throw ContractError.limitExceeded("nodes") }
            children.append(child); awaitingAtom = false
        }
        if let input = p.activeMacroCursor {
            while let token = try input.peek() {
                if token.spelling == macroTerminator { break }
                if token.spelling.utf8.elementsEqual(" ".utf8) { _ = try input.consume(); continue }
                if p.macroFencePilotEnabled, token.spelling == "\\right", let fence = p.macroFenceStack.last {
                    guard input.argumentDepth == fence.argumentDepth else {
                        throw try p.macroPilotFailure("Right delimiter crosses an argument boundary", input: input, code: .invalidSyntax)
                    }
                    break
                }
                if p.macroMatrixPilotEnabled, let matrixDepth = p.macroMatrixStack.last,
                   (["&", "\\\\", "\\end"].contains(token.spelling)
                    || (p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer && token.spelling == "\\cr")) {
                    guard input.argumentDepth == matrixDepth else {
                        throw try p.macroPilotFailure("Matrix separator crosses an argument boundary", input: input, code: .invalidSyntax)
                    }
                    break
                }
                if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                   ["\\tag", "\\notag", "\\nonumber"].contains(token.spelling) {
                    guard let owner = p.macroEquationContexts.last, let control = try input.consume() else {
                        throw try p.macroPilotFailure("Equation tag requires a display environment", input: input, code: .unsupportedFeature)
                    }
                    if control.spelling == "\\tag" {
                        guard p.request.mode == .display else {
                            throw try p.macroPilotFailure("Equation tags require display mode", input: input, code: .unsupportedFeature)
                        }
                        guard owner.current.manual == nil && !owner.parsingTag else { throw try p.macroPilotFailure("Multiple equation tags on one row", input: input, code: .invalidSyntax) }
                        while let next = try input.peekRaw(), next.spelling == " " { try input.consumeRawSpace() }
                        let star: TextMacroParserCursor.Token?
                        if let next = try input.peekRaw(), next.spelling == "*" { star = try input.consume() } else { star = nil }
                        let deferred = try input.scanDeferredArgument()
                        owner.current.manual = .init(node: nil, command: control, star: star, argument: deferred)
                        continue
                    }
                    if owner.parsingTag {
                        guard !owner.rows.isEmpty else { throw ContractError.invalid("Deferred tag has no row") }
                        owner.rows[owner.rows.count - 1].suppressions.append(control)
                    } else { owner.current.suppressions.append(control) }
                    continue
                }
                if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                   ["\\let", "\\futurelet", "\\global"].contains(token.spelling) {
                    try input.executeAliasAssignment(); continue
                }
                if token.spelling.utf8.elementsEqual("\\def".utf8) || token.spelling.utf8.elementsEqual("\\gdef".utf8)
                    || (p.macroDefinitionsEnabled && ["\\edef", "\\xdef", "\\newcommand", "\\renewcommand", "\\providecommand"].contains(token.spelling)) {
                    try input.executeDefinition(expandedControls: p.macroExpandedDefinitionsEnabled); continue
                }
                if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer, token.spelling == "\\color" {
                    guard let command = try input.consume() else { throw ContractError.invalid("Missing color command") }
                    awaitingAtom = true
                    try m.descend(self, TeXMacroColorFrame(command: command, depth: depth, declaration: true, terminator: macroTerminator))
                    return
                }
                if p.compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                   token.spelling.hasPrefix("\\"),
                   let command = FeatureFractionCommand(rawValue: String(token.spelling.dropFirst())),
                   [.over, .choose, .atop, .brace, .brack, .above].contains(command) {
                    if breakOnInfix { break }
                    guard macroInfix == nil, p.featureSelection?.admits(command) == true,
                          let consumed = try input.consume() else {
                        throw try p.macroPilotFailure("Only one selected infix fraction is allowed per group", input: input, code: .invalidSyntax)
                    }
                    let size: (MacroFractionArgument, FeatureLength)?
                    if command == .above {
                        let parsed = try p.scanMacroFractionSize(input)
                        size = (parsed.argument, parsed.value)
                    } else { size = nil }
                    macroInfix = (consumed, command, children.count, size)
                    continue
                }
                awaitingAtom = true
                try m.descend(self, TeXAtomFrame(depth: depth))
                return
            }
            if let macroTerminator, try input.peek()?.spelling != macroTerminator {
                let next = try input.peek()?.spelling
                let infix = next.flatMap { value -> FeatureFractionCommand? in
                    guard value.hasPrefix("\\") else { return nil }
                    return FeatureFractionCommand(rawValue: String(value.dropFirst()))
                }
                guard breakOnInfix, let infix, [.over, .choose, .atop, .brace, .brack, .above].contains(infix) else {
                    throw try p.macroPilotFailure("Missing closing text math delimiter", input: input, code: .invalidSyntax)
                }
            }
            if let infix = macroInfix {
                m.finishNode(try p.appendMacroPilotInfix(command: infix.token, fraction: infix.command,
                    numerator: Array(children[..<infix.pivot]), denominator: Array(children[infix.pivot...]), size: infix.size, input: input))
            } else if children.count == 1 { m.finishNode(children[0]) }
            else { m.finishNode(try p.appendMacroPilotRow(children, input: input)) }
            return
        }
        while true {
            p.skipSpaces()
            if p.cursor == p.limit { break }
            if p.operatorContext, p.text(at: p.cursor) == "\\right" {
                guard p.fences.last?.limit == p.limit else { throw p.failure(.invalidSyntax, "Right delimiter outside its fence expression") }
                break
            }
            guard p.text(at: p.cursor) != "}" else { throw p.failure(.invalidSyntax, "Extra closing brace") }
            if let command = p.featureInfixCommand() {
                if breakOnInfix { break }
                guard infix == nil else { throw p.failure(.invalidSyntax, "Only one infix fraction per current group") }
                infix = try p.scanFeatureInfix(command, pivot: children.count, depth: depth)
                continue
            }
            if try p.consumeIgnoredDisplayBreak(depth: depth) { continue }
            awaitingAtom = true
            try m.descend(self, TeXAtomFrame(depth: depth))
            return
        }
        guard let start else { throw ContractError.invalid("Missing expression start") }
        if let infix {
            m.finishNode(try p.finishFeatureInfix(infix, children: children, scope: start..<p.currentRange.lowerBound))
        } else if children.count == 1 { m.finishNode(children[0]) }
        else {
            let end = children.last.map { p.span(of: $0).end } ?? start
            m.finishNode(try p.appendSequenceRow(children, start: start, end: end))
        }
    }
}

final class TeXAtomFrame: TeXParseFrame {
    let depth: Int
    private var phase = 0
    private var start = 0
    private var base: NodeID?
    private var lower: NodeID?
    private var upper: NodeID?
    private var lowerInvocation: Range<Int>?
    private var upperInvocation: Range<Int>?
    private var marker = ""
    private var markerStart = 0
    private var macroMarker: TextMacroParserCursor.Token?
    private var macroLowerMarkerID: UInt32?
    private var macroUpperMarkerID: UInt32?
    private var macroAttachments: [(TextMacroFrontendState.ParserLocation, NodeID)] = []
    init(depth: Int) { self.depth = depth }

    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if let input = p.activeMacroCursor {
            if phase == 0 {
                try p.checkDepth(depth)
                phase = 1
                try m.descend(self, TeXGroupFrame(depth: depth))
                return
            }
            if phase == 1 { base = try m.takeNode(); phase = 2 }
            if phase == 3 {
                let child = try m.takeNode()
                guard let current = macroMarker else { throw ContractError.invalid("Missing actual macro script marker") }
                if current.spelling == "^" { upper = child; macroUpperMarkerID = current.id }
                else { lower = child; macroLowerMarkerID = current.id }
                try input.chargeRetainedSpans(1)
                macroAttachments.append((current.location, child)); macroMarker = nil; phase = 2
            }
            guard phase == 2, let base else { throw ContractError.invalid("Invalid macro pilot atom phase") }
            while let next = try input.peek() {
                if next.spelling == " " { _ = try input.consume(); continue }
                if p.macroLimitControlsEnabled, ["\\limits", "\\nolimits"].contains(next.spelling) {
                    guard let control = try input.consume() else { throw ContractError.invalid("Missing limit control") }
                    try p.applyMacroLimitControl(base: base, token: control, input: input)
                    continue
                }
                guard next.spelling == "^" || next.spelling == "_" else { break }
                guard p.macroScriptsEnabled else { throw try p.macroPilotFailure("Scripts are not selected by the macro symbol pilot", input: input) }
                guard next.spelling == "^" ? upper == nil : lower == nil else {
                    throw try p.macroPilotFailure("Double script", input: input, code: .invalidSyntax)
                }
                macroMarker = try input.consume()
                while let space = try input.peek(), space.spelling == " " { _ = try input.consume() }
                guard try input.peek() != nil else { throw try p.macroPilotFailure("Missing script argument", input: input, code: .invalidSyntax) }
                phase = 3
                try m.descend(self, TeXGroupFrame(depth: depth + 1, asPrimitiveArgument: true))
                return
            }
            if lower == nil && upper == nil { m.finishNode(base) }
            else { m.finishNode(try p.appendMacroPilotScripts(base: base, lower: lower, upper: upper,
                attachments: macroAttachments, lowerMarkerID: macroLowerMarkerID, upperMarkerID: macroUpperMarkerID, input: input)) }
            return
        }
        if phase == 0 {
            try p.checkDepth(depth)
            start = p.currentRange.lowerBound
            let initial = p.text(at: p.cursor)
            if initial == "^" || initial == "_" { base = try p.appendEmptyScriptBase(start: start); phase = 2 }
            else { phase = 1; try m.descend(self, TeXGroupFrame(depth: depth)); return }
        }
        if phase == 1 { base = try m.takeNode(); phase = 2 }
        if phase == 3 {
            let script = try m.takeNode()
            if marker == "^" { upper = script; upperInvocation = markerStart..<p.span(of: script).end }
            else { lower = script; lowerInvocation = markerStart..<p.span(of: script).end }
            phase = 2
        }
        guard let base else { throw ContractError.invalid("Missing atom base") }
        while true {
            p.skipSpaces()
            if p.cursor == p.limit { break }
            marker = p.text(at: p.cursor)
            if p.operatorContext, marker == "\\limits" || marker == "\\nolimits" {
                try p.limitControl(base: base); continue
            }
            guard marker == "^" || marker == "_" else { break }
            guard marker == "^" ? upper == nil : lower == nil else {
                throw p.failure(.invalidSyntax, marker == "^" ? "Double superscript" : "Double subscript")
            }
            markerStart = p.tokens[p.cursor].spellingRange.lowerBound
            p.cursor += 1; p.skipSpaces()
            guard p.cursor < p.limit else { throw p.failure(.invalidSyntax, "Missing script argument") }
            phase = 3
            try m.descend(self, TeXGroupFrame(depth: depth + 1, asPrimitiveArgument: true))
            return
        }
        if lower == nil && upper == nil { m.finishNode(base) }
        else { m.finishNode(try p.finishScriptedAtom(base: base, lower: lower, upper: upper,
            lowerInvocation: lowerInvocation, upperInvocation: upperInvocation, start: start)) }
    }
}

struct TeXArgumentWindow {
    let outerLimit: Int
    let after: Int
    let range: Range<Int>
}

final class TeXScannedBodyFrame: TeXParseFrame {
    let optional: Bool
    let depth: Int
    private var window: TeXArgumentWindow?
    init(optional: Bool, depth: Int) { self.optional = optional; self.depth = depth }
    func step(_ m: TeXParseMachine) throws {
        if let window {
            let body = try m.takeNode()
            m.parser.limit = window.outerLimit; m.parser.cursor = window.after
            m.finishBody(body, range: window.range)
        } else {
            window = try m.parser.prepareArgumentWindow(optional: optional, depth: depth)
            try m.descend(self, TeXSequenceFrame(depth: depth + 1))
        }
    }
    // Deliberately no cursor/limit restoration on an authored failure: the old
    // scannedBody leaves that location for the public error attribution.
}

final class TeXScannedGroupFrame: TeXParseFrame {
    let optional: Bool
    let depth: Int
    private var waiting = false
    private var macroOrigin: TextMacroParserCursor.ArgumentOrigin?
    init(optional: Bool, depth: Int) { self.optional = optional; self.depth = depth }
    func step(_ m: TeXParseMachine) throws {
        if let input = m.parser.activeMacroCursor {
            let extended = m.parser.macroExtendedStructuresEnabled
            guard !optional || extended else { throw ContractError.invalid("Optional macro groups are not admitted") }
            if !waiting {
                let origin = try optional ? input.openOptionalArgument() : extended ? input.openScannedArgument() : input.openPeekedGroup()
                if optional {
                    guard origin.bracketTokenIDs.count == 2 else { throw ContractError.invalid("Optional argument lost its brackets") }
                    try input.enterScope(openingTokenID: origin.bracketTokenIDs[0], bracket: true)
                } else if origin.braceTokenIDs.count == 2 {
                    try input.enterScope(openingTokenID: origin.braceTokenIDs[0])
                } else {
                    guard extended, origin.braceTokenIDs.isEmpty, origin.singleLocation != nil else {
                        throw ContractError.invalid("Macro group lost its real argument")
                    }
                    try input.enterScope()
                }
                macroOrigin = origin; waiting = true
                try m.descend(self, TeXSequenceFrame(depth: depth + 1))
                return
            }
            guard let origin = macroOrigin, input.isAtArgumentEnd else {
                throw ContractError.invalid("Macro group did not finish at its boundary")
            }
            let body = try m.takeNode()
            try input.closeArgument()
            if optional { try input.leaveScope(closingTokenID: origin.bracketTokenIDs[1], bracket: true) }
            else if origin.braceTokenIDs.count == 2 { try input.leaveScope(closingTokenID: origin.braceTokenIDs[1]) }
            else { try input.leaveScope() }
            m.finishNode(try extended ? m.parser.appendMacroPilotArgument(body, origin: origin, input: input)
                                      : m.parser.appendMacroPilotGroup(body, origin: origin, input: input))
            return
        }
        if !waiting { waiting = true; try m.descend(self, TeXScannedBodyFrame(optional: optional, depth: depth)); return }
        let argument = try m.takeBody()
        m.finishNode(try m.parser.appendScannedGroup(body: argument.body, range: argument.range, optional: optional))
    }
}
