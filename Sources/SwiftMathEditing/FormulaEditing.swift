import Foundation
@_exported import SwiftMathLanguageService

/// What a formula editor shows besides the text: the problems in the
/// formula, semantic colours, suggestions at the cursor and the arguments of
/// the command the cursor is in. It's computed by SwiftMathLanguageService,
/// in process, from the same KaTeX tables and parser that draw the formula.
///
/// Every offset and range here counts UTF-16 code units, as the language
/// service and `NSRange` do. An app makes its text view's types from these
/// values, so this logic has no UI dependency and builds on every platform
/// the engine supports. The SwiftMath Gallery's playground and MathDocs use it.
public struct FormulaEditing: Sendable {
    /// The language service that answers for the formula's mode and options.
    public let service: MathLanguageService

    /// Editing for a formula in display or inline style, rendered with these
    /// options.
    ///
    /// - Parameters:
    ///   - display: True for a displayed formula, false for one inside text.
    ///     Some commands, such as `\tag`, are valid only in display style.
    ///   - options: The render options the formula is drawn with, such as its
    ///     `macros` and `trust`, so that the editor reports what will render.
    public init(display: Bool, options: RenderOptions = .init()) {
        service = MathLanguageService(options: options, mode: display ? .display : .inline)
    }

    // MARK: Problems

    /// A problem as the editor underlines it.
    public struct Underline: Hashable, Sendable {
        /// The UTF-16 range to underline.
        public let range: NSRange
        /// How bad the problem is, which picks the underline's colour.
        public let severity: MathLanguageService.Problem.Severity
        /// KaTeX's message for the problem.
        public let message: String
        /// Who reports the problem, shown with the message.
        public let source: String
    }

    /// The problems in a formula, for the editor and the problem list.
    ///
    /// - Parameter source: One formula, without math delimiters such as `$`.
    /// - Returns: The parser's problems, ordered by position.
    public func problems(in source: String) -> [MathLanguageService.Problem] {
        service.diagnostics(in: source)
    }

    /// The problems as the editor's underlines and messages.
    ///
    /// - Parameter problems: Problems from ``problems(in:)``.
    /// - Returns: One underline per problem, with its range as an `NSRange`.
    public static func underlines(_ problems: [MathLanguageService.Problem]) -> [Underline] {
        problems.map { Underline(range: nsRange(of: $0.range), severity: $0.severity, message: $0.message, source: "KaTeX") }
    }

    // MARK: Colours

    /// A range the editor colours as a highlight.js scope.
    public struct Highlight: Hashable, Sendable {
        /// The UTF-16 range to colour.
        public let range: NSRange
        /// The highlight.js scope whose colour the range takes.
        public let scope: String
    }

    /// Semantic colours over the LaTeX grammar's: what each command is in
    /// KaTeX, such as a symbol, a large operator or an unknown command.
    /// Brackets keep the grammar's colour, so bracket matching shows.
    ///
    /// - Parameter source: One formula, without math delimiters.
    /// - Returns: The ranges to colour, in order; ranges without a highlight
    ///   keep the colour of the text view's own grammar.
    public func highlights(in source: String) -> [Highlight] {
        service.tokens(in: source).compactMap { token in
            Self.scope(token.kind).map { Highlight(range: Self.nsRange(of: token.range), scope: $0) }
        }
    }

    /// The highlight.js scope for a token.
    ///
    /// - Parameter kind: What the language service classified a token as.
    /// - Returns: A highlight.js scope such as `"title.function"`, or `nil`
    ///   to keep the colour of the text view's own grammar.
    public static func scope(_ kind: MathLanguageService.Token.Kind) -> String? {
        switch kind {
        case .function: "title.function"
        case .symbol: "variable.constant"
        case .operator, .largeOperator, .script: "operator"
        case .delimiter, .alignment: "punctuation"
        case .unknown: "deletion"
        case .environment: "title.class"
        case .parameter: "params"
        case .number: "number"
        case .variable: "variable"
        case .text: "string"
        case .comment: "comment"
        case .bracket: nil
        }
    }

    // MARK: Completion and signatures

    /// Commands and environments that complete what is typed before a
    /// UTF-16 offset.
    ///
    /// - Parameters:
    ///   - source: One formula, without math delimiters.
    ///   - offset: The cursor, in UTF-16 code units.
    /// - Returns: The suggestions and the range they replace, or `nil` when
    ///   nothing is being completed at the cursor.
    public func completions(in source: String, at offset: Int) -> MathLanguageService.Completion? {
        service.completions(in: source, at: offset)
    }

    /// The command whose argument the cursor is in.
    ///
    /// - Parameters:
    ///   - source: One formula, without math delimiters.
    ///   - offset: The cursor, in UTF-16 code units.
    /// - Returns: The command's signature with its active argument, or `nil`
    ///   when the cursor is not in a command's argument.
    public func signature(in source: String, at offset: Int) -> MathLanguageService.SignatureHelp? {
        service.signatureHelp(in: source, at: offset)
    }

    /// The text after accepting a suggestion, and the UTF-16 offset of the
    /// cursor in it: inside the first argument, if there is one.
    ///
    /// A range that no longer fits the text, because the text changed since
    /// the suggestion was made, is clamped to it rather than trapping.
    ///
    /// - Parameters:
    ///   - suggestion: The suggestion the person chose.
    ///   - range: The UTF-16 range it replaces, usually
    ///     ``MathLanguageService/Completion/range``.
    ///   - source: The formula as it is now.
    /// - Returns: The new text, and the cursor's UTF-16 offset in it.
    public static func accept(_ suggestion: MathLanguageService.Suggestion, replacing range: Range<Int>,
                              in source: String) -> (text: String, cursor: Int) {
        let length = source.utf16.count
        let lower = min(max(0, range.lowerBound), length)
        let upper = min(max(lower, range.upperBound), length)
        let text = (source as NSString).replacingCharacters(in: NSRange(location: lower, length: upper - lower),
                                                            with: suggestion.insertText)
        let cursor = lower + min(max(0, suggestion.cursorOffset), suggestion.insertText.utf16.count)
        return (text, cursor)
    }

    /// The active parameter's UTF-16 range in a signature's label, to show
    /// in bold.
    ///
    /// - Parameter help: A signature from ``signature(in:at:)``.
    /// - Returns: The range in ``MathLanguageService/SignatureHelp/label``, or
    ///   `nil` when there is no active parameter or its range doesn't fit the
    ///   label.
    public static func activeParameter(of help: MathLanguageService.SignatureHelp) -> Range<Int>? {
        guard help.parameters.indices.contains(help.activeParameter) else { return nil }
        let range = help.parameters[help.activeParameter]
        guard range.lowerBound >= 0, range.upperBound <= help.label.utf16.count else { return nil }
        return range
    }

    // MARK: Offsets and indices

    /// The UTF-16 offset of a string index, or `nil` when the index doesn't
    /// belong to this text: it is past the end or inside a character's
    /// UTF-16 encoding.
    ///
    /// - Parameters:
    ///   - index: An index of `text`.
    ///   - text: The text the index belongs to.
    /// - Returns: The number of UTF-16 code units before the index.
    public static func offset(of index: String.Index, in text: String) -> Int? {
        guard index <= text.endIndex, let valid = index.samePosition(in: text.utf16) else { return nil }
        return text.utf16.distance(from: text.utf16.startIndex, to: valid)
    }

    /// The index at a UTF-16 offset, clamped to the text. An offset inside a
    /// character, such as between the halves of a surrogate pair, moves back
    /// to the start of that character.
    ///
    /// - Parameters:
    ///   - offset: A UTF-16 offset, such as an `NSRange` location.
    ///   - text: The text to index.
    /// - Returns: An index of `text` on a character boundary.
    public static func index(at offset: Int, in text: String) -> String.Index {
        let utf16 = text.utf16
        var index = utf16.index(utf16.startIndex, offsetBy: min(max(0, offset), utf16.count))
        while index > utf16.startIndex, String.Index(index, within: text) == nil {
            index = utf16.index(before: index)
        }
        return String.Index(index, within: text) ?? text.startIndex
    }

    /// The indices of a UTF-16 range, clamped to the text.
    ///
    /// - Parameters:
    ///   - range: A range of UTF-16 offsets.
    ///   - text: The text to index.
    /// - Returns: The range's indices in `text`, moved back to character
    ///   boundaries as ``index(at:in:)`` does.
    public static func indices(of range: Range<Int>, in text: String) -> Range<String.Index> {
        let lower = index(at: range.lowerBound, in: text)
        let upper = index(at: max(range.lowerBound, range.upperBound), in: text)
        return lower..<max(lower, upper)
    }

    static func nsRange(of range: Range<Int>) -> NSRange {
        NSRange(location: range.lowerBound, length: range.count)
    }
}
