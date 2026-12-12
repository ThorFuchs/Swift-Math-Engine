// Explicit request-owned parse continuations. Pinned MIT attribution: TeXLexer.swift.
import SwiftMathModel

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
        try push(TeXSequenceFrame(depth: 1))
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

final class TeXSequenceFrame: TeXParseFrame {
    let depth: Int
    let breakOnInfix: Bool
    private var start: Int?
    private var children: [NodeID] = []
    private var infix: FeatureInfixScan?
    private var awaitingAtom = false

    init(depth: Int, breakOnInfix: Bool = false) { self.depth = depth; self.breakOnInfix = breakOnInfix }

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
            awaitingAtom = true
            try m.descend(self, TeXAtomFrame(depth: depth))
            return
        }
        guard let start else { throw ContractError.invalid("Missing expression start") }
        if let infix {
            // Expanded tokens share their invocation's range, so the scope also
            // reaches the last child and the command it already read.
            let end = max(p.currentRange.lowerBound, infix.token.end, children.last.map { p.span(of: $0).end } ?? start)
            m.finishNode(try p.finishFeatureInfix(infix, children: children, scope: start..<end))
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
    /// KaTeX's primes: each ' is a superscript \prime, joined by a following ^.
    private var primes: [NodeID] = []
    init(depth: Int) { self.depth = depth }

    private func primeSuperscript(_ p: CompatibilityParser) throws -> NodeID {
        guard primes.count > 1 else { return primes[0] }
        let start = p.span(of: primes[0]).start, end = p.span(of: primes[primes.count - 1]).end
        return try p.append(.row(primes), start..<max(start, end), recipe: "primes")
    }

    func step(_ m: TeXParseMachine) throws {
        let p = m.parser
        if phase == 0 {
            try p.checkDepth(depth)
            start = p.currentRange.lowerBound
            let initial = p.text(at: p.cursor)
            if initial == "^" || initial == "_" || initial == "'" { base = try p.appendEmptyScriptBase(start: start); phase = 2 }
            else { phase = 1; try m.descend(self, TeXGroupFrame(depth: depth)); return }
        }
        if phase == 1 { base = try m.takeNode(); phase = 2 }
        if phase == 4 {
            primes.append(try m.takeNode())
            let prime = try primeSuperscript(p); upper = prime; upperInvocation = markerStart..<p.span(of: prime).end
            phase = 2
        }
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
            if marker == "'" {
                guard upper == nil else { throw p.failure(.invalidSyntax, "Double superscript") }
                markerStart = p.tokens[p.cursor].spellingRange.lowerBound
                primes = []
                while p.cursor < p.limit, p.text(at: p.cursor) == "'" {
                    guard let prime = try p.symbolAtomGroup(spelling: "\\prime", token: p.tokens[p.cursor]) else {
                        throw p.failure(.unsupportedFeature, "The prime symbol is outside this registry")
                    }
                    primes.append(prime) // symbolAtomGroup consumes the token
                }
                p.skipSpaces()
                if p.cursor < p.limit, p.text(at: p.cursor) == "^" {
                    p.cursor += 1; p.skipSpaces()
                    guard p.cursor < p.limit else { throw p.failure(.invalidSyntax, "Missing script argument") }
                    phase = 4
                    try m.descend(self, TeXGroupFrame(depth: depth + 1, asPrimitiveArgument: true))
                    return
                }
                let prime = try primeSuperscript(p); upper = prime; upperInvocation = markerStart..<p.span(of: prime).end
                continue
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
    init(optional: Bool, depth: Int) { self.optional = optional; self.depth = depth }
    func step(_ m: TeXParseMachine) throws {
        if !waiting { waiting = true; try m.descend(self, TeXScannedBodyFrame(optional: optional, depth: depth)); return }
        let argument = try m.takeBody()
        m.finishNode(try m.parser.appendScannedGroup(body: argument.body, range: argument.range, optional: optional))
    }
}
