import Foundation
import SwiftUI
import SwiftHighlight
import SwiftMathGalleryEditing

// The playground's editing logic lives in SwiftMathGalleryEditing, which
// builds and is tested on every platform the engine supports. These are the
// few conversions to the SwiftUI and Swift-Highlight types the editor uses.
extension PlaygroundEditing {
    /// The problems as the editor's underlines and messages.
    static func diagnostics(_ problems: [MathLanguageService.Problem]) -> [CodeDiagnostic] {
        underlines(problems).map { underline in
            let severity: CodeDiagnostic.Severity = switch underline.severity {
            case .error: .error
            case .warning: .warning
            case .information: .information
            }
            return CodeDiagnostic(range: underline.range, severity: severity, message: underline.message,
                                  source: underline.source)
        }
    }

    /// Semantic colours over the LaTeX grammar's.
    func semanticHighlights(in source: String) -> [SemanticHighlight] {
        highlights(in: source).map { SemanticHighlight(range: $0.range, scope: $0.scope) }
    }

    /// The UTF-16 offset of the insertion point, or `nil` when the selection
    /// doesn't belong to this text.
    static func cursor(of selection: TextSelection?, in text: String) -> Int? {
        guard let selection else { return nil }
        switch selection.indices {
        case .selection(let range): return offset(of: range.upperBound, in: text)
        case .multiSelection(let ranges):
            guard let last = ranges.ranges.last else { return nil }
            return offset(of: last.upperBound, in: text)
        @unknown default: return nil
        }
    }

    /// A selection at a UTF-16 offset.
    static func selection(at offset: Int, in text: String) -> TextSelection {
        TextSelection(insertionPoint: index(at: offset, in: text))
    }

    /// A selection of a UTF-16 range, such as a problem's.
    static func selection(of range: Range<Int>, in text: String) -> TextSelection {
        let indices = indices(of: range, in: text)
        return indices.isEmpty ? TextSelection(insertionPoint: indices.lowerBound) : TextSelection(range: indices)
    }

    /// A signature's label with the active parameter in bold.
    static func signatureText(_ help: MathLanguageService.SignatureHelp) -> AttributedString {
        var text = AttributedString(help.label)
        guard let active = activeParameter(of: help) else { return text }
        let bounds = indices(of: active, in: help.label)
        if let attributed = Range(bounds, in: text) {
            text[attributed].inlinePresentationIntent = .stronglyEmphasized
            text[attributed].foregroundColor = .accentColor
        }
        return text
    }
}
