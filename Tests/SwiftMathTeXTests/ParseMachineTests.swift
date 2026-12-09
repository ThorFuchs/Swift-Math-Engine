import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
@testable import SwiftMathTeX

/// These are source-level architecture/recovery controls. They do not replace
/// the frozen outcome stream, isolated stack supervisor or real Lab witness.
private func machineRequest(_ text: String, registry: RegistrySnapshot, id: String = "B21.machine",
                            budgets: EngineBudgets = .init()) throws -> CompileRequest {
    try .init(sources: .init(primary: .init(key: .init(documentID: id, revision: 1), text: text, profile: .katex019)),
              registry: registry.identity, mode: .display, budgets: budgets)
}

private func machineParser(_ text: String, budgets: EngineBudgets = .init()) throws -> CompatibilityParser {
    let registry = try RegistrySnapshot.firstSlice()
    return try .init(request: machineRequest(text, registry: registry, budgets: budgets), registry: registry,
        lexer: .init(bytes: Array(text.utf8), tokenBudget: budgets.tokens), compilerRevision: TeXCompiler.revision,
        fontRecipes: [:]) // Legacy first-slice has no finite font recipe selection.
}

@Test func parseMachineKeepsSemanticDepthSeparateFromPendingFrames() throws {
    let text = String(repeating: #"\frac{"#, count: 32) + "x" + String(repeating: "}{x}", count: 32)
    let parser = try machineParser(text)
    let machine = TeXParseMachine(parser)
    let root = try machine.run()
    let document = try parser.builder.finalize(root: root, compilerRevision: TeXCompiler.revision)
    #expect(document.draft.nodes.count == 129)
    #expect(machine.maximumLiveFrames > 32)
    #expect(machine.maximumLiveFrames < machine.frameLimit)
    #expect(machine.frameLimit == 1064)
    #expect(machine.transitions > machine.maximumLiveFrames)
    #expect(machine.transitions < 32 * (parser.tokens.count + document.draft.nodes.count + 1))
    #expect(parser.cursor == parser.tokens.count)
    #expect(parser.limit == parser.tokens.count)
}

@Test func parseMachineRetainsRawNestingCeilingAndFailureLocation() throws {
    let text = String(repeating: "{", count: 256) + "x" + String(repeating: "}", count: 256)
    let parser = try machineParser(text, budgets: .init(depth: 4096))
    let machine = TeXParseMachine(parser)
    do { _ = try machine.run(); Issue.record("Original semantic nesting ceiling was bypassed") }
    catch let failure as TeXFailure {
        #expect(failure.code == .resourceExhausted)
        #expect(failure.message == "Parser nesting budget/safety ceiling (128) exhausted")
        #expect(failure.range == 0..<1) // Raw argument scan has not entered its window.
    }
    #expect(machine.frameLimit == 1064)
    #expect(machine.maximumLiveFrames < machine.frameLimit)
}

@Test func parseMachineSpellingsKeepExactLexerBytesAndTrivia() throws {
    let text = "\\sum \t n% 😀\n=1𝛼x\u{301}"
    let parser = try machineParser(text)
    #expect(parser.spellings == parser.tokens.map { parser.lexer.spelling($0) })
    #expect(parser.spellings == ["\\sum", "n", "=", "1", "𝛼", "x\u{301}"])
    #expect(parser.tokens[0].range == 0..<7)
    #expect(parser.tokens[0].spellingRange == 0..<4)
}

@Test func parseMachineCleansNestedScopesAndCellsBeforeRethrow() throws {
    let registry = try RegistrySnapshot.featuresConvergenceDotless()
    let texts = [
        #"\left(\mathbf{\begin{matrix}\operatorname{\left[x\end{matrix}}\right)"#,
        #"\left(\begin{matrix}\mathbf{\operatorname{\left[}}\end{matrix}\right)"#
    ]
    for text in texts {
        let request = try machineRequest(text, registry: registry)
        // Failure occurs before any atom recipe lookup: one control during
        // planning, the other inside a real cell/name/font/fence chain.
        let parser = try CompatibilityParser(request: request, registry: registry,
            lexer: .init(bytes: Array(text.utf8), tokenBudget: request.budgets.tokens),
            compilerRevision: TeXCompiler.featuresConvergenceRevision, fontRecipes: [:])
        do { _ = try TeXParseMachine(parser).run(); Issue.record("Malformed nested fence control accepted") }
        catch let failure as TeXFailure {
            #expect(failure.code == .invalidSyntax)
        }
        #expect(parser.alphabet == nil)
        #expect(parser.fences.isEmpty)
        #expect(parser.environmentStack.isEmpty)
        #expect(parser.ignoredDisplayBreakOwners.isEmpty)
    }
}

@Test func parseMachinePreservesFullValidOutcomeAfterIndependentBudgetAndSyntaxFailures() throws {
    let registry = try RegistrySnapshot.featuresConvergenceDotless(), compiler = TeXCompiler(registry: registry)
    let valid = try machineRequest(#"\left(\genfrac{(}{)}{0pt}{0}{x}{y}\right)_1"#, registry: registry, id: "B21.recovery.valid")
    let before = try InspectionEncoding.encode(compiler.compile(valid))
    guard case .compiled = try compiler.compile(valid) else { Issue.record("Valid scoped recovery control rejected"); return }
    let controls: [(String, EngineBudgets, Diagnostic.Code)] = [
        (#"\frac{x}{y}"#, .init(tokens: 2), .resourceExhausted),
        (#"\frac{x}{y}"#, .init(nodes: 2), .resourceExhausted),
        (#"\hat{x}"#, .init(nodes: 1), .resourceExhausted),
        (#"\hat{\hat{x}}"#, .init(expansionSteps: 1), .resourceExhausted),
        (#"\begin{array}{|c|}x\end{array}"#, .init(drawOperations: 1), .resourceExhausted),
        (#"\frac{\frac{x}{x}}{x}"#, .init(depth: 2), .resourceExhausted),
        (#"\left(\mathbf{x}"#, .init(), .invalidSyntax),
        (#"\operatorname{\left[x}"#, .init(), .invalidSyntax),
        (#"\begin{matrix}\left(x\end{matrix}"#, .init(), .invalidSyntax),
        (#"\genfrac{(}{)}{0pt}{0}{x}"#, .init(), .invalidSyntax),
        (#"x^1^2"#, .init(), .invalidSyntax),
        (#"\sqrt[x"#, .init(), .invalidSyntax)
    ]
    for (index, control) in controls.enumerated() {
        let input = try machineRequest(control.0, registry: registry, id: "B21.recovery.\(index)", budgets: control.1)
        guard case .rejected(let diagnostics) = try compiler.compile(input) else { Issue.record("Negative control accepted: \(index)"); continue }
        #expect(diagnostics.first?.code == control.2)
        for diagnostic in diagnostics { for span in diagnostic.spans { try input.sources.primary.validate(span) } }
        #expect(try InspectionEncoding.encode(compiler.compile(valid)) == before)
    }
    // Source-byte rejection is performed by the existing request/archive seam.
    #expect(throws: ContractError.limitExceeded("sourceBytes")) {
        try machineRequest("xx", registry: registry, budgets: .init(sourceBytes: 1))
    }
}

@Test func parseMachineIndependentImmutableCompilerValuesKeepInterleavedOutcomes() async throws {
    let registry = try RegistrySnapshot.featuresConvergenceDotless(), compiler = TeXCompiler(registry: registry)
    let requests = try [#"\mathbf{x}_1"#, #"\sqrt[3]{x}"#, #"\begin{matrix}x&y\\z&w\end{matrix}"#,
                        #"\operatorname{lim}_1"#, #"\hat{x}^2"#, #"\left(x\right)"#, #"\frac{x}"#]
        .enumerated().map { try machineRequest($0.element, registry: registry, id: "B21.independent.\($0.offset)") }
    let baseline = try requests.map { try InspectionEncoding.encode(compiler.compile($0)) }
    let first = requests[0], last = requests[requests.count - 1]
    // Each child constructs its own non-Sendable compiler from Sendable inputs.
    async let a = InspectionEncoding.encode(TeXCompiler(registry: registry).compile(first))
    async let b = InspectionEncoding.encode(TeXCompiler(registry: registry).compile(last))
    let (actualFirst, actualLast) = try await (a, b)
    #expect(actualFirst == baseline[0])
    #expect(actualLast == baseline[baseline.count - 1])
    for index in requests.indices.reversed() {
        #expect(try InspectionEncoding.encode(compiler.compile(requests[index])) == baseline[index])
    }
}

@Test func parseMachinePendingStorageTracksNestingRatherThanFlatWidth() throws {
    var flatPeak: Int?
    for width in [1, 2, 16, 64, 256] {
        let text = Array(repeating: "x", count: width).joined(separator: " ")
        let parser = try machineParser(text), machine = TeXParseMachine(parser)
        let root = try machine.run()
        let document = try parser.builder.finalize(root: root, compilerRevision: TeXCompiler.revision)
        #expect(document.draft.nodes.count == width + (width == 1 ? 0 : 1))
        if let flatPeak { #expect(machine.maximumLiveFrames == flatPeak) }
        else { flatPeak = machine.maximumLiveFrames }
        #expect(machine.transitions > width)
        #expect(machine.transitions <= 8 * parser.tokens.count + 32)
        try emitMachineResourceObservation(parser, machine: machine, family: "flat-width",
            authoredNesting: 0, authoredSequenceWidth: width, document: document)
    }
    for nesting in [0, 1, 2, 4, 8, 16, 32] {
        let text = String(repeating: #"\frac{"#, count: nesting) + "x" + String(repeating: "}{x}", count: nesting)
        let parser = try machineParser(text), machine = TeXParseMachine(parser)
        let root = try machine.run()
        let document = try parser.builder.finalize(root: root, compilerRevision: TeXCompiler.revision)
        #expect(document.draft.nodes.count == 4 * nesting + 1)
        // A conservative local-depth envelope, independent of the global128
        // semantic ceiling; no exact implementation-phase count is frozen here.
        #expect(machine.maximumLiveFrames <= 8 * (nesting + 1))
        #expect(machine.maximumLiveFrames < machine.frameLimit)
        #expect(machine.transitions <= 16 * (parser.tokens.count + document.draft.nodes.count + 1))
        try emitMachineResourceObservation(parser, machine: machine, family: "fraction-nesting",
            authoredNesting: nesting, authoredSequenceWidth: 1, document: document)
    }
}

@Test func parseMachineNodeExhaustionUnwindsManySuspendedFrames() throws {
    let text = String(repeating: #"\frac{"#, count: 32) + "x" + String(repeating: "}{x}", count: 32)
    let parser = try machineParser(text, budgets: .init(nodes: 2)), machine = TeXParseMachine(parser)
    do { _ = try machine.run(); Issue.record("Original node-work budget was bypassed") }
    catch ContractError.limitExceeded(let name) { #expect(name == "nodes") }
    #expect(machine.maximumLiveFrames > 128)
    #expect(machine.maximumLiveFrames < machine.frameLimit)
    #expect(parser.builder.nodes.count <= 2)
    #expect(parser.alphabet == nil)
    #expect(parser.fences.isEmpty)
    #expect(parser.environmentStack.isEmpty)
    #expect(parser.ignoredDisplayBreakOwners.isEmpty)
    try emitMachineResourceObservation(parser, machine: machine, family: "node-exhaustion",
        authoredNesting: 32, authoredSequenceWidth: 1, document: nil)
    // Failed parser state is discarded. The next public call is a fresh request,
    // using the same original budgets/default compiler contract.
    let registry = try RegistrySnapshot.firstSlice(), compiler = TeXCompiler(registry: registry)
    let input = try machineRequest("x", registry: registry)
    guard case .compiled(let valid) = try compiler.compile(input) else { Issue.record("Fresh call after exhaustion rejected"); return }
    #expect(valid.draft.nodes.count == 1)
}

/// Test-only numeric observations. No public compiler/counter ABI and no physical
/// stack sample: authored nesting, observed AST depth and pending frames differ.
private func emitMachineResourceObservation(_ parser: CompatibilityParser, machine: TeXParseMachine,
                                           family: String, authoredNesting: Int, authoredSequenceWidth: Int,
                                           document: ValidatedNotationDocument?) throws {
    var record: [String: Any] = [
        "schema": "B21.private-parse-machine.resources.v1",
        "scope": "private-driver-counters-and-validated-tree",
        "caseFamily": family,
        "authoredNesting": authoredNesting,
        "authoredSequenceWidth": authoredSequenceWidth,
        "sourceUTF8Bytes": parser.request.sources.primary.text.utf8.count,
        "maximumLiveFrames": machine.maximumLiveFrames,
        "transitions": machine.transitions,
        "frameLimit": machine.frameLimit,
        "tokenCount": parser.tokens.count,
        "retainedNodeCount": parser.builder.nodes.count,
        "budgetTokens": parser.request.budgets.tokens,
        "budgetNodes": parser.request.budgets.nodes,
        "budgetDepth": parser.request.budgets.depth,
        "validatedNotationAvailable": document != nil,
        "observedNotationDepth": NSNull(),
        "observedMaximumNodeChildren": NSNull(),
        "maximumParserSemanticDepth": NSNull(),
        "allocatedNodeWork": NSNull(),
        "physicalStackHighWaterBytes": NSNull()
    ]
    if let document {
        let nodes = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
        var pending: [(NodeID, Int)] = [(document.draft.root, 1)]
        var maximumDepth = 0, maximumChildren = 0
        // The document has already passed Model validation. This reads its flat
        // ID tree iteratively; it does not parse or validate source a second time.
        while let (id, depth) = pending.popLast() {
            guard let node = nodes[id] else { throw ContractError.invalid("Missing validated resource-observation node") }
            maximumDepth = max(maximumDepth, depth)
            let children = node.kind.children
            maximumChildren = max(maximumChildren, children.count)
            for child in children { pending.append((child, depth + 1)) }
        }
        record["observedNotationDepth"] = maximumDepth
        record["observedMaximumNodeChildren"] = maximumChildren
    }
    let encoded = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys, .withoutEscapingSlashes])
    guard encoded.count <= 2048 else { throw ContractError.invalid("Private parser resource record exceeds2048bytes") }
    // Five widths + seven nestings + one exhaustion = at most13small records
    // when these two test functions each run once. No source/outcome dump.
    print("B21_PARSE_MACHINE_RESOURCE=" + String(decoding: encoded, as: UTF8.self))
}
