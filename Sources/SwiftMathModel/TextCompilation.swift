/// Structural validation supplements the single parser computation. This is not
/// a second parser and does not authenticate a decoded inspection by itself.
package enum TextCompilationContract {
    package static let notationSchemaVersion = 10
    package static let compilerProducer = "E26.B.TeX.text.inline.v1"
    package static let unicodeCompilerProducer = "E26.B.TeX.text.inline.v2"
    package static let unicodeNotationSchemaVersion = 11
    package static let accentNotationSchemaVersion = 12
    package static let accentCompilerProducer = "E26.B.TeX.text.inline.v3"
    package static let expandedNotationSchemaVersion = 13
    package static let expandedCompilerProducer = "E26.B.TeX.text.inline.v4"
    package static let pin = "8000fbd4e29cca2c0cb1e88b745af3ed2f436b66"

    package static func validate(_ draft: NotationDraft, budgets: EngineBudgets, sharedMacro: Bool = false) throws {
        let source = draft.sources.primary
        let expectedProducer = sharedMacro ? MacroCompilationContract.latestCompilerProducer : source.profile == .katex0191TextV1 ? compilerProducer
            : source.profile == .katex0191TextV2 ? unicodeCompilerProducer : source.profile == .katex0191TextV3 ? accentCompilerProducer : expandedCompilerProducer
        guard ((sharedMacro && source.profile == .katex0191) || (!sharedMacro && (source.profile == .katex0191TextV1 || source.profile == .katex0191TextV2 || source.profile == .katex0191TextV3 || source.profile == .katex0191TextV4))), draft.sources.definitions.isEmpty,
              draft.registry == (try W24Contract.sourceRegistry),
              draft.producer == .compatibilityCompiler(revision: expectedProducer) else {
            throw ContractError.invalid("Text notation has an incompatible source selection")
        }
        var nodes: [NodeID: NotationNode] = [:]
        for node in draft.nodes { nodes[node.id] = node }
        var work: [(NodeID, TextStyleIntent?, Int)] = [(draft.root, nil, 1)]
        while let (id, inherited, depth) = work.popLast() {
            guard depth <= budgets.depth, let node = nodes[id] else { throw ContractError.limitExceeded("text ownership depth") }
            var childStyle = inherited
            if let intent = node.textIntent {
                switch intent {
                case .scope(let command, let commandSpan, let argumentSpan, let effective):
                    guard case .row = node.kind,
                          (try source.slice(commandSpan)).utf8.elementsEqual(command.rawValue.utf8),
                          commandSpan.end <= argumentSpan.start,
                          effective == (inherited ?? .init()).applying(command) else {
                        throw ContractError.invalid("Text scope command, owner or inherited style mismatch")
                    }
                    try source.validate(argumentSpan)
                    childStyle = effective
                case .macroScope(let command, _, _, _, let contributors, let effective):
                    guard sharedMacro,
                          (MacroCompilationContract.isLatest(draft.producer)),
                          case .row = node.kind, !contributors.isEmpty,
                          contributors.count <= budgets.tokens, node.origin.spans == contributors,
                          effective == (inherited ?? .init()).applying(command) else {
                        throw ContractError.invalid("Macro text scope has invalid contributors or inherited style")
                    }
                    for span in contributors { try source.validate(span) }
                    childStyle = effective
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
                        guard actual.utf8.elementsEqual(logical.utf8) || (escaped.contains(actual) && String(actual.dropFirst()).utf8.elementsEqual(logical.utf8)) else {
                            throw ContractError.invalid("Text leaf does not match its authored spelling")
                        }
                    case .ligature: throw ContractError.invalid("Text ligatures are not selected in this construction slice")
                    }
                case .generatedLeaf(let kind, _, let contributors, let logical):
                    guard sharedMacro, (MacroCompilationContract.isLatest(draft.producer)),
                          inherited != nil, case .atom(let text, .text, .ordinary, .normal) = node.kind,
                          text.utf8.elementsEqual(logical.utf8), !contributors.isEmpty,
                          contributors.count <= budgets.tokens, node.origin.spans == contributors else {
                        throw ContractError.invalid("Generated text leaf lacks its selected contributor identity")
                    }
                    for span in contributors { try source.validate(span) }
                    guard (kind == .space && logical == "\u{00a0}") ||
                          (kind == .ordinary && logical.unicodeScalars.count == 1) else {
                        throw ContractError.invalid("Generated text leaf is outside the selected text slice")
                    }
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
                case .mathTransition(let delimiter, let opening, let closing):
                    guard inherited != nil, case .row(let children) = node.kind, children.count == 1,
                          node.mathStyle == .text else { throw ContractError.invalid("Text math transition has no actual math child") }
                    let expected = delimiter == .dollar ? ("$", "$") : ("\\(", "\\)")
                    guard try source.slice(opening) == expected.0, try source.slice(closing) == expected.1,
                          opening.end <= closing.start else { throw ContractError.invalid("Text math delimiters do not match the source") }
                    childStyle = nil
                }
            }
            guard node.kind.children.count <= budgets.nodes - work.count else { throw ContractError.limitExceeded("text validation work") }
            for child in node.kind.children.reversed() { work.append((child, childStyle, depth + 1)) }
        }
    }
}
