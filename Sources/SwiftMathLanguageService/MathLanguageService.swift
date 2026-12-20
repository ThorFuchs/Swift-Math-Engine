import Foundation
@_exported import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

/// Editor support for KaTeX formulas: diagnostics from SwiftMath's own parser,
/// and completion, signature help, hover, tokens and matching delimiters from
/// KaTeX 0.19.1's command tables.
///
/// ```swift
/// let service = MathLanguageService()
/// let problems = service.diagnostics(in: #"\frac{a}"#)
/// let completion = service.completions(in: #"\fr"#, at: 3)
/// ```
///
/// Every offset and range counts UTF-16 code units, as `NSRange`, text views
/// and the Language Server Protocol do. The source is one formula without
/// math delimiters such as `$`. The service holds no state between calls and
/// can be used from any thread.
public struct MathLanguageService: Sendable {
    /// The render options diagnostics check against, such as macros and the trust policy.
    public var options: RenderOptions
    /// The style diagnostics check in.
    public var mode: MathMode

    /// A service.
    ///
    /// - Parameters:
    ///   - mode: The style diagnostics check in.
    ///   - options: The render options diagnostics check against.
    public init(mode: MathMode = .inline, options: RenderOptions = .init()) {
        self.options = options
        self.mode = mode
    }

    /// Every command of KaTeX 0.19.1, with the ones its support table lists as unsupported.
    public static var commands: [Command] { CommandTable.shared.commands }
    /// Every environment of KaTeX 0.19.1.
    public static var environments: [Environment] { CommandTable.shared.environments }

    /// The command with this name, such as `\frac`.
    ///
    /// - Parameter name: The command with its backslash, such as `\frac`.
    /// - Returns: The command from KaTeX 0.19.1's tables, or `nil` when KaTeX
    ///   has no command of that name.
    public static func command(named name: String) -> Command? { CommandTable.shared.byName[name] }

    /// KaTeX's commands with the options' macros in place.
    private var table: CommandTable { options.macros.isEmpty ? .shared : CommandTable.shared.adding(macros: options.macros) }
}

// MARK: - Diagnostics

extension MathLanguageService {
    /// A problem in the source, from SwiftMath's parser.
    public struct Problem: Hashable, Sendable {
        /// How serious a problem is.
        public enum Severity: Int, Comparable, Hashable, Sendable {
            /// A note.
            case information
            /// The formula renders, but perhaps not as meant.
            case warning
            /// The formula does not render.
            case error
            /// Whether `lhs` is less serious than `rhs`.
            public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
        }
        /// The part of the source it concerns. An empty range marks a position.
        public let range: Range<Int>
        /// How serious it is.
        public let severity: Severity
        /// The message, as KaTeX words it.
        public let message: String
        /// The engine's code, such as `invalidSyntax` or `unsupportedFeature`.
        public let code: String?
    }

    /// The problems SwiftMath's parser finds, as KaTeX reports them: at most
    /// one error, because parsing stops at the first.
    ///
    /// A command that KaTeX's support table lists as unsupported gets the
    /// table's note, such as the command to use instead.
    ///
    /// - Parameter source: One formula, without math delimiters.
    /// - Returns: The problems, ordered by position.
    public func diagnostics(in source: String) -> [Problem] {
        let found: [Diagnostic]
        do {
            let registry = try RegistrySnapshot.everydaySourceShared()
            let compiler = TeXCompiler(registry: registry)
            let document = SourceDocument(key: .init(documentID: "editor", revision: 0), text: source, profile: .katex0191)
            let request = try CompileRequest(sources: .init(primary: document), registry: registry.identity, mode: mode,
                                             budgets: .init(), options: options)
            switch try compiler.compile(request) {
            case .compiled: return []
            case .rejected(let diagnostics): found = diagnostics
            case .notRun: return []
            }
        } catch {
            let length = source.utf16.count
            return [Problem(range: 0..<length, severity: .error, message: ContractError.message(for: error), code: nil)]
        }
        return found.map { problem($0, in: source) }.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private func problem(_ diagnostic: Diagnostic, in source: String) -> Problem {
        let ranges = diagnostic.spans.map { utf16Range(bytes: $0.start..<max($0.start, $0.end), in: source) }
        let range = ranges.first.map { first in
            ranges.dropFirst().reduce(first) { min($0.lowerBound, $1.lowerBound)..<max($0.upperBound, $1.upperBound) }
        } ?? (source.utf16.count..<source.utf16.count)
        var message = diagnostic.message
        let lexer = Lexer(source)
        let names = lexer.scan().filter { $0.kind == .controlWord && range.overlaps($0.range) || $0.range.lowerBound == range.lowerBound }
            .map { lexer.text($0.range) }
        if let command = names.lazy.compactMap({ table.byName[$0] }).first(where: { $0.kind == .unsupported }) {
            if let last = message.last, !".!?".contains(last) { message += "." }
            let advice = command.note.map { $0.replacingOccurrences(of: "Not supported: ", with: "") }
                .flatMap { $0 == "Not supported" || $0.isEmpty ? nil : $0 }
            message += " KaTeX does not support \(command.name)" + (advice.map { ": " + $0 } ?? "") + "."
        }
        let severity: Problem.Severity = switch diagnostic.severity {
        case .error: .error
        case .warning: .warning
        case .note: .information
        }
        return Problem(range: range, severity: severity, message: message, code: diagnostic.code.rawValue)
    }

    /// Converts a range of UTF-8 bytes to UTF-16 offsets, clamped to the source.
    func utf16Range(bytes: Range<Int>, in source: String) -> Range<Int> {
        let utf8 = source.utf8
        func offset(_ byte: Int) -> Int {
            let clamped = min(max(byte, 0), utf8.count)
            let index = utf8.index(utf8.startIndex, offsetBy: clamped)
            return source.utf16.distance(from: source.utf16.startIndex, to: index.samePosition(in: source.utf16) ?? index)
        }
        return offset(bytes.lowerBound)..<offset(bytes.upperBound)
    }
}

// MARK: - Completion

extension MathLanguageService {
    /// A suggestion for the text before the cursor.
    public struct Suggestion: Hashable, Sendable {
        /// What a suggestion completes.
        public enum Kind: Hashable, Sendable {
            /// A command such as `\frac`.
            case command
            /// An environment name after `\begin{` or `\end{`.
            case environment
        }
        /// What it completes.
        public let kind: Kind
        /// The text to show, such as `\frac` or `matrix`.
        public let label: String
        /// A short description, such as `≤ · Relations` or `\frac{#1}{#2}`.
        public let detail: String
        /// The text that replaces the completion's range, with empty
        /// arguments, such as `\frac{}{}`.
        public let insertText: String
        /// Where the cursor goes in `insertText`, in UTF-16 code units:
        /// inside the first empty argument, or at the end.
        public let cursorOffset: Int
        /// The same text as a Language Server Protocol snippet, with tab stops
        /// for the arguments, such as `\\frac{$1}{$2}$0`.
        public let snippet: String
        /// The command, for a command suggestion.
        public let command: Command?
        /// The environment, for an environment suggestion.
        public let environment: Environment?
    }

    /// The suggestions at a position, and the range they replace.
    public struct Completion: Hashable, Sendable {
        /// The range a chosen suggestion replaces: the partial command or environment name.
        public let range: Range<Int>
        /// The suggestions, best first.
        public let suggestions: [Suggestion]
    }

    /// Suggests commands after a backslash and environments after `\begin{`
    /// or `\end{`. In text mode, such as inside `\text{…}`, it suggests only
    /// the commands KaTeX allows there; after `\end{` the environment that
    /// is open comes first. The macros of ``options`` are suggested too,
    /// before KaTeX's commands with the same prefix.
    ///
    /// - Parameters:
    ///   - source: One formula, without math delimiters.
    ///   - offset: The cursor, in UTF-16 code units.
    /// - Returns: The suggestions, or nil when nothing is being completed at the cursor.
    public func completions(in source: String, at offset: Int) -> Completion? {
        let units = Array(source.utf16)
        let cursor = min(max(offset, 0), units.count)
        var start = cursor
        while start > 0, Lexer.isLetter(units[start - 1]) || units[start - 1] == 42 /* * */ { start -= 1 }
        // \begin{prefix or \end{prefix
        if start > 0, units[start - 1] == 123 {
            let before = String(decoding: units[..<(start - 1)], as: UTF16.self)
            for (keyword, isEnd) in [("\\begin", false), ("\\end", true)] where before.hasSuffix(keyword) {
                let prefix = String(decoding: units[start..<cursor], as: UTF16.self)
                return environmentCompletion(source: source, units: units, start: start, cursor: cursor, prefix: prefix, isEnd: isEnd)
            }
        }
        guard start > 0, units[start - 1] == 92, !units[start..<cursor].contains(42) else { return nil }
        // A backslash escaped by another backslash starts a row break, not a command.
        if start > 1, units[start - 2] == 92, cursor == start { return nil }
        let prefix = String(decoding: units[start..<cursor], as: UTF16.self)
        let tree = StructureParser.parse(source, table: table)
        let inText = tree.textRanges.contains { $0.contains(start - 1) || $0.upperBound == start - 1 }
        let matches = table.commands.filter { command in
            guard command.kind != .unsupported, command.name.count > 1 else { return false }
            guard inText ? command.isText : command.isMath else { return false }
            let name = command.name.dropFirst()
            return prefix.isEmpty || name.hasPrefix(prefix) || name.lowercased().hasPrefix(prefix.lowercased())
        }
        let ranked = matches.sorted { a, b in
            let ea = a.name.dropFirst() == prefix, eb = b.name.dropFirst() == prefix
            if ea != eb { return ea }
            let ca = a.name.dropFirst().hasPrefix(prefix), cb = b.name.dropFirst().hasPrefix(prefix)
            if ca != cb { return ca }
            // The writer's own macros come before KaTeX's commands.
            if (a.expansion != nil) != (b.expansion != nil) { return a.expansion != nil }
            if a.uses != b.uses { return a.uses > b.uses }
            if a.name.count != b.name.count { return a.name.count < b.name.count }
            return a.name < b.name
        }
        return Completion(range: (start - 1)..<cursor, suggestions: ranked.map(suggestion))
    }

    private func suggestion(_ command: Command) -> Suggestion {
        let arguments = command.arguments ?? 0
        let insert = command.name + String(repeating: "{}", count: arguments)
        let cursor = arguments > 0 ? command.name.utf16.count + 1 : insert.utf16.count
        var snippet = Self.escapeSnippet(command.name)
        for index in 0..<arguments { snippet += "{$\(index + 1)}" }
        if arguments > 0 { snippet += "$0" }
        var detail: [String] = []
        if let character = command.character, command.kind == .symbol { detail.append(character) }
        if arguments + command.optionalArguments > 0 { detail.append(command.signature.label) }
        if let section = command.section { detail.append(section) }
        if command.expansion != nil { detail.append("Your macro") }
        return Suggestion(kind: .command, label: command.name, detail: detail.joined(separator: " · "),
                          insertText: insert, cursorOffset: cursor, snippet: snippet, command: command, environment: nil)
    }

    private func environmentCompletion(source: String, units: [UInt16], start: Int, cursor: Int,
                                       prefix: String, isEnd: Bool) -> Completion {
        // Replace through a closing brace that is already there.
        let closes = cursor < units.count && units[cursor] == 125
        let range = start..<(closes ? cursor + 1 : cursor)
        var open: [String] = []
        if isEnd {
            let tree = StructureParser.parse(source, table: table)
            open = tree.environments.filter { $0.end == nil && $0.begin.upperBound <= start }
                .sorted { $0.begin.lowerBound > $1.begin.lowerBound }.map(\.name)
        }
        let matches = table.environments.filter { prefix.isEmpty || $0.name.hasPrefix(prefix) || $0.name.lowercased().hasPrefix(prefix.lowercased()) }
        let ranked = matches.sorted { a, b in
            let oa = open.firstIndex(of: a.name), ob = open.firstIndex(of: b.name)
            if oa != ob { return (oa ?? .max) < (ob ?? .max) }
            if a.uses != b.uses { return a.uses > b.uses }
            return a.name < b.name
        }
        let suggestions = ranked.map { environment -> Suggestion in
            if isEnd {
                let insert = environment.name + "}"
                return Suggestion(kind: .environment, label: environment.name, detail: environment.section ?? "Environment",
                                  insertText: insert, cursorOffset: insert.utf16.count,
                                  snippet: Self.escapeSnippet(insert) + "$0", command: nil, environment: environment)
            }
            let columns = String(repeating: "{}", count: environment.arguments)
            let insert = environment.name + "}" + columns + "\n\n\\end{" + environment.name + "}"
            let head = environment.name + "}" + columns
            let cursor = environment.arguments > 0 ? environment.name.utf16.count + 2 : head.utf16.count + 1
            var snippet = Self.escapeSnippet(environment.name + "}")
            for index in 0..<environment.arguments { snippet += "{$\(index + 1)}" }
            snippet += "\n\t$0\n" + Self.escapeSnippet("\\end{" + environment.name + "}")
            return Suggestion(kind: .environment, label: environment.name, detail: environment.section ?? "Environment",
                              insertText: insert, cursorOffset: cursor, snippet: snippet, command: nil, environment: environment)
        }
        return Completion(range: range, suggestions: suggestions)
    }

    /// Escapes `$`, `}` and `\` for a Language Server Protocol snippet.
    static func escapeSnippet(_ text: String) -> String {
        var out = ""
        for character in text {
            if character == "\\" || character == "$" || character == "}" { out.append("\\") }
            out.append(character)
        }
        return out
    }
}

// MARK: - Signature help

extension MathLanguageService {
    /// The command whose argument the cursor is in.
    public struct SignatureHelp: Hashable, Sendable {
        /// The command.
        public let command: Command
        /// How it is written, such as `\sqrt[#1]{#2}`.
        public let label: String
        /// The range of each argument in `label`, optional ones first, in UTF-16 code units.
        public let parameters: [Range<Int>]
        /// The argument the cursor is in, an index into `parameters`.
        public let activeParameter: Int
    }

    /// The innermost command whose argument holds the cursor, such as `\frac`
    /// with its second argument active in `\frac{a}{b|}`.
    ///
    /// - Parameters:
    ///   - source: One formula, without math delimiters.
    ///   - offset: The cursor, in UTF-16 code units.
    /// - Returns: The signature, or nil when the cursor is in no command's argument.
    public func signatureHelp(in source: String, at offset: Int) -> SignatureHelp? {
        let tree = StructureParser.parse(source, table: table)
        // A braced or bracketed argument holds the cursor from after its
        // opening delimiter up to its closing one.
        let inside = tree.arguments.filter { argument in
            argument.range != argument.inner && argument.inner.lowerBound <= offset && offset <= argument.inner.upperBound
        }
        guard let argument = inside.min(by: { $0.range.count < $1.range.count }) else { return nil }
        let lexer = Lexer(source)
        let name = lexer.text(tree.lexemes[argument.owner].range)
        guard let command = table.byName[name], name != "\\begin" else { return nil }
        let (label, parameters) = command.signature
        guard argument.index < parameters.count else { return nil }
        return SignatureHelp(command: command, label: label, parameters: parameters, activeParameter: argument.index)
    }
}

// MARK: - Hover

extension MathLanguageService {
    /// What the source at a position is.
    public struct HoverInfo: Hashable, Sendable {
        /// The command name or environment name under the position.
        public let range: Range<Int>
        /// The command, when it is a command KaTeX knows.
        public let command: Command?
        /// The environment, when it is an environment name.
        public let environment: Environment?
        /// A Markdown description: the signature, the section, the
        /// documentation's example and note.
        public let markdown: String
    }

    /// Describes the command or environment name at a position.
    ///
    /// - Parameters:
    ///   - source: One formula, without math delimiters.
    ///   - offset: A position, in UTF-16 code units.
    /// - Returns: The description, or nil when no command or environment is there.
    public func hover(in source: String, at offset: Int) -> HoverInfo? {
        let tree = StructureParser.parse(source, table: table)
        let lexer = Lexer(source)
        if let span = tree.environments.first(where: { $0.nameRange.contains(offset) || $0.nameRange.upperBound == offset && !$0.nameRange.isEmpty })
            ?? tree.environments.first(where: { $0.endNameRange.map { $0.contains(offset) || $0.upperBound == offset } ?? false }) {
            let range = span.nameRange.contains(offset) || span.nameRange.upperBound == offset ? span.nameRange : (span.endNameRange ?? span.nameRange)
            let environment = table.environmentsByName[span.name]
            var lines = ["**\(span.name)** — " + (environment == nil ? "unknown environment" : "environment")]
            if let environment {
                if environment.arguments > 0 {
                    lines.append("`\\begin{\(span.name)}" + String(repeating: "{…}", count: environment.arguments) + "`")
                }
                if let section = environment.section { lines.append("KaTeX: \(section)") }
            }
            return HoverInfo(range: range, command: nil, environment: environment, markdown: lines.joined(separator: "\n\n"))
        }
        guard let lexeme = tree.lexemes.first(where: {
            ($0.kind == .controlWord || $0.kind == .controlSymbol) && ($0.range.contains(offset) || $0.range.upperBound == offset)
        }) else { return nil }
        let name = lexer.text(lexeme.range)
        guard let command = table.byName[name] else {
            return HoverInfo(range: lexeme.range, command: nil, environment: nil,
                             markdown: "**\(Self.escapeMarkdown(name))** — not a KaTeX command")
        }
        return HoverInfo(range: lexeme.range, command: command, environment: nil, markdown: Self.markdown(command))
    }

    static func markdown(_ command: Command) -> String {
        var title = "**\(escapeMarkdown(command.name))**"
        if let character = command.character, command.kind == .symbol { title += " \(character)" }
        let kind: String = switch command.kind {
        case .symbol: command.symbolClass.map { symbolClassName($0) } ?? "symbol"
        case .function: "function"
        case .macro: command.expansion == nil ? "macro" : "your macro"
        case .unsupported: "not supported by KaTeX"
        }
        var lines = [title + " — " + kind]
        if let expansion = command.expansion { lines.append("Expands to:\n\n```latex\n\(expansion)\n```") }
        if command.arguments ?? 0 > 0 || command.optionalArguments > 0 { lines.append("`\(command.signature.label)`") }
        if command.kind != .unsupported, !command.isMath { lines.append("Text mode only.") }
        if let section = command.section { lines.append("KaTeX: \(section)") }
        if let example = command.example { lines.append("```latex\n\(example)\n```") }
        if let note = command.note, command.kind != .unsupported || note != "Not supported" {
            lines.append(note.replacingOccurrences(of: "Not supported: ", with: "Instead: "))
        }
        return lines.joined(separator: "\n\n")
    }

    static func symbolClassName(_ symbolClass: String) -> String {
        switch symbolClass {
        case "rel": "relation"
        case "bin": "binary operator"
        case "op-token": "large operator"
        case "open": "opening delimiter"
        case "close": "closing delimiter"
        case "punct": "punctuation"
        case "accent-token": "accent"
        case "spacing": "space"
        case "inner": "inner symbol"
        default: "symbol"
        }
    }

    static func escapeMarkdown(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "*", with: "\\*")
            .replacingOccurrences(of: "_", with: "\\_")
    }
}

// MARK: - Tokens and structure

extension MathLanguageService {
    /// A classified piece of the source, for semantic highlighting.
    public struct Token: Hashable, Sendable {
        /// What a token is.
        public enum Kind: String, Hashable, Sendable, CaseIterable {
            /// A function or macro that KaTeX knows, such as `\frac` or `\mathbb`.
            case function
            /// A symbol, such as `\alpha`.
            case symbol
            /// A relation or binary operator symbol, such as `\leq` or `\times`, or `=` and `+`.
            case `operator`
            /// A large operator, such as `\sum`.
            case largeOperator
            /// A delimiter command, such as `\langle` or `\left`.
            case delimiter
            /// A command KaTeX does not know, or does not support.
            case unknown
            /// An environment name in `\begin{…}` or `\end{…}`, and the two commands.
            case environment
            /// A brace or bracket of a group or argument.
            case bracket
            /// `^` or `_`.
            case script
            /// `&` and `\\` in tables and environments.
            case alignment
            /// A macro parameter, such as `#1`.
            case parameter
            /// A number.
            case number
            /// A letter in math mode: a variable.
            case variable
            /// Text in text mode, such as the argument of `\text`.
            case text
            /// A `%` comment.
            case comment
        }
        /// The token's range.
        public let range: Range<Int>
        /// What it is.
        public let kind: Kind
    }

    /// Classifies the source for semantic highlighting. Whitespace and plain
    /// punctuation get no token.
    ///
    /// - Parameter source: One formula, without math delimiters.
    /// - Returns: The tokens, ordered by position.
    public func tokens(in source: String) -> [Token] {
        let tree = StructureParser.parse(source, table: table)
        let lexer = Lexer(source)
        let environmentNames = tree.environments.flatMap { [$0.nameRange] + ($0.endNameRange.map { [$0] } ?? []) }
        var out: [Token] = []
        for (index, lexeme) in tree.lexemes.enumerated() {
            let inText = tree.textRanges.contains { $0.contains(lexeme.range.lowerBound) }
            // An environment name is one token, however it lexes.
            if let name = environmentNames.first(where: { $0.contains(lexeme.range.lowerBound) }) {
                if out.last?.range != name { out.append(Token(range: name, kind: .environment)) }
                continue
            }
            if tree.environmentNameLexemes.contains(index) { continue }
            let kind: Token.Kind?
            switch lexeme.kind {
            case .controlWord, .controlSymbol:
                let name = lexer.text(lexeme.range)
                kind = name == "\\\\" ? .alignment : commandKind(name)
            case .openBrace, .closeBrace: kind = .bracket
            case .openBracket, .closeBracket: kind = tree.pairs.contains { $0.open == lexeme.range || $0.close == lexeme.range } ? .bracket : (inText ? .text : nil)
            case .superscript, .subscriptMark: kind = inText ? .text : .script
            case .alignment: kind = .alignment
            case .parameter: kind = .parameter
            case .comment: kind = .comment
            case .number: kind = inText ? .text : .number
            case .letter: kind = inText ? .text : .variable
            case .other:
                let text = lexer.text(lexeme.range)
                kind = inText ? .text : ("=<>+-*/".contains(text) && text.count == 1 ? .operator : nil)
            case .whitespace: kind = nil
            }
            guard let kind else { continue }
            if let last = out.last, last.kind == kind, kind == .text || kind == .number, last.range.upperBound == lexeme.range.lowerBound {
                out[out.count - 1] = Token(range: last.range.lowerBound..<lexeme.range.upperBound, kind: kind)
            } else {
                out.append(Token(range: lexeme.range, kind: kind))
            }
        }
        return out
    }

    private func commandKind(_ name: String) -> Token.Kind {
        if name == "\\begin" || name == "\\end" { return .environment }
        if ["\\left", "\\right", "\\middle", "\\big", "\\Big", "\\bigg", "\\Bigg"].contains(name) { return .delimiter }
        guard let command = table.byName[name] else { return .unknown }
        switch command.kind {
        case .unsupported: return .unknown
        case .function, .macro:
            if command.symbolClass == "op-token" { return .largeOperator }
            return .function
        case .symbol:
            switch command.symbolClass {
            case "rel", "bin": return .operator
            case "op-token": return .largeOperator
            case "open", "close": return .delimiter
            default: return .symbol
            }
        }
    }

    /// Delimiters that belong together, such as two braces, `\left` and
    /// `\right`, or the names in `\begin{…}` and `\end{…}`.
    public struct DelimiterPair: Hashable, Sendable {
        /// The opening delimiter.
        public let open: Range<Int>
        /// The closing delimiter.
        public let close: Range<Int>
    }

    /// Every pair of delimiters, and the pair of environment names of every
    /// closed environment.
    ///
    /// - Parameter source: One formula, without math delimiters.
    /// - Returns: The pairs, ordered by their opening delimiter.
    public func delimiterPairs(in source: String) -> [DelimiterPair] {
        let tree = StructureParser.parse(source, table: table)
        var pairs = tree.pairs.map { DelimiterPair(open: $0.open, close: $0.close) }
        for span in tree.environments {
            if let endName = span.endNameRange { pairs.append(DelimiterPair(open: span.nameRange, close: endName)) }
        }
        return pairs.sorted { $0.open.lowerBound < $1.open.lowerBound }
    }

    /// An environment in the source.
    public struct EnvironmentRange: Hashable, Sendable {
        /// The environment's name.
        public let name: String
        /// From `\begin` to the end of `\end{…}`, or to the end of `\begin{…}` while it is open.
        public let range: Range<Int>
        /// The name in `\begin{…}`.
        public let nameRange: Range<Int>
        /// Whether an `\end{…}` closes it.
        public let isClosed: Bool
    }

    /// Every environment, outer ones first, for an outline or folding.
    ///
    /// - Parameter source: One formula, without math delimiters.
    /// - Returns: The environments, ordered by position.
    public func environments(in source: String) -> [EnvironmentRange] {
        StructureParser.parse(source, table: table).environments.map {
            EnvironmentRange(name: $0.name, range: $0.range, nameRange: $0.nameRange, isClosed: $0.end != nil)
        }
    }
}
