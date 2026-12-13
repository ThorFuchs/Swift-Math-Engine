import Foundation
import SwiftUI
import SwiftHighlight
import SwiftMathLanguageService

/// What the playground's editor shows besides the text: the problems in the
/// formula, semantic colours, and suggestions at the cursor. It's computed by
/// SwiftMathLanguageService, in process, from the same KaTeX tables and
/// parser that draw the formula.
struct PlaygroundEditing {
    let service: MathLanguageService

    init(display: Bool, options: RenderOptions = .init()) {
        service = MathLanguageService(options: options, mode: display ? .display : .inline)
    }

    /// The problems in a formula, for the editor and the problem list.
    func problems(in source: String) -> [MathLanguageService.Problem] {
        service.diagnostics(in: source)
    }

    /// The problems as the editor's underlines and messages.
    static func diagnostics(_ problems: [MathLanguageService.Problem]) -> [CodeDiagnostic] {
        problems.map { problem in
            let severity: CodeDiagnostic.Severity = switch problem.severity {
            case .error: .error
            case .warning: .warning
            case .information: .information
            }
            return CodeDiagnostic(range: NSRange(location: problem.range.lowerBound, length: problem.range.count),
                                  severity: severity, message: problem.message, source: "KaTeX")
        }
    }

    /// Semantic colours over the LaTeX grammar's: what each command is in
    /// KaTeX, such as a symbol, a large operator or an unknown command.
    func highlights(in source: String) -> [SemanticHighlight] {
        service.tokens(in: source).compactMap { token in
            Self.scope(token.kind).map { SemanticHighlight(range: NSRange(location: token.range.lowerBound, length: token.range.count), scope: $0) }
        }
    }

    /// The highlight.js scope for a token, or `nil` to keep the grammar's.
    static func scope(_ kind: MathLanguageService.Token.Kind) -> String? {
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

    /// Commands and environments to complete at a UTF-16 offset.
    func completions(in source: String, at offset: Int) -> MathLanguageService.Completion? {
        service.completions(in: source, at: offset)
    }

    /// The command whose argument the cursor is in.
    func signature(in source: String, at offset: Int) -> MathLanguageService.SignatureHelp? {
        service.signatureHelp(in: source, at: offset)
    }

    /// The text after accepting a suggestion, and the UTF-16 offset of the
    /// cursor in it: inside the first argument, if there is one.
    static func accept(_ suggestion: MathLanguageService.Suggestion, replacing range: Range<Int>,
                       in source: String) -> (text: String, cursor: Int) {
        let text = (source as NSString).replacingCharacters(in: NSRange(location: range.lowerBound, length: range.count),
                                                            with: suggestion.insertText)
        return (text, range.lowerBound + suggestion.cursorOffset)
    }

    /// The UTF-16 offset of the insertion point, or `nil` when the selection
    /// doesn't belong to this text.
    static func cursor(of selection: TextSelection?, in text: String) -> Int? {
        guard let selection else { return nil }
        let index: String.Index
        switch selection.indices {
        case .selection(let range): index = range.upperBound
        case .multiSelection(let ranges):
            guard let last = ranges.ranges.last else { return nil }
            index = last.upperBound
        @unknown default: return nil
        }
        guard index <= text.endIndex, let valid = String.Index(index, within: text) else { return nil }
        return text.utf16.distance(from: text.startIndex, to: valid)
    }

    /// A selection at a UTF-16 offset.
    static func selection(at offset: Int, in text: String) -> TextSelection {
        let utf16 = text.utf16
        let clamped = min(max(0, offset), utf16.count)
        let index = utf16.index(utf16.startIndex, offsetBy: clamped)
        return TextSelection(insertionPoint: String.Index(index, within: text) ?? text.endIndex)
    }

    /// A selection of a UTF-16 range, such as a problem's.
    static func selection(of range: Range<Int>, in text: String) -> TextSelection {
        let utf16 = text.utf16
        let lower = min(max(0, range.lowerBound), utf16.count)
        let upper = min(max(lower, range.upperBound), utf16.count)
        let start = String.Index(utf16.index(utf16.startIndex, offsetBy: lower), within: text) ?? text.endIndex
        let end = String.Index(utf16.index(utf16.startIndex, offsetBy: upper), within: text) ?? text.endIndex
        return start == end ? TextSelection(insertionPoint: start) : TextSelection(range: start..<max(start, end))
    }

    /// A signature's label with the active parameter in bold.
    static func signatureText(_ help: MathLanguageService.SignatureHelp) -> AttributedString {
        var text = AttributedString(help.label)
        let characters = Array(help.label.utf16)
        guard help.parameters.indices.contains(help.activeParameter) else { return text }
        let range = help.parameters[help.activeParameter]
        guard range.lowerBound >= 0, range.upperBound <= characters.count else { return text }
        let utf16 = help.label.utf16
        let lower = utf16.index(utf16.startIndex, offsetBy: range.lowerBound)
        let upper = utf16.index(utf16.startIndex, offsetBy: range.upperBound)
        if let attributed = Range(lower..<upper, in: text) {
            text[attributed].inlinePresentationIntent = .stronglyEmphasized
            text[attributed].foregroundColor = .accentColor
        }
        return text
    }
}
